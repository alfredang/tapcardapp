import Foundation
import NaturalLanguage

/// Heuristic parser that turns OCR text lines from a business card into a
/// structured `BusinessCard`. Detection order matters: emails, URLs and phones
/// are unambiguous and get pulled out first; the remaining lines are then
/// ranked to guess the person's name, job title and company.
enum ContactParser {
    private static let emailRegex = #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#
    // Any number of dot-separated labels, so "www.kwsh.org.sg" keeps its ".sg".
    private static let urlRegex = #"((https?://)?(www\.)?[A-Z0-9-]+(\.[A-Z0-9-]+)*\.[A-Z]{2,}(/[^\s|]*)?)"#
    // Phone: 7+ digits allowing +, spaces, dashes, parentheses and dots.
    private static let phoneRegex = #"(\+?\d[\d\s().\-]{6,}\d)"#

    private static let titleKeywords = [
        "ceo", "cto", "cfo", "coo", "founder", "co-founder", "president",
        "director", "manager", "engineer", "developer", "designer", "consultant",
        "officer", "head", "lead", "specialist", "analyst", "architect",
        "executive", "owner", "partner", "vp", "vice president", "sales",
        "marketing", "account", "principal", "associate", "coordinator",
    ]
    private static let companyKeywords = [
        "inc", "llc", "ltd", "pte", "corp", "company", "co.", "group",
        "technologies", "technology", "solutions", "systems", "labs", "studio",
        "consulting", "global", "ventures", "partners", "holdings", "academy",
        "infotech", "institute", "agency", "enterprise", "international",
    ]

    /// - Parameter signature: the lines come from an email signature (see
    ///   `signatureLines`), not a printed card: a short capitalised line after
    ///   the name is the organisation, and text with no digits is a slogan,
    ///   never part of the address.
    static func parse(lines: [String], signature: Bool = false) -> BusinessCard {
        var card = BusinessCard()
        var remaining: [String] = []
        var phones: [FoundPhone] = []

        for line in lines {
            if card.email.isEmpty, let email = firstMatch(emailRegex, in: line) {
                card.email = email.lowercased()
                continue
            }
            if card.website.isEmpty,
               let url = firstMatch(urlRegex, in: line),
               !url.contains("@"),
               isLikelyWebsite(url) {
                card.website = normalizeURL(url)
                continue
            }
            let found = self.phones(in: line)
            if !found.isEmpty {
                phones += found
                continue
            }
            if line.lowercased().contains("linkedin") {
                card.linkedin = normalizeURL(line); continue
            }
            remaining.append(line)
        }
        assign(phones, to: &card)

        // A detected PERSON name trumps line-order heuristics — "Tertiary
        // Infotech" looks like a name to the capitalization check, while
        // "Dr. Alfred Ang, DACE, ACTA, …" fails it for being too long.
        let detectedName = personalName(in: remaining)

        // Classify the leftover text lines.
        var nameCandidate: String?
        var titleCandidate: String?
        var companyCandidate: String?
        var addressParts: [String] = []

        for var line in remaining {
            if let detectedName, line.localizedCaseInsensitiveContains(detectedName) {
                // Strip the person (and any dangling comma) out of the line;
                // whatever remains (credentials, address) is classified below.
                line = line.replacingOccurrences(of: detectedName, with: "",
                                                 options: .caseInsensitive)
                    .trimmingCharacters(in: CharacterSet(charactersIn: " ,·|"))
                if line.isEmpty { continue }
            }
            let lower = line.lowercased()
            if titleCandidate == nil, titleKeywords.contains(where: { lower.contains($0) }) {
                titleCandidate = line
            } else if companyCandidate == nil, companyKeywords.contains(where: { lower.contains($0) }) {
                companyCandidate = line
            } else if looksLikeAddress(line) {
                addressParts.append(line)
            } else if nameCandidate == nil, detectedName == nil, looksLikeName(line) {
                nameCandidate = line
            } else if companyCandidate == nil, detectedName != nil || (signature && nameCandidate != nil),
                      looksLikeName(line) {
                // We already know who the person is — a short capitalized line
                // is then almost always the brand/logo text.
                companyCandidate = line
            } else if signature, !line.contains(where: \.isNumber) {
                // A signature's slogan ("Always Professional, Always Caring").
                continue
            } else {
                addressParts.append(line)
            }
        }

        card.fullName = detectedName ?? nameCandidate ?? remaining.first ?? ""
        card.jobTitle = titleCandidate ?? ""
        card.company = companyCandidate ?? ""
        card.address = addressParts.joined(separator: ", ")
        return card
    }

