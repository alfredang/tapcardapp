import Foundation

/// A person you've saved — the iOS twin of the web app's `Contact` model.
/// Populated by hand, by saving a captured `Lead`, from a scanned QR code,
/// or from a scanned paper business card.
/// Synced to the shared backend so it also appears in the web CRM.
struct Contact: Codable, Identifiable, Equatable, Sendable {
    var id: String = ""
    var name: String = ""
    var company: String = ""
    var position: String = ""
    var email: String = ""
    var phone: String = ""
    var whatsapp: String = ""
    var address: String = ""
    var notes: String = ""
    var tags: String = ""
    /// When the contact's card photo last changed on the server (ISO), ""
    /// when it has none. Read-only: set by the server on photo upload.
    var cardImageAt: String = ""

    var displayName: String {
        !name.isEmpty ? name : (!company.isEmpty ? company : (!email.isEmpty ? email : "Unnamed contact"))
    }

    /// Secondary line: "Position · Company" with whichever parts exist.
    var subtitle: String {
        [position, company].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// A lead captured from one of your public web cards — someone filled in the
/// "share your details" form. Read-only: save it as a `Contact` or dismiss it.
struct Lead: Codable, Identifiable, Equatable, Sendable {
    var id: String = ""
    var name: String = ""
    var email: String = ""
    var phone: String = ""
    var company: String = ""
    var message: String = ""
    var source: String = "card"
    var createdAt: String = ""

    var displayName: String {
        !name.isEmpty ? name : (!email.isEmpty ? email : "New lead")
    }

    func toContact() -> Contact {
        Contact(name: name, company: company, email: email, phone: phone, notes: message)
    }
}

extension BusinessCard {
    /// Someone else's scanned card as a contact. Contacts have no website,
    /// landline or LinkedIn field, so those go into the notes.
    func toContact() -> Contact {
        let mobileFirst = mobile.trimmed.isEmpty ? officePhone.trimmed : mobile.trimmed
        // No app can check whether a number is on WhatsApp; a card's mobile
        // usually is, so it fills an empty WhatsApp (never the office line).
        let whatsappNumber = whatsapp.trimmed.isEmpty ? mobile.trimmed : whatsapp.trimmed
        var notes: [String] = []
        if !mobile.trimmed.isEmpty, !officePhone.trimmed.isEmpty { notes.append("Office: \(officePhone.trimmed)") }
        if !website.trimmed.isEmpty { notes.append("Website: \(website.trimmed)") }
        if !linkedin.trimmed.isEmpty { notes.append("LinkedIn: \(linkedin.trimmed)") }
        return Contact(name: fullName.trimmed, company: company.trimmed, position: jobTitle.trimmed,
                       email: email.trimmed, phone: mobileFirst, whatsapp: whatsappNumber,
                       address: composedAddress, notes: notes.joined(separator: "\n"))
    }
}

/// An opportunity (the web CRM's Task model, synced to the backend): what
/// to pursue with a contact, with a priority and tags. Named `CRMTask` to
/// avoid clashing with Swift Concurrency's `Task`.
struct CRMTask: Codable, Identifiable, Equatable, Sendable {
    var id: String = ""
    var title: String = ""
    var type: String = "FOLLOW_UP"  // FOLLOW_UP | REMINDER | MEETING
    var status: String = "TODO"     // TODO | IN_PROGRESS | DONE
    var dueAt: String?
    var contactId: String?
    var priority: String = "MEDIUM" // LOW | MEDIUM | HIGH
    /// Comma-separated, like a contact's categories.
    var tags: String = ""
    var createdAt: String = ""

    var isDone: Bool { status == "DONE" }

    static let priorities = ["HIGH", "MEDIUM", "LOW"]
    static func priorityLabel(_ priority: String) -> String { priority.lowercased().capitalizedFirst }
    /// High first.
    var priorityRank: Int { Self.priorities.firstIndex(of: priority) ?? 1 }

    var tagList: [String] {
        get { ContactTags.parse(tags) }
        set { tags = ContactTags.join(newValue) }
    }

    /// Topics offered for an opportunity before any are in use.
    static let defaultTags = ["Training", "Project", "Proposal", "Consulting", "Partnership"]

    static let types = ["FOLLOW_UP", "REMINDER", "MEETING"]

    /// "FOLLOW_UP" -> "Follow up".
    static func typeLabel(_ type: String) -> String {
        type.split(separator: "_")
            .map { $0.lowercased() }
            .joined(separator: " ")
            .capitalizedFirst
    }
}

extension CRMTask {
    // Tolerant: a server without priority/tags yet still decodes.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        type = (try? c.decodeIfPresent(String.self, forKey: .type)) ?? "FOLLOW_UP"
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? "TODO"
        dueAt = try? c.decodeIfPresent(String.self, forKey: .dueAt)
        contactId = try? c.decodeIfPresent(String.self, forKey: .contactId)
        priority = (try? c.decodeIfPresent(String.self, forKey: .priority)) ?? "MEDIUM"
        tags = (try? c.decodeIfPresent(String.self, forKey: .tags)) ?? ""
        createdAt = (try? c.decodeIfPresent(String.self, forKey: .createdAt)) ?? ""
    }
}

/// A calendar appointment / booking — the iOS twin of the web CRM's model.
struct Appointment: Codable, Identifiable, Equatable, Sendable {
    var id: String = ""
    /// The contact it's with, when booked from the app.
    var contactId: String?
    var name: String = ""
    var email: String?
    var startAt: String = ""  // ISO-8601 instant
    var endAt: String = ""    // ISO-8601 instant
    var status: String = "REQUESTED"  // REQUESTED | CONFIRMED | CANCELLED | COMPLETED
    var notes: String?
    var createdAt: String = ""

