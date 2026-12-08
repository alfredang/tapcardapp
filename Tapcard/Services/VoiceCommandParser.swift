import Foundation
import FoundationModels

/// What was said, as an opportunity or an appointment, linked to one of the
/// user's contacts. Apple Intelligence (on-device) reads the sentence when
/// available; rules do it otherwise. Dates always go through
/// `NSDataDetector`, which understands "next Tuesday at 3pm" in the user's
/// locale and time zone, so the model never does date arithmetic.
enum VoiceCommandParser {

    struct OpportunityResult: Equatable {
        var title = ""
        var priority = "MEDIUM"
        var tags: [String] = []
        var contactId: String?
        /// A name that was said but isn't in Contacts.
        var unknownName = ""
        var due: Date?
    }

    struct AppointmentResult: Equatable {
        var contactId: String?
        var unknownName = ""
        var start: Date?
        var minutes = 60
        var topic = ""
    }

    // MARK: - Opportunity

    static func opportunity(from text: String, contacts: [Contact], knownTags: [String],
                            useAI: Bool = true, now: Date = .now) async -> OpportunityResult {
        var result = heuristicOpportunity(from: text, contacts: contacts, knownTags: knownTags, now: now)
        guard useAI, #available(iOS 26.0, *), VoiceAI.isAvailable,
              let ai = try? await VoiceAI.opportunity(from: text, knownTags: knownTags) else { return result }
        if !ai.title.trimmed.isEmpty { result.title = ai.title.trimmed.capitalizedFirst }
        result.priority = priority(ai.priority) ?? result.priority
        let tags = ai.tags.map(\.trimmed).filter { !$0.isEmpty }
        if !tags.isEmpty { result.tags = canonical(tags, knownTags: knownTags) }
        if !ai.personName.trimmed.isEmpty, result.contactId == nil {
            result.contactId = ContactResolver.match(name: ai.personName, in: contacts)?.id
            result.unknownName = result.contactId == nil ? ai.personName.trimmed : ""
        }
        if !ai.whenPhrase.trimmed.isEmpty, let date = detectDate(in: ai.whenPhrase, now: now) { result.due = date }
        return result
    }

    static func heuristicOpportunity(from text: String, contacts: [Contact], knownTags: [String],
                                     now: Date = .now) -> OpportunityResult {
        var result = OpportunityResult()
        var title = text.trimmed
        // Spoken framing, not part of the opportunity.
        title = title.replacingOccurrences(
            of: #"^(please\s+)?((add|create|new|log|note|record)\s+(an?\s+|new\s+)?)?(opportunity|opportunities)\s*(to|for|:|-)?\s*"#,
            with: "", options: [.regularExpression, .caseInsensitive])
        title = title.replacingOccurrences(of: #"^remind me to\s+"#, with: "",
                                           options: [.regularExpression, .caseInsensitive])

        let lower = text.lowercased()
        // Low first: "not urgent" also contains "urgent".
        if lower.range(of: #"\b(low priority|not urgent|not important|someday|whenever)\b"#, options: .regularExpression) != nil {
            result.priority = "LOW"
        } else if lower.range(of: #"\b(urgent|urgently|high priority|top priority|important|asap)\b"#, options: .regularExpression) != nil {
            result.priority = "HIGH"
        }
        title = title.replacingOccurrences(
            of: #"[,.]?\s*\b(it'?s\s+)?(not urgent|not important|urgent|high priority|top priority|low priority|medium priority|asap)\b[,.]?"#,
            with: "", options: [.regularExpression, .caseInsensitive])

        if let found = ContactResolver.find(in: text, contacts: contacts) {
            result.contactId = found.contact.id
            title = title.replacingOccurrences(
                of: #"\s*\b(with|for|from|to|at)?\s*"# + NSRegularExpression.escapedPattern(for: found.spoken) + #"('s)?"#,
                with: "", options: [.regularExpression, .caseInsensitive])
        }
        if let (date, range) = detectDateRange(in: title, now: now) {
            result.due = date
            title = title.replacingCharacters(in: range, with: "")
                .replacingOccurrences(of: #"\s*\b(by|on|before|due)\s*$"#, with: "",
                                      options: [.regularExpression, .caseInsensitive])
        }
        result.title = title.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:-")).capitalizedFirst
        result.tags = heuristicTags(in: text, knownTags: knownTags)
        return result
    }