    /// Find the human's name in the OCR lines: an honorific pattern first
    /// ("Dr. Alfred Ang"), then NaturalLanguage's on-device named-entity
    /// tagger. Works on every device — no Apple Intelligence required.
    static func personalName(in lines: [String]) -> String? {
        // Honorifics are the strongest signal on business cards.
        let honorific = #"\b(?:Dr|Prof|Professor|Mr|Mrs|Ms|Ir|Ar)\.?\s+[A-Z][A-Za-z'’-]+(?:\s+[A-Z][A-Za-z'’-]+){1,3}"#
        for line in lines {
            if let range = line.range(of: honorific, options: .regularExpression) {
                return String(line[range])
            }
        }

        // NLTagger personal-name span of at least two words.
        let tagger = NLTagger(tagSchemes: [.nameType])
        for line in lines {
            tagger.string = line
            var found: String?
            tagger.enumerateTags(in: line.startIndex..<line.endIndex,
                                 unit: .word, scheme: .nameType,
                                 options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
                if tag == .personalName {
                    let candidate = String(line[range])
                    if candidate.split(separator: " ").count >= 2 {
                        found = candidate
                        return false
                    }
                }
                return true
            }
            if let found { return found }
        }
        return nil
    }

    // MARK: - Phones

    /// A phone number and what its label says it is.
    struct FoundPhone: Equatable {
        enum Kind { case mobile, direct, office, fax, unlabelled }
        var kind: Kind
        var number: String
    }

