import Contacts
import Foundation

/// Copies LahLah Card contacts into the iPhone's Contacts, so the person shows
/// up by name in Phone, Messages and WhatsApp (WhatsApp has no API to add a
/// contact: it names chats from the phone's address book).
///
/// Runs when a contact is saved (`AccountStore.saveContact`) and when you tap
/// WhatsApp on one, unless Settings → Contacts → "Save to iPhone Contacts" is
/// off. Someone already in the phone (same LahLah Card contact, phone number or
/// email) is completed, never duplicated or overwritten: only missing details
/// are added.
enum PhoneContacts {
    /// Device setting, on by default.
    static let enabledKey = "tapcard.saveToPhoneContacts"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    static var isDenied: Bool {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        return status == .denied || status == .restricted
    }

    enum Outcome: Equatable, Sendable { case added, updated, unchanged, denied, skipped }

    struct Phone: Equatable, Sendable {
        var label: String
        /// "+65 9022 4491"
        var number: String
    }

    /// What goes into the phone's contact.
    struct Entry: Equatable, Sendable {
        var givenName = ""
        var familyName = ""
        var company = ""
        var jobTitle = ""
        var phones: [Phone] = []
        var email = ""
        var address = ""
        var website = ""
        var linkedin = ""

        var isEmpty: Bool { givenName.isEmpty && familyName.isEmpty && phones.isEmpty && email.isEmpty }
    }

    /// The phone-contact fields for `contact`. Numbers are international, so
    /// WhatsApp matches them; a WhatsApp number equal to the mobile is not repeated.
    static func entry(for contact: Contact, office: String? = nil, countryCode: String) -> Entry {
        var entry = Entry()
        let name = contact.name.trimmed
        // Last word as the family name: Contacts shows "given family", so the
        // name reads exactly as typed whatever its order.
        if let space = name.lastIndex(of: " ") {
            entry.givenName = String(name[..<space]).trimmed
            entry.familyName = String(name[name.index(after: space)...]).trimmed
        } else {
            entry.givenName = name
        }
        entry.company = contact.company.trimmed
        entry.jobTitle = contact.position.trimmed

        var seen = Set<String>()
        for (label, raw) in [(CNLabelPhoneNumberMobile, contact.phone),
                             ("WhatsApp", contact.whatsapp),
                             (CNLabelWork, office ?? contact.officePhone)] {
            let digits = PhoneNumber.internationalDigits(raw, countryCode: countryCode)
            guard digits.count >= 7, seen.insert(digits).inserted else { continue }
            entry.phones.append(Phone(label: label, number: PhoneNumber.display(digits: digits, countryCode: countryCode)))
        }
        let email = contact.email.trimmed
        if email.contains("@") { entry.email = email }
        entry.address = contact.address.trimmed
        entry.website = contact.website.trimmed
        entry.linkedin = contact.linkedin.trimmed
        return entry
    }

    /// Adds or completes `contact` in the iPhone's Contacts. Asks for access
    /// the first time; does nothing when the setting is off or access is denied.
    @discardableResult
    static func save(_ contact: Contact, office: String? = nil, countryCode: String) async -> Outcome {
        guard isEnabled else { return .skipped }
        let entry = entry(for: contact, office: office, countryCode: countryCode)
        guard !entry.isEmpty else { return .skipped }
        guard await authorize() else { return .denied }
        let summary = await Writer.shared.write([Job(id: contact.id, entry: entry)], skipLinked: false)
        return summary.added > 0 ? .added : summary.updated > 0 ? .updated : .unchanged
    }

    struct Summary: Equatable, Sendable {
        var added = 0, updated = 0, unchanged = 0
        var denied = false
        var total: Int { added + updated + unchanged }
    }

    /// Puts every LahLah Card contact on the phone: runs at launch and after the
    /// contacts list loads, so contacts made on the web or Android arrive too.
    /// A contact copied before is skipped (deleting it from the phone sticks)
    /// unless `everyone` is set (Settings → "Add all contacts now").
    @discardableResult
    static func saveAll(_ contacts: [Contact], countryCode: String, everyone: Bool = false) async -> Summary {
        guard isEnabled || everyone else { return Summary() }
        let linked = Writer.links
        let jobs = contacts.compactMap { contact -> Job? in
            guard !contact.id.isEmpty, everyone || linked[contact.id] == nil else { return nil }
            let entry = entry(for: contact, countryCode: countryCode)
            return entry.isEmpty ? nil : Job(id: contact.id, entry: entry)
        }
        guard !jobs.isEmpty else { return Summary() }
        guard await authorize() else { return Summary(denied: true) }
        return await Writer.shared.write(jobs, skipLinked: !everyone)
    }

    // ─── Store access ───────────────────────────────────────────────────────

    struct Job: Sendable {
        /// LahLah Card contact id ("" for none).
        var id: String
        var entry: Entry
    }

    /// One writer, so the launch pass, the Contacts-tab pass and a save never
    /// add the same person twice. Its work has no suspension points.
    private actor Writer {
        static let shared = Writer()
        private static let linksKey = "tapcard.phoneContactIDs"

        /// LahLah Card contact id → the phone contact's identifier.
        nonisolated static var links: [String: String] {
            UserDefaults.standard.dictionary(forKey: linksKey) as? [String: String] ?? [:]
        }

        func write(_ jobs: [Job], skipLinked: Bool) -> Summary {
            let store = CNContactStore()
            var links = Self.links
            var summary = Summary()
            for job in jobs {
                let known = job.id.isEmpty ? nil : links[job.id]
                if skipLinked && known != nil { continue }
                let result = PhoneContacts.write(job.entry, knownID: known, in: store)
                switch result.outcome {
                case .added: summary.added += 1
                case .updated: summary.updated += 1
                default: summary.unchanged += 1
                }
                if let identifier = result.identifier, !job.id.isEmpty { links[job.id] = identifier }
            }
            UserDefaults.standard.set(links, forKey: Self.linksKey)
            return summary
        }
    }

