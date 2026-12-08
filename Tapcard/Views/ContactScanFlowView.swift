import SwiftUI

/// Scan someone else's paper business card into Contacts: one photo, read
/// on-device the same way as your own card, then the contact form pre-filled
/// to check and save. Synced to the web CRM like any other contact.
///
/// The card photo is kept with the contact (in the account, see `CardImageStore`) and
/// shown at the top of its form. Scanning someone who is already in Contacts
/// or Leads updates that record with the card's new details and photo instead
/// of adding a duplicate.
///
/// A screenshot (an email signature) skips the camera: it's read by
/// `SignatureReader`, and since there's no paper card, the contact's card
/// photo is a business card drawn from the saved details (`ContactBanner`).
struct ContactScanFlowView: View {
    enum Source {
        case camera
        case screenshot(UIImage)
        /// A photo of an email signature (on a screen or paper), read like a screenshot.
        case signatureCamera
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(AccountStore.self) private var account
    var source: Source = .camera
    /// Called with the contact as the server saved it.
    var onSaved: (Contact) -> Void = { _ in }

    @State private var stage: Stage = .scanning
    @State private var keptSeparate = false

    struct Review: Equatable {
        var contact: Contact
        var image: UIImage
        var merge: ContactMerge?
        /// Read from a screenshot: the card photo is drawn from the details.
        var fromScreenshot = false
    }

    enum Stage: Equatable {
        case scanning
        case reading
        case review(Review)
    }

    var body: some View {
        switch stage {
        case .scanning:
            if case .screenshot(let image) = source {
                readingView.task { await readScreenshot(image) }
            } else if case .signatureCamera = source {
                CardScannerView(
                    mode: .signature,
                    onScan: { image in Task { await readScreenshot(image) } },
                    onCancel: { dismiss() }
                )
                .ignoresSafeArea()
            } else {
                CardScannerView(
                    onScan: { image in Task { await read(image) } },
                    onCancel: { dismiss() }
                )
                .ignoresSafeArea()
            }
        case .reading:
            readingView
        case .review(let review):
            // The form's Save and Cancel both dismiss this whole flow.
            // A screenshot matched to someone who already has a card photo
            // keeps that photo: a drawn card never replaces a real one.
            let drawn = review.fromScreenshot && review.contact.cardImageAt.isEmpty
            ContactEditSheet(
                contact: review.contact,
                cardImage: review.fromScreenshot ? nil : review.image,
                bannerPreview: drawn,
                merge: review.merge,
                onKeepSeparate: { keptSeparate = true }
            ) { try await save($0, review: review) }
        }
    }

    private var readingView: some View {
        VStack(spacing: 18) {
            ProgressView().controlSize(.large)
            Text(readingLabel)
                .font(.headline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }

    private var readingLabel: String {
        switch source {
        case .camera: "Reading the card…"
        case .screenshot: "Reading the screenshot…"
        case .signatureCamera: "Reading the signature…"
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

    /// A screenshot read as an email signature, then matched like a card.
    private func readScreenshot(_ screenshot: UIImage) async {
        stage = .reading
        let token = account.token ?? ""
        async let existingContacts = token.isEmpty ? nil : try? TapcardAPI.fetchContacts(token: token)
        async let existingLeads = token.isEmpty ? nil : try? TapcardAPI.fetchLeads(token: token)

        // Unreadable: the form still opens, empty, to fill in.
        var scanned = Contact()
        if let cgImage = screenshot.cgImage, let contact = try? await SignatureReader.read(cgImage, ownEmails: ownEmails) {
            scanned = contact
        }
        let draft = ContactMatcher.draft(for: scanned,
                                         contacts: await existingContacts ?? [],
                                         leads: await existingLeads ?? [],
                                         countryCode: account.preferences.countryCode)
        stage = .review(Review(contact: draft.contact, image: screenshot, merge: draft.merge,
                               fromScreenshot: true))
    }

    /// Your addresses (account and cards): in an email header they're the To/Cc.
    private var ownEmails: Set<String> {
        Set(([account.email ?? ""] + account.cards.compactMap { $0.details?.email })
            .map { $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    /// The photo saved with the contact: the scanned card, or for a
    /// screenshot the card drawn from the details as saved (nil when the
    /// matched contact already has a photo of their own).
    private func photo(for contact: Contact, review: Review) -> UIImage? {
        guard review.fromScreenshot else { return review.image }
        guard keptSeparate || review.contact.cardImageAt.isEmpty else { return nil }
        return ContactBanner.image(for: contact)
    }

    private func save(_ contact: Contact, review: Review) async throws {
        let photo = photo(for: contact, review: review)
        do {
            var saved = try await account.saveContact(contact)
            if let photo, let version = await CardImageStore.shared.save(photo, for: saved.id, token: account.token) {
                saved.cardImageAt = version
            }
            // A matched lead is now this contact: clear it from the inbox.
            if !keptSeparate, case .lead(let lead)? = review.merge?.match, let token = account.token {
                try? await TapcardAPI.deleteLead(token: token, id: lead.id)
            }
            onSaved(saved)
        } catch APIError.sessionExpired {
            // The contact reopens after sign-in (RootView); keep its photo too.
            if let photo { await CardImageStore.shared.save(photo, for: CardImageStore.pendingID, token: nil) }
            throw APIError.sessionExpired
        }
    }
}