    static func statusLabel(_ status: String) -> String { status.lowercased().capitalizedFirst }
}

/// Headline counts across all of the user's cards.
/// Views and taps on your cards; leads = everyone in your Leads list (card
/// form, app, import); contacts = your saved contacts.
struct AnalyticsTotals: Codable, Equatable, Sendable {
    var views: Int = 0
    var taps: Int = 0
    var leads: Int = 0
    var contacts: Int = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        views = (try? c.decodeIfPresent(Int.self, forKey: .views)) ?? 0
        taps = (try? c.decodeIfPresent(Int.self, forKey: .taps)) ?? 0
        leads = (try? c.decodeIfPresent(Int.self, forKey: .leads)) ?? 0
        contacts = (try? c.decodeIfPresent(Int.self, forKey: .contacts)) ?? 0
    }
}

/// Per-card performance row.
struct CardStats: Codable, Identifiable, Equatable, Sendable {
    var id: String = ""
    var name: String = ""
    var slug: String = ""
    var views: Int = 0
    var taps: Int = 0
    var leads: Int = 0

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        slug = (try? c.decodeIfPresent(String.self, forKey: .slug)) ?? ""
        views = (try? c.decodeIfPresent(Int.self, forKey: .views)) ?? 0
        taps = (try? c.decodeIfPresent(Int.self, forKey: .taps)) ?? 0
        leads = (try? c.decodeIfPresent(Int.self, forKey: .leads)) ?? 0
    }
}

/// Card-performance summary — mirrors GET /api/mobile/analytics (the same
/// numbers as the web's /analytics). `byType` maps raw event names (VIEW,
/// QR_SCAN, …) to counts; `labels` gives their display names.
struct AnalyticsSummary: Codable, Equatable, Sendable {
    var totals = AnalyticsTotals()
    var last30d = AnalyticsTotals()
    var byType: [String: Int] = [:]
    var labels: [String: String] = [:]
    var cards: [CardStats] = []

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totals = (try? c.decodeIfPresent(AnalyticsTotals.self, forKey: .totals)) ?? AnalyticsTotals()
        byType = (try? c.decodeIfPresent([String: Int].self, forKey: .byType)) ?? [:]
        labels = (try? c.decodeIfPresent([String: String].self, forKey: .labels)) ?? [:]
        cards = (try? c.decodeIfPresent([CardStats].self, forKey: .cards)) ?? []
        if let recent = try? c.decodeIfPresent(AnalyticsTotals.self, forKey: .last30d) {
            last30d = recent
        } else {
            // Servers before 1.7.0 sent only the views.
            last30d.views = (try? c.decodeIfPresent(Int.self, forKey: .last30dViews)) ?? 0
        }
    }

    private enum CodingKeys: String, CodingKey {
        case totals, last30d, last30dViews, byType, labels, cards
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(totals, forKey: .totals)
        try c.encode(last30d, forKey: .last30d)
        try c.encode(byType, forKey: .byType)
        try c.encode(labels, forKey: .labels)
        try c.encode(cards, forKey: .cards)
    }

    /// Display name for an event type: the server's, else ours.
    func label(for type: String) -> String {
        if let label = labels[type], !label.isEmpty { return label }
        return Self.fallbackLabels[type] ?? type.replacingOccurrences(of: "_", with: " ").lowercased().capitalizedFirst
    }

    static let fallbackLabels: [String: String] = [
        "VIEW": "Card views", "QR_SCAN": "QR scans", "WHATSAPP_CLICK": "WhatsApp clicks",
        "VCF_DOWNLOAD": "Contact downloads", "EMAIL_CLICK": "Email clicks",
        "PHONE_CLICK": "Phone clicks", "WEBSITE_CLICK": "Website clicks",
        "SOCIAL_CLICK": "Social clicks", "LEAD_SUBMIT": "Lead forms sent",
    ]
}

extension String {
    var capitalizedFirst: String {
        guard let first = first else { return self }
        return first.uppercased() + dropFirst()
    }
}

/// ISO-8601 helpers for the planner's `dueAt` / `startAt` / `endAt` instants.
enum ISO8601 {
    static func date(from string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    static func string(from date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