    private static func authorize() async -> Bool {
        func allowed() -> Bool {
            let status = CNContactStore.authorizationStatus(for: .contacts)
            return status == .authorized || status == .limited
        }
        if allowed() { return true }
        guard CNContactStore.authorizationStatus(for: .contacts) == .notDetermined else { return false }
        _ = try? await CNContactStore().requestAccess(for: .contacts)
        return allowed()
    }

    fileprivate struct WriteResult: Sendable {
        var outcome: Outcome
        var identifier: String?
    }

    private static var keys: [CNKeyDescriptor] {
        [CNContactIdentifierKey, CNContactGivenNameKey, CNContactFamilyNameKey,
         CNContactOrganizationNameKey, CNContactJobTitleKey, CNContactPhoneNumbersKey,
         CNContactEmailAddressesKey, CNContactPostalAddressesKey, CNContactUrlAddressesKey,
         CNContactSocialProfilesKey].map { $0 as CNKeyDescriptor }
    }

    /// Blocking Contacts work, off the main actor. One save request per
    /// person, so one bad entry never stops the rest.
    fileprivate static func write(_ entry: Entry, knownID: String?, in store: CNContactStore) -> WriteResult {
        let request = CNSaveRequest()
        do {
            if let existing = find(entry, knownID: knownID, in: store) {
                let updated = existing.mutableCopy() as! CNMutableContact
                guard merge(entry, into: updated) else {
                    return WriteResult(outcome: .unchanged, identifier: existing.identifier)
                }
                request.update(updated)
                try store.execute(request)
                return WriteResult(outcome: .updated, identifier: existing.identifier)
            }
            let new = makeContact(entry)
            request.add(new, toContainerWithIdentifier: nil)
            try store.execute(request)
            return WriteResult(outcome: .added, identifier: new.identifier)
        } catch {
            return WriteResult(outcome: .unchanged, identifier: nil)
        }
    }

    /// The same person already in the phone: the contact saved for this
    /// LahLah Card contact before, else one with the same number, else the same email.
    private static func find(_ entry: Entry, knownID: String?, in store: CNContactStore) -> CNContact? {
        if let knownID, let contact = try? store.unifiedContact(withIdentifier: knownID, keysToFetch: keys) {
            return contact
        }
        for phone in entry.phones {
            let predicate = CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: phone.number))
            if let contact = try? store.unifiedContacts(matching: predicate, keysToFetch: keys).first {
                return contact
            }
        }
        if !entry.email.isEmpty {
            let predicate = CNContact.predicateForContacts(matchingEmailAddress: entry.email)
            if let contact = try? store.unifiedContacts(matching: predicate, keysToFetch: keys).first {
                return contact
            }
        }
        return nil
    }

    // ─── Field mapping (unit-tested) ────────────────────────────────────────

    static func makeContact(_ entry: Entry) -> CNMutableContact {
        let contact = CNMutableContact()
        _ = merge(entry, into: contact)
        return contact
    }

    /// Adds what `entry` has and `contact` lacks; never replaces a value.
    /// Returns whether anything changed.
    static func merge(_ entry: Entry, into contact: CNMutableContact) -> Bool {
        var changed = false
        if contact.givenName.isEmpty && contact.familyName.isEmpty
            && (!entry.givenName.isEmpty || !entry.familyName.isEmpty) {
            contact.givenName = entry.givenName
            contact.familyName = entry.familyName
            changed = true
        }
        if contact.organizationName.isEmpty && !entry.company.isEmpty {
            contact.organizationName = entry.company
            changed = true
        }
        if contact.jobTitle.isEmpty && !entry.jobTitle.isEmpty {
            contact.jobTitle = entry.jobTitle
            changed = true
        }
        // A number counts as there when its last 8 digits match one already saved.
        func tail(_ s: String) -> String { String(s.filter(\.isNumber).suffix(8)) }
        let have = Set(contact.phoneNumbers.map { tail($0.value.stringValue) })
        for phone in entry.phones where !have.contains(tail(phone.number)) {
            contact.phoneNumbers.append(CNLabeledValue(label: phone.label, value: CNPhoneNumber(stringValue: phone.number)))
            changed = true
        }
        if !entry.email.isEmpty,
           !contact.emailAddresses.contains(where: { ($0.value as String).caseInsensitiveCompare(entry.email) == .orderedSame }) {
            contact.emailAddresses.append(CNLabeledValue(label: CNLabelWork, value: entry.email as NSString))
            changed = true
        }
        if contact.postalAddresses.isEmpty && !entry.address.isEmpty {
            let postal = CNMutablePostalAddress()
            postal.street = entry.address
            contact.postalAddresses = [CNLabeledValue(label: CNLabelWork, value: postal)]
            changed = true
        }
        if !entry.website.isEmpty && !contact.urlAddresses.contains(where: { ($0.value as String) == entry.website }) {
            contact.urlAddresses.append(CNLabeledValue(label: CNLabelURLAddressHomePage, value: entry.website as NSString))
            changed = true
        }
        if !entry.linkedin.isEmpty
            && !contact.socialProfiles.contains(where: { $0.value.service == CNSocialProfileServiceLinkedIn }) {
            let profile = CNSocialProfile(urlString: entry.linkedin, username: nil, userIdentifier: nil,
                                          service: CNSocialProfileServiceLinkedIn)
            contact.socialProfiles.append(CNLabeledValue(label: nil, value: profile))
            changed = true
        }
        return changed
    }
}
