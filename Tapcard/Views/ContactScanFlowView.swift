import SwiftUI

/// Scan someone else's paper business card into Contacts: one photo, read
/// on-device the same way as your own card, then the contact form pre-filled
/// to check and save. Synced to the web CRM like any other contact.
///
/// The card photo is kept with the contact (in the account, see `CardImageStore`) and
/// shown at the top of its form. Scanning someone who is already in Contacts
/// or Leads updates that record with the card's new details and photo instead
/// of adding a duplicate.
struct ContactScanFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AccountStore.self) private var account
    /// Called with the contact as the server saved it.
    var onSaved: (Contact) -> Void = { _ in }

    @State private var stage: Stage = .scanning
    @State private var keptSeparate = false

    struct Review: Equatable {
        var contact: Contact
        var image: UIImage
        var merge: ContactMerge?
    }

    enum Stage: Equatable {
        case scanning
        case reading
        case review(Review)
    }

    var body: some View {
        switch stage {
        case .scanning:
            CardScannerView(
                onScan: { image in Task { await read(image) } },
                onCancel: { dismiss() }
            )
            .ignoresSafeArea()
        case .reading:
            VStack(spacing: 18) {
                ProgressView().controlSize(.large)
                Text("Reading the card…").font(.headline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
        case .review(let review):
            // The form's Save and Cancel both dismiss this whole flow.
            ContactEditSheet(
                contact: review.contact,
                cardImage: review.image,
                merge: review.merge,
                onKeepSeparate: { keptSeparate = true }
            ) { try await save($0, review: review) }
        }
    }

    private func read(_ image: UIImage) async {
        stage = .reading
        // Who's already saved, fetched while the card is read. Offline or
        // signed out: no match, the scan is simply a new contact.
        let token = account.token ?? ""
        async let existingContacts = token.isEmpty ? nil : try? TapcardAPI.fetchContacts(token: token)
        async let existingLeads = token.isEmpty ? nil : try? TapcardAPI.fetchLeads(token: token)

        // A card that can't be read still opens the form, empty, to fill in.
        var scanned = Contact()
        if let cgImage = image.cgImage, let (card, _) = try? await ScanViewModel.read(cgImage) {
            scanned = card.toContact()
        }
        let draft = ContactMatcher.draft(for: scanned,
                                         contacts: await existingContacts ?? [],
                                         leads: await existingLeads ?? [],
                                         countryCode: account.preferences.countryCode)
        stage = .review(Review(contact: draft.contact, image: image, merge: draft.merge))
    }

    private func save(_ contact: Contact, review: Review) async throws {
        do {
            var saved = try await account.saveContact(contact)
            if let version = await CardImageStore.shared.save(review.image, for: saved.id, token: account.token) {
                saved.cardImageAt = version
            }
            // A matched lead is now this contact: clear it from the inbox.
            if !keptSeparate, case .lead(let lead)? = review.merge?.match, let token = account.token {
                try? await TapcardAPI.deleteLead(token: token, id: lead.id)
            }
            onSaved(saved)
        } catch APIError.sessionExpired {
            // The contact reopens after sign-in (RootView); keep its photo too.
            await CardImageStore.shared.save(review.image, for: CardImageStore.pendingID, token: nil)
            throw APIError.sessionExpired
        }
    }
}
