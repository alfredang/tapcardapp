import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// Re-scanning a card you already have no longer makes a duplicate.
//
// A scanned (or QR-captured) person is matched against your saved contacts
// and your leads inbox — by email, then phone/WhatsApp, then full name. A
// match opens that record with the card's new details filled in: anything
// the card adds or changes (a new email, phone, title, company…) wins, and
// the values it replaced are kept in the notes so nothing is lost.
// ─────────────────────────────────────────────────────────────────────────────

/// Who a freshly captured person already is in your CRM.
enum ContactMatch: Equatable, Sendable {
    case contact(Contact)
    case lead(Lead)

    var displayName: String {
        switch self {
        case .contact(let c): c.displayName
        case .lead(let l): l.displayName
        }
    }
}

/// What the edit form shows when a capture matched an existing record.
struct ContactMerge: Equatable, Sendable {
    let match: ContactMatch
    /// Labels of the fields the capture added or changed, e.g. ["Email", "Company"].
    let changes: [String]
    /// The capture on its own, for "Save as a new contact instead".
    let asNew: Contact

    var isLead: Bool { if case .lead = match { true } else { false } }
}

enum ContactMatcher {

    /// The record this capture most likely is, or nil for someone new.
    /// A saved contact always wins over a lead (otherwise the save would add a
    /// second contact); within each, email beats phone beats name.
    static func bestMatch(for captured: Contact, contacts: [Contact], leads: [Lead],
                          countryCode: String) -> ContactMatch? {
        func best<T>(_ items: [T], _ asContact: (T) -> Contact) -> T? {
            var top: (score: Int, item: T)?
            for item in items {
                let s = score(captured, asContact(item), countryCode: countryCode)
                if s > 0, s > (top?.score ?? 0) { top = (s, item) }
            }
            return top?.item
        }
        if let c = best(contacts, { $0 }) { return .contact(c) }
        if let l = best(leads, { $0.toContact() }) { return .lead(l) }
        return nil
    }

    /// 3 = same email, 2 = same phone, 1 = same full name (two words or more).
    static func score(_ a: Contact, _ b: Contact, countryCode: String) -> Int {
        let emailA = normalizedEmail(a.email), emailB = normalizedEmail(b.email)
        if !emailA.isEmpty, emailA == emailB { return 3 }

        let phonesA = [a.phone, a.whatsapp].map { phoneKey($0, countryCode) }.filter { !$0.isEmpty }
        let phonesB = [b.phone, b.whatsapp].map { phoneKey($0, countryCode) }.filter { !$0.isEmpty }
        if phonesA.contains(where: { pa in phonesB.contains { samePhone(pa, $0) } }) { return 2 }

        let nameA = nameKey(a.name)
        if nameA.count >= 2, nameA == nameKey(b.name) { return 1 }
        return 0
    }

    // ─── Normalisation ──────────────────────────────────────────────────────

    static func normalizedEmail(_ s: String) -> String { s.trimmed.lowercased() }

    static func phoneKey(_ s: String, _ countryCode: String) -> String {
        PhoneNumber.internationalDigits(s, countryCode: countryCode)
    }

    /// Same number, allowing for one side missing the country code.
    static func samePhone(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard a.count >= 8, b.count >= 8 else { return false }
        return a.suffix(8) == b.suffix(8)
    }

    /// "HA Nhat Minh", "Nhat Minh Ha" and "Dr. Hà Nhật Minh" all give the
    /// same key: lower-cased, accents folded, titles dropped, word order ignored.
    static func nameKey(_ s: String) -> Set<String> {
        let titles: Set<String> = ["dr", "mr", "mrs", "ms", "mdm", "miss", "prof", "sir", "er"]
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
        let words = folded.split { !$0.isLetter }.map(String.init)
        return Set(words.filter { !titles.contains($0) })
    }
}

extension Contact {