    /// Every number in a line with its own label: "Main: 6422 1200 | DID:
    /// 6422 1300" is a main line and a direct line, not one mobile. The label
    /// is the word nearest before the number; an unlabelled Singapore number
    /// is a mobile when it starts with 8 or 9 and a landline when it starts
    /// with 6.
    static func phones(in line: String) -> [FoundPhone] {
        guard let regex = try? NSRegularExpression(pattern: phoneRegex) else { return [] }
        let ns = line as NSString
        var cursor = 0
        var found: [FoundPhone] = []
        for match in regex.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
            let label = ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            cursor = match.range.location + match.range.length
            let number = ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
            found.append(FoundPhone(kind: kind(label: label, number: number), number: number))
        }
        return found
    }

    /// Every number in the lines, in order.
    static func phones(inLines lines: [String]) -> [FoundPhone] {
        lines.flatMap { phones(in: $0) }
    }

    private static let mobileLabels: Set<String> = ["m", "mob", "mobile", "cell", "cellphone", "hp", "handphone", "h"]
    private static let directLabels: Set<String> = ["did", "direct", "dl", "dir", "ddi"]
    private static let officeLabels: Set<String> = ["t", "tel", "telephone", "o", "office", "main", "p", "ph",
                                                    "phone", "general", "hotline", "line", "gen", "w", "work"]
    private static let faxLabels: Set<String> = ["f", "fax"]

    private static func kind(label: String, number: String) -> FoundPhone.Kind {
        let words = label.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        for word in words.reversed() {
            if faxLabels.contains(word) { return .fax }
            if mobileLabels.contains(word) { return .mobile }
            if directLabels.contains(word) { return .direct }
            if officeLabels.contains(word) { return .office }
        }
        var digits = number.filter { $0.isASCII && $0.isNumber }
        if digits.count == 10, digits.hasPrefix("65") { digits.removeFirst(2) }
        if digits.count == 8, let first = digits.first {
            if first == "8" || first == "9" { return .mobile }
            if first == "6" { return .office }
        }
        return .unlabelled
    }

    /// Mobile → `mobile`; a direct line beats the main line for
    /// `officePhone`; unlabelled numbers fill the office line, then the
    /// mobile. Fax numbers are dropped.
    private static func assign(_ phones: [FoundPhone], to card: inout BusinessCard) {
        func first(_ kind: FoundPhone.Kind) -> String? { phones.first { $0.kind == kind }?.number }
        card.mobile = first(.mobile) ?? ""
        card.officePhone = first(.direct) ?? first(.office) ?? ""
        for phone in phones where phone.kind == .unlabelled {
            if card.officePhone.isEmpty { card.officePhone = phone.number }
            else if card.mobile.isEmpty { card.mobile = phone.number }
        }
    }

    // MARK: - Email signatures

    /// The lines of a screenshot that belong to the sender's signature. Drops
    /// the message around it (greetings, sentences, sign-offs), the To/Cc
    /// header lines (your own address), disclaimers and social-network
    /// labels, and repeats inside a line ("Senior Executive, Community
    /// Training Institute | Community Training Institute").
    static func signatureLines(_ lines: [String]) -> [String] {
        // A line said twice (the sender's name in the header and in the
        // signature) is kept once, where it last appears: in the signature.
        let kept = keptLines(lines)
        var seen = Set<String>()
        return kept.reversed().filter { seen.insert($0.lowercased()).inserted }.reversed()
    }

    private static func keptLines(_ lines: [String]) -> [String] {
        lines.compactMap { raw -> String? in
            let line = dedupeSegments(raw.trimmingCharacters(in: .whitespacesAndNewlines))
            let lower = line.lowercased()
            let words = line.split(whereSeparator: \.isWhitespace)
            let hasDigits = line.contains(where: \.isNumber)
            if line.isEmpty { return nil }
            if lower.range(of: #"^(from|to|cc|bcc|subject|sent|date|reply-to|mailed-by|signed-by|security)\s*:"#,
                           options: .regularExpression) != nil {
                return nil
            }
            // The email header: "to me, someone@…", "Natalie Oh <natalie@…>" (the
            // sender is read from it by `emailSender`), and the sent time.
            if lower.range(of: #"^to me\b"#, options: .regularExpression) != nil { return nil }
            if isHeaderAddress(line) { return nil }
            if !lower.contains("@"),
               lower.range(of: #"\b\d{1,2}:\d{2}\s?(am|pm)\b"#, options: .regularExpression) != nil { return nil }
            if lower.range(of: #"^(dear|hi|hello|hey|good (morning|afternoon|evening))\b"#,
                           options: .regularExpression) != nil { return nil }
            if words.count <= 4, lower.range(of: #"^(thanks|thank you|many thanks|regards|best|best regards|kind regards|warm regards|warmest regards|sincerely|yours sincerely|yours faithfully|yours truly|cheers|rgds|br)\b"#,
                                             options: .regularExpression) != nil { return nil }
            if ["confidential", "intended recipient", "disclaimer", "privileged", "unsubscribe"]
                .contains(where: { lower.contains($0) }) { return nil }
            // Message text: a long line, or a sentence, with no number in it.
            if !hasDigits, !lower.contains("@"),
               words.count >= 9 || (words.count >= 5 && [".", "?", "!"].contains(where: { line.hasSuffix($0) })) {
                return nil
            }
            // "Facebook | Instagram", "LinkedIn · X".
            let social: Set<String> = ["facebook", "instagram", "linkedin", "twitter", "x", "youtube",
                                       "tiktok", "whatsapp", "telegram", "follow", "us", "on", "find"]
            let tokens = lower.split(whereSeparator: { !$0.isLetter }).map(String.init)
            if !tokens.isEmpty, !hasDigits, !line.contains("."), tokens.allSatisfy(social.contains) { return nil }
            return line
        }
    }

    // MARK: - Email headers

    struct EmailSender: Equatable {
        var name: String
        var email: String
    }

    /// The sender in an email header on screen: "from: Natalie Oh
    /// <natalie_oh@kwsh.org.sg>" (Gmail's details, Outlook's "From:"), a
    /// "from:" label with the address on the next line, or else the first
    /// "Name <address>" line. To/Cc addresses and `own` (yours) never count.
    static func emailSender(in lines: [String], excluding own: Set<String> = []) -> EmailSender? {
        let own = Set(own.map { $0.lowercased() })
        var fromNext = false
        var fallback: EmailSender?
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = line.lowercased()
            let label = lower.range(of: #"^[a-z-]+\s*:"#, options: .regularExpression)
                .map { String(lower[$0]).filter(\.isLetter) }
            let email = firstMatch(emailRegex, in: line)?.lowercased()
            let candidate = email.flatMap { own.contains($0) ? nil : EmailSender(name: senderName(line), email: $0) }
            if lower.range(of: #"^to me\b"#, options: .regularExpression) != nil {
                fromNext = false
                continue
            }
            if let label, ["from", "to", "cc", "bcc", "date", "sent", "subject", "replyto",
                           "mailedby", "signedby", "security"].contains(label) {
                if label == "from" {
                    if let candidate { return candidate }
                    fromNext = email == nil
                } else {
                    fromNext = false
                }
                continue
            }
            if fromNext, let candidate { return candidate }
            fromNext = false
            if fallback == nil, isHeaderAddress(line), let candidate { fallback = candidate }
        }
        return fallback
    }

    /// "Natalie Oh <natalie@…>", "\"Dr. Alfred Ang\" <angch@…>".
    private static func isHeaderAddress(_ line: String) -> Bool {
        line.range(of: #"^[^<>@]{0,80}<[^<>\s]+@[^<>\s]+>$"#, options: .regularExpression) != nil
    }

    /// The display name before the address, without label, quotes or brackets.
    private static func senderName(_ line: String) -> String {
        var text = line
        if let r = text.range(of: emailRegex, options: [.regularExpression, .caseInsensitive]) {
            text = String(text[..<r.lowerBound])
        }
        if let r = text.range(of: #"^[A-Za-z-]+\s*:"#, options: .regularExpression) { text.removeSubrange(r) }
        let name = text.trimmingCharacters(in: CharacterSet(charactersIn: " \t<>\"'“”,;:()"))
        return name.contains("@") ? "" : name
    }

    /// "A, B | B" → "A, B": drops a "|"-separated part already said by another.
    private static func dedupeSegments(_ line: String) -> String {
        let parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard parts.count > 1 else { return line }
        var kept: [String] = []
        for (i, part) in parts.enumerated() {
            let saidElsewhere = parts.enumerated().contains { j, other in
                j != i && other.count >= part.count && other.localizedCaseInsensitiveContains(part)
                    && (other.count > part.count || j < i)
            }
            if !saidElsewhere { kept.append(part) }
        }
        return kept.joined(separator: " | ")
    }

    // MARK: - Heuristics

    private static func looksLikeName(_ line: String) -> Bool {
        let words = line.split(separator: " ")
        guard (1...4).contains(words.count) else { return false }
        // Mostly alphabetic, capitalized words, no digits.
        guard !line.contains(where: \.isNumber) else { return false }
        let capitalized = words.filter { $0.first?.isUppercase == true }.count
        return capitalized >= max(1, words.count - 1)
    }

    private static func looksLikeAddress(_ line: String) -> Bool {
        let lower = line.lowercased()
        let hints = ["street", "st.", "road", "rd", "ave", "avenue", "suite",
                     "floor", "blvd", "lane", "drive", "#", "singapore"]
        let hasDigits = line.contains(where: \.isNumber)
        return hasDigits && hints.contains(where: { lower.contains($0) })
    }

    /// Common domain endings. Anything else needs "http" or "www." to count
    /// as a website, so "Grad.Dip", "B.Sc" or "Pte.Ltd" on a card don't.
    private static let knownTLDs: Set<String> = [
        "com", "net", "org", "edu", "gov", "mil", "int", "info", "biz", "io", "ai", "co",
        "app", "dev", "tech", "online", "site", "xyz", "me", "tv", "asia", "global", "group",
        "pro", "academy", "agency", "consulting", "solutions", "studio", "design", "cloud",
        "sg", "my", "vn", "id", "th", "ph", "hk", "tw", "cn", "jp", "kr", "in", "au", "nz",
        "uk", "us", "ca", "de", "fr", "nl", "ch", "ae", "sa", "qa", "gh", "ng", "ke", "za",
    ]

    /// True for "www.x.y", "https://…" or a host ending in a known domain.
    static func isLikelyWebsite(_ raw: String) -> Bool {
        let s = raw.trimmed.lowercased()
        guard s.contains("."), !s.contains("@"), !s.contains(" ") else { return false }
        if s.hasPrefix("http://") || s.hasPrefix("https://") || s.hasPrefix("www.") { return true }
        let host = s.split(separator: "/").first.map(String.init) ?? s
        guard let tld = host.split(separator: ".").last else { return false }
        return knownTLDs.contains(String(tld))
    }

    private static func normalizeURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if let r = s.range(of: urlRegex, options: [.regularExpression, .caseInsensitive]) {
            s = String(s[r])
        }
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        return s
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let r = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else {
            return nil
        }
        return String(text[r])
    }
}
