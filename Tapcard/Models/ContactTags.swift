import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// Categories for contacts.
//
// A contact's categories are its `tags` — a comma-separated string, the same
// field the web CRM shows and edits ("vip, event, referral"), so they sync.
// The list of categories to choose from is kept per account on this device:
// it starts with Work, Personal, Business, Clients and Investors, can be added to,
// renamed and trimmed, and picks up any tag a contact already carries (one
// typed on the web, say).
// ─────────────────────────────────────────────────────────────────────────────

enum ContactTags {
    static let defaults = ["Work", "Personal", "Business", "Clients", "Investors"]
    static let maxLength = 30

    /// "work, VIP ,, Work" → ["work", "VIP"]: trimmed, blanks and repeats
    /// (ignoring case) dropped, order kept.
    static func parse(_ raw: String) -> [String] {
        var seen = Set<String>()
        return raw.split(separator: ",")
            .map { String($0).trimmed }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    static func join(_ tags: [String]) -> String {
        tags.joined(separator: ", ")
    }

    /// A category name as typed: trimmed, inner spaces collapsed, no commas
    /// (the separator), at most 30 characters. Empty when nothing is left.
    static func clean(_ name: String) -> String {
        let words = name.replacingOccurrences(of: ",", with: " ")
            .split(whereSeparator: \.isWhitespace)
        return String(words.joined(separator: " ").prefix(maxLength))
    }

    static func same(_ a: String, _ b: String) -> Bool {
        a.caseInsensitiveCompare(b) == .orderedSame
    }
}

extension Contact {
    /// The contact's categories, parsed from `tags`.
    var tagList: [String] {
        get { ContactTags.parse(tags) }
        set { tags = ContactTags.join(newValue) }
    }

    func hasTag(_ tag: String) -> Bool {
        tagList.contains { ContactTags.same($0, tag) }
    }
}