    private static let topicWords: [(String, String)] = [
        (#"\btrain(ing|ings)?\b"#, "Training"), (#"\bprojects?\b"#, "Project"),
        (#"\b(proposal|quotation|quote)s?\b"#, "Proposal"), (#"\bconsult(ing|ancy)?\b"#, "Consulting"),
        (#"\bpartner(ship)?s?\b"#, "Partnership"), (#"\bco-?pilot\b"#, "Copilot"),
        (#"\b(ai|artificial intelligence)\b"#, "AI"), (#"\bworkshops?\b"#, "Workshop"),
        (#"\bcourses?\b"#, "Course"), (#"\bfunding|grants?\b"#, "Funding"),
    ]

    static func heuristicTags(in text: String, knownTags: [String]) -> [String] {
        var tags: [String] = []
        for tag in knownTags where text.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: tag) + #"s?\b"#,
                                              options: [.regularExpression, .caseInsensitive]) != nil {
            tags.append(tag)
        }
        for (pattern, tag) in topicWords where text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
            tags.append(tag)
        }
        return Array(canonical(tags, knownTags: knownTags).prefix(4))
    }

    /// Use the spelling of a tag already in use; drop repeats.
    static func canonical(_ tags: [String], knownTags: [String]) -> [String] {
        var seen = Set<String>()
        return tags.compactMap { tag in
            let name = knownTags.first { $0.caseInsensitiveCompare(tag) == .orderedSame } ?? tag.capitalizedFirst
            return seen.insert(name.lowercased()).inserted ? name : nil
        }
    }

    private static func priority(_ raw: String) -> String? {
        let p = raw.trimmed.uppercased()
        return CRMTask.priorities.contains(p) ? p : nil
    }

    // MARK: - Appointment

    static func appointment(from text: String, contacts: [Contact], useAI: Bool = true,
                            now: Date = .now) async -> AppointmentResult {
        var result = heuristicAppointment(from: text, contacts: contacts, now: now)
        guard useAI, #available(iOS 26.0, *), VoiceAI.isAvailable,
              let ai = try? await VoiceAI.appointment(from: text) else { return result }
        if !ai.personName.trimmed.isEmpty, result.contactId == nil {
            result.contactId = ContactResolver.match(name: ai.personName, in: contacts)?.id
            result.unknownName = result.contactId == nil ? ai.personName.trimmed : ""
        }
        if !ai.whenPhrase.trimmed.isEmpty, let date = detectDate(in: ai.whenPhrase, now: now) { result.start = date }
        if (5...600).contains(ai.durationMinutes) { result.minutes = ai.durationMinutes }
        if !ai.topic.trimmed.isEmpty { result.topic = ai.topic.trimmed.capitalizedFirst }
        return result
    }

    static func heuristicAppointment(from text: String, contacts: [Contact], now: Date = .now) -> AppointmentResult {
        var result = AppointmentResult()
        if let found = ContactResolver.find(in: text, contacts: contacts) {
            result.contactId = found.contact.id
        }
        result.start = detectDate(in: text, now: now)
        let lower = text.lowercased()
        if let m = lower.range(of: #"for (\d+)\s*(minutes|mins|min)"#, options: .regularExpression) {
            result.minutes = Int(lower[m].filter(\.isNumber)) ?? 60
        } else if let m = lower.range(of: #"for (\d+(\.\d+)?)\s*hours?"#, options: .regularExpression) {
            let n = Double(lower[m].filter { $0.isNumber || $0 == "." }) ?? 1
            result.minutes = Int(n * 60)
        } else if lower.contains("half an hour") || lower.contains("30 minutes") {
            result.minutes = 30
        } else if lower.contains("an hour and a half") {
            result.minutes = 90
        }
        if let r = text.range(of: #"\b(about|to discuss|regarding|re|on the topic of)\b\s+"#,
                              options: [.regularExpression, .caseInsensitive]) {
            result.topic = String(text[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " ,.")).capitalizedFirst
        }
        return result
    }

    // MARK: - Dates

    static func detectDate(in text: String, now: Date = .now) -> Date? {
        detectDateRange(in: text, now: now)?.0
    }

    private static func detectDateRange(in text: String, now: Date) -> (Date, Range<String.Index>)? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let ns = NSRange(text.startIndex..., in: text)
        guard let match = detector.matches(in: text, range: ns).first, let date = match.date,
              let range = Range(match.range, in: text) else { return nil }
        // A weekday that has already passed this week means the coming one.
        let startOfToday = Calendar.current.startOfDay(for: now)
        return (date < startOfToday && date > startOfToday.addingTimeInterval(-7 * 86400)
                ? date.addingTimeInterval(7 * 86400) : date, range)
    }
}

/// Finds which saved contact a spoken name means.
enum ContactResolver {
    /// The contact named in a sentence, and the words used for them. A full
    /// name wins; a first or last name counts only when one contact has it.
    static func find(in text: String, contacts: [Contact]) -> (contact: Contact, spoken: String)? {
        let named = contacts.filter { !$0.name.trimmed.isEmpty }
        for contact in named.sorted(by: { $0.name.count > $1.name.count }) {
            let name = cleaned(contact.name)
            if contains(text, word: name) { return (contact, name) }
        }
        var hits: [String: (Contact, String)] = [:]
        for contact in named {
            for part in cleaned(contact.name).split(separator: " ").map(String.init) where part.count >= 3 {
                if contains(text, word: part) {
                    hits[contact.id] = (contact, part)
                }
            }
        }
        if hits.count == 1, let only = hits.values.first { return (only.0, only.1) }
        return nil
    }

