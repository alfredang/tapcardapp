import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// The structure inside a contact's `notes`.
//
// The backend Contact has no office-phone, website or LinkedIn columns, so
// those travel as labelled lines in `notes` ("Office: …", "Website: …",
// "LinkedIn: …"), which is how scanned cards have always saved them, and how
// the web CRM shows them. The app reads them into their own fields (the
// Company section) and writes them back in the same form. The rest of the
// notes is the contact's opportunities (free text), followed by any
// "Before the card scanned on …" lines a re-scan added.
// ─────────────────────────────────────────────────────────────────────────────

struct ContactNotes: Equatable {
    var office = ""
    var website = ""
    var linkedin = ""
    /// Free text: follow-ups, opportunities.
    var opportunities = ""
    /// "Before the card scanned on …: Email: … · Company: …", oldest first.
    var history: [String] = []

    static let historyPrefix = "Before the card scanned on"
    private static var labels: [(String, WritableKeyPath<ContactNotes, String>)] { [
        ("Office:", \.office), ("Website:", \.website), ("LinkedIn:", \.linkedin),
    ] }

    init(office: String = "", website: String = "", linkedin: String = "",
         opportunities: String = "", history: [String] = []) {
        self.office = office
        self.website = website
        self.linkedin = linkedin
        self.opportunities = opportunities
        self.history = history
    }

    init(parsing notes: String) {
        var free: [String] = []
        lines: for raw in notes.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let line = raw.trimmed
            if line.hasPrefix(Self.historyPrefix) {
                history.append(line)
                continue
            }
            for (label, path) in Self.labels where self[keyPath: path].isEmpty
                && line.lowercased().hasPrefix(label.lowercased()) {
                let value = String(line.dropFirst(label.count)).trimmed
                if !value.isEmpty {
                    self[keyPath: path] = value
                    continue lines
                }
            }
            free.append(raw)
        }
        opportunities = free.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Back to the `notes` string: labelled lines, opportunities, history.
    var composed: String {
        var parts: [String] = []
        for (label, path) in Self.labels {
            let value = self[keyPath: path].trimmed
            if !value.isEmpty { parts.append("\(label) \(value)") }
        }
        let text = opportunities.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { parts.append(text) }
        parts += history
        return parts.joined(separator: "\n")
    }
}

extension Contact {
    private var parsedNotes: ContactNotes {
        get { ContactNotes(parsing: notes) }
        set { notes = newValue.composed }
    }

    /// Office line, from the notes.
    var officePhone: String {
        get { parsedNotes.office }
        set { parsedNotes.office = newValue }
    }

    var website: String {
        get { parsedNotes.website }
        set { parsedNotes.website = newValue }
    }

    var linkedin: String {
        get { parsedNotes.linkedin }
        set { parsedNotes.linkedin = newValue }
    }

    /// The notes' free text: follow-ups and opportunities.
    var opportunities: String {
        get { parsedNotes.opportunities }
        set { parsedNotes.opportunities = newValue }
    }

    var noteHistory: [String] { parsedNotes.history }
}