    /// This record updated with a new capture of the same person. Fields the
    /// capture adds or changes take the new value; replaced values are kept in
    /// the notes, dated. Tags and the record's id are kept.
    func merged(with captured: Contact, countryCode: String,
                on date: Date = Date()) -> (contact: Contact, changes: [String]) {
        var result = self
        var changes: [String] = []
        var previous: [String] = []

        let fields: [(String, WritableKeyPath<Contact, String>, Kind)] = [
            ("Name", \.name, .name),
            ("Position", \.position, .text),
            ("Company", \.company, .text),
            ("Email", \.email, .email),
            ("Phone", \.phone, .phone),
            ("WhatsApp", \.whatsapp, .phone),
            ("Address", \.address, .text),
            // Kept as labelled lines in the notes (see ContactNotes).
            ("Office", \.officePhone, .phone),
            ("Website", \.website, .url),
            ("LinkedIn", \.linkedin, .url),
        ]
        for (label, path, kind) in fields {
            let new = captured[keyPath: path].trimmed
            let old = self[keyPath: path].trimmed
            guard !new.isEmpty else { continue }
            if kind == .phone, Self.partial(new, of: old) { continue }
            if Self.same(old, new, kind, countryCode) {
                // Same number, but the card spells it out in full ("+84 …").
                if kind == .phone, new.hasPrefix("+"), !old.hasPrefix("+") { result[keyPath: path] = new }
                continue
            }
            if !old.isEmpty { previous.append("\(label): \(old)") }
            result[keyPath: path] = new
            changes.append(label)
        }

        // Opportunities: keep ours, add any lines the capture brings (a lead's
        // message), then a dated line with what was replaced.
        var notes = ContactNotes(parsing: result.notes)
        let have = Set(notes.opportunities.split(separator: "\n").map { String($0).trimmed.lowercased() })
        let added = captured.opportunities.split(separator: "\n").map { String($0).trimmed }
            .filter { !$0.isEmpty && !have.contains($0.lowercased()) }
        if !added.isEmpty {
            notes.opportunities = ([notes.opportunities] + added)
                .filter { !$0.isEmpty }.joined(separator: "\n")
            changes.append("Opportunities")
        }
        if !previous.isEmpty {
            let day = date.formatted(date: .abbreviated, time: .omitted)
            notes.history.append("\(ContactNotes.historyPrefix) \(day): " + previous.joined(separator: " · "))
        }
        result.notes = notes.composed
        return (result, changes)
    }

    private enum Kind { case name, text, email, phone, url }

    /// "21300" for "6422 1300": too short to be a number, or the tail of the
    /// one already saved (a misread). The saved number stays.
    static func partial(_ new: String, of old: String) -> Bool {
        let n = new.filter { $0.isASCII && $0.isNumber }
        let o = old.filter { $0.isASCII && $0.isNumber }
        if n.count < 7 { return true }
        return !o.isEmpty && n.count < o.count && o.hasSuffix(n)
    }

    private static func same(_ a: String, _ b: String, _ kind: Kind, _ countryCode: String) -> Bool {
        switch kind {
        case .name:
            return ContactMatcher.nameKey(a) == ContactMatcher.nameKey(b)
        case .email:
            return ContactMatcher.normalizedEmail(a) == ContactMatcher.normalizedEmail(b)
        case .phone:
            return ContactMatcher.samePhone(ContactMatcher.phoneKey(a, countryCode),
                                            ContactMatcher.phoneKey(b, countryCode))
        case .url:
            let key = { (s: String) -> String in
                var u = s.trimmed.lowercased()
                for prefix in ["https://", "http://", "www."] where u.hasPrefix(prefix) { u.removeFirst(prefix.count) }
                while u.hasSuffix("/") { u.removeLast() }
                return u
            }
            return key(a) == key(b)
        case .text:
            let squash = { (s: String) in
                s.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }
            return squash(a) == squash(b)
        }
    }
}

extension ContactMatcher {

    /// The form's starting point for a capture: the matched record updated
    /// with it, or the capture as a new contact.
    static func draft(for captured: Contact, contacts: [Contact], leads: [Lead],
                      countryCode: String) -> (contact: Contact, merge: ContactMerge?) {
        guard let match = bestMatch(for: captured, contacts: contacts, leads: leads,
                                    countryCode: countryCode) else {
            return (captured, nil)
        }
        let base: Contact = switch match {
        case .contact(let c): c
        case .lead(let l): l.toContact()
        }
        let (merged, changes) = base.merged(with: captured, countryCode: countryCode)
        return (merged, ContactMerge(match: match, changes: changes, asNew: captured))
    }
}