    /// The contact a name (from the model) means: exact, then a unique
    /// contact containing every spoken word.
    static func match(name: String, in contacts: [Contact]) -> Contact? {
        let target = cleaned(name).lowercased()
        guard !target.isEmpty else { return nil }
        if let exact = contacts.first(where: { cleaned($0.name).lowercased() == target }) { return exact }
        let words = target.split(separator: " ")
        let partial = contacts.filter { c in
            let full = cleaned(c.name).lowercased().split(separator: " ")
            return words.allSatisfy { full.contains($0) }
        }
        return partial.count == 1 ? partial[0] : nil
    }

    /// "Dr. Natalie Oh" → "Natalie Oh".
    private static func cleaned(_ name: String) -> String {
        name.replacingOccurrences(of: #"^(dr|mr|mrs|ms|prof|professor|ir)\.?\s+"#, with: "",
                                  options: [.regularExpression, .caseInsensitive]).trimmed
    }

    private static func contains(_ text: String, word: String) -> Bool {
        text.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: word) + #"\b"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }
}

/// The on-device model's reading of a spoken sentence.
@available(iOS 26.0, *)
enum VoiceAI {
    static var isAvailable: Bool { SystemLanguageModel.default.availability == .available }

    @Generable
    struct OpportunityFields {
        @Guide(description: "A short title for the opportunity in the speaker's words, without the person's name, the deadline or the priority. Start with a verb when natural, e.g. \"Explore Copilot training and projects\".")
        var title: String
        @Guide(description: "high only if the speaker says urgent, important or high priority; low only if they say low priority or not urgent; otherwise medium.", .anyOf(["low", "medium", "high"]))
        var priority: String
        @Guide(description: "One to three short topic tags, each one or two words, e.g. [\"Copilot\", \"Training\"].", .maximumCount(3))
        var tags: [String]
        @Guide(description: "The full name of the person this is with, as spoken. Empty if no person is named.")
        var personName: String
        @Guide(description: "The deadline exactly as spoken, e.g. \"next Friday\" or \"by 20 December\". Empty if none.")
        var whenPhrase: String
    }

    @Generable
    struct AppointmentFields {
        @Guide(description: "The full name of the person the meeting is with, as spoken. Empty if no person is named.")
        var personName: String
        @Guide(description: "The date and time exactly as spoken, e.g. \"next Tuesday at 3pm\". Empty if none.")
        var whenPhrase: String
        @Guide(description: "How long it lasts in minutes if said (\"for an hour\" is 60), otherwise 0.")
        var durationMinutes: Int
        @Guide(description: "What the meeting is about, in a few words. Empty if not said.")
        var topic: String
    }

    static func opportunity(from text: String, knownTags: [String]) async throws -> OpportunityFields {
        let session = LanguageModelSession(instructions: """
            The user spoke a business opportunity to note in their CRM. Read \
            the sentence and fill the fields. Prefer these existing tags when \
            they fit: \(knownTags.prefix(30).joined(separator: ", ")). Example: \
            "explore copilot training and projects with Natalie Oh, high \
            priority" gives title "Explore Copilot training and projects", \
            priority high, tags ["Copilot", "Training"], personName "Natalie Oh".
            """)
        return try await session.respond(to: text, generating: OpportunityFields.self).content
    }

    static func appointment(from text: String) async throws -> AppointmentFields {
        let session = LanguageModelSession(instructions: """
            The user spoke an appointment to book in their calendar. Fill the \
            fields from the sentence. Example: "meet Natalie Oh next Tuesday at \
            3pm for an hour to discuss Copilot training" gives personName \
            "Natalie Oh", whenPhrase "next Tuesday at 3pm", durationMinutes 60, \
            topic "Copilot training".
            """)
        return try await session.respond(to: text, generating: AppointmentFields.self).content
    }
}
