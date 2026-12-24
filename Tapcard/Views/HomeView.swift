import SwiftUI
import AuthenticationServices

/// Landing screen. Two states, driven by whether the account has a card yet:
///
/// - **Card published** — your identity leads: photo, name, designation, job
///   title and contact rows, with the QR beneath it and Share / Edit in the
///   thumb zone. Scanning a paper card moves to a secondary toolbar action;
///   the big "scan a business card" pitch is gone once it's been answered.
/// - **No card yet** — the scan hero and its call to action, as before.
struct HomeView: View {
    @Environment(AccountStore.self) private var account
    /// The scan in progress — one cover for both, since SwiftUI presents
    /// only one of several covers on the same view.
    @State private var scanning: ScanKind?
    /// Someone else's details from a screenshot (an email signature).
    @State private var screenshotRequest: ScreenshotRequest?
    /// The camera button asks whose card it is: yours, or someone else's
    /// for Contacts.
    @State private var askWhoseCard = false
    @State private var savedContactName: String?
    @State private var editingCard: SavedCard?
    @State private var pendingDelete: SavedCard?
    @State private var deleteError: String?
    @State private var showShare = false
    /// Profile-photo button on the card: work in progress, and what to say.
    @State private var photoBusy = false
    @State private var photoMessage: PhotoMessage?
    @Environment(\.openURL) private var openURL
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    struct PhotoMessage: Identifiable {
        let id = UUID()
        let title: String
        let text: String
    }

    private var accent: Color { Color(hex: Constants.accentHex) }

    /// The card that represents the user on this screen.
    private var primaryCard: SavedCard? { account.cards.first }

    var body: some View {
        NavigationStack {
            Group {
                if let card = primaryCard {
                    cardPage(for: card)
                } else {
                    onboardingList
                }
            }
            .navigationDestination(item: $editingCard) { card in
                EditCardView(saved: card)
            }
            // No photo yet: the LinkedIn one by default (quietly, daily at most).
            .task(id: primaryCard?.id) {
                if let id = primaryCard?.id {
                    await account.fillWhatsAppIfMissing(cardID: id)
                    await account.importLinkedInPhotoIfMissing(cardID: id)
                }
            }
            .overlay {
                if photoBusy {
                    ProgressView().controlSize(.large)
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .alert(item: $photoMessage) { message in
                Alert(title: Text(message.title), message: Text(message.text),
                      dismissButton: .default(Text("OK")))
            }
            .confirmationDialog(
                "Delete this card?",
                isPresented: Binding(get: { pendingDelete != nil },
                                     set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete card", role: .destructive) {
                    guard let card = pendingDelete else { return }
                    pendingDelete = nil
                    Task { deleteError = await account.deleteCard(card) }
                }
            } message: {
                Text("The public link stops working immediately. This can't be undone.")
            }
            .alert("Couldn't delete card", isPresented: Binding(
                get: { deleteError != nil },
                set: { if !$0 { deleteError = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteError ?? "")
            }
            // No title: the card is the header. The toolbar buttons float
            // over its banner.
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                // With a card on file, scanning is a secondary tool — mostly
                // for other people's cards (to Contacts), or another of yours.
                if primaryCard != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            askWhoseCard = true
                        } label: {
                            Image(systemName: "camera.viewfinder")
                        }
                        .accessibilityLabel("Scan a business card")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .confirmationDialog("Whose business card is this?", isPresented: $askWhoseCard,
                                titleVisibility: .visible) {
                Button("Someone else's — save to Contacts") { scanning = .contact }
                Button("Someone else's — photo of an email signature") { screenshotRequest = .camera }
                Button("Someone else's — from a screenshot") { screenshotRequest = .best }
                Button("Mine — create a digital card") { scanning = .own }
                Button("Cancel", role: .cancel) {}
            }
            .screenshotContactCapture($screenshotRequest) { savedContactName = $0.displayName }
            .fullScreenCover(item: $scanning) { kind in
                switch kind {
                case .own: ScanFlowView()
                case .contact: ContactScanFlowView { savedContactName = $0.displayName }
                }
            }
            .alert("Saved to Contacts", isPresented: Binding(
                get: { savedContactName != nil }, set: { if !$0 { savedContactName = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("\(savedContactName ?? "") is in your Contacts tab, synced with the web.")
            }
            .sheet(isPresented: $showShare) {
                if let card = primaryCard {
                    ShareSheet(items: shareItems(for: card))
                }
            }
            .onAppear {
                if DemoSupport.startInReview || DemoSupport.startInDone { scanning = .own }
            }
        }
    }

    // ─── Signed-in identity ─────────────────────────────────────────────────

    /// The card fills the screen: edge to edge, its banner running up under
    /// the status and navigation bars, with the QR and actions below it.
    private func cardPage(for card: SavedCard) -> some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    identityHeader(for: card)
                        .fullBleed(top: proxy.safeAreaInsets.top)
                    Group {
                        MyQRPanel(card: card)
                        primaryActions(for: card)
                        if account.cards.count > 1 {
                            otherCards
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 24)
            }
            .ignoresSafeArea(.container, edges: .top)
            // Pulling down past the top reveals more banner, not a gap.
            .background(alignment: .top) {
                CardDesignBanner(theme: details(of: card).theme)
                    .frame(height: proxy.size.height / 2)
                    .ignoresSafeArea()
            }
            .background(Theme.background)
        }
    }

    /// Before the first card: the scan pitch and an empty state.
    private var onboardingList: some View {
        List {
            hero
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            emptyState
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
    }

    /// The user's own card, rendered exactly as visitors see it.
    private func identityHeader(for card: SavedCard) -> CardPreviewView {
        CardPreviewView(card: details(of: card), ctaTitle: "Share my card") {
            showShare = true
        }
        .photoActions(.init(
            save: { photo in Task { await savePhoto(photo, on: card) } },
            // Offered only when the server can read LinkedIn photos.
            importLinkedIn: account.preferences.linkedinPhoto
                ? { Task { await importLinkedInPhoto(for: card) } } : nil
        ))
    }

    private func savePhoto(_ photo: String, on card: SavedCard) async {
        let original = details(of: card)
        var updated = original
        updated.profilePhoto = photo
        photoBusy = true
        if let error = await account.saveCard(card.id, details: updated, editedFrom: original) {
            photoMessage = PhotoMessage(title: "Couldn't save the photo", text: error)
        }
        photoBusy = false
    }

    private func importLinkedInPhoto(for card: SavedCard) async {
        photoBusy = true
        let result = await account.importLinkedInPhoto(cardID: card.id)
        photoBusy = false
        switch result {
        case .imported:
            break
        case .needsConnect:
            await connectLinkedIn(for: card)
        case .failed(let error):
            photoMessage = PhotoMessage(title: "Couldn't get your LinkedIn photo", text: error)
        }
    }

    /// First time: sign in to LinkedIn right here, in the system sign-in
    /// sheet (one tap when Safari is already signed in to LinkedIn). The
    /// server sets the photo and hands back to tapcard://linkedin.
    private func connectLinkedIn(for card: SavedCard) async {
        guard let token = account.token else { return }
        let url: URL
        do {
            url = try await TapcardAPI.linkedInConnectURL(token: token, cardID: card.id)
        } catch APIError.server(let message) where message.localizedCaseInsensitiveContains("switched on") {
            photoMessage = PhotoMessage(
                title: "LinkedIn photos aren't available yet",
                text: "LahLah Card can't read LinkedIn photos yet. Choose a photo or create one with Apple Intelligence for now.")
            return
        } catch {
            photoMessage = PhotoMessage(title: "Couldn't reach LinkedIn", text: error.localizedDescription)
            return
        }
        let callback: URL
        do {
            callback = try await webAuthenticationSession.authenticate(
                using: url, callbackURLScheme: "tapcard", preferredBrowserSession: .shared)
        } catch {
            return   // Closed the sheet.
        }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        switch items.first(where: { $0.name == "status" })?.value {
        case "ok":
            photoBusy = true
            await account.refreshServerCards()
            photoBusy = false
        case "cancelled":
            break
        default:
            photoMessage = PhotoMessage(
                title: "Couldn't get your LinkedIn photo",
                text: items.first(where: { $0.name == "message" })?.value ?? "LinkedIn sign-in failed. Please try again.")
        }
    }

    /// Share / Edit, side by side in the thumb zone.
    private func primaryActions(for card: SavedCard) -> some View {
        HStack(spacing: 12) {
            Button {
                editingCard = card
            } label: {
                actionLabel("Edit", icon: "pencil")
            }
            .buttonStyle(OutlineButtonStyle())

            Button {
                showShare = true
            } label: {
                actionLabel("Share", icon: "square.and.arrow.up")
            }
            .buttonStyle(GradientButtonStyle())
        }
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.subheadline.weight(.semibold))
    }

    /// The full field set for a saved card, with a minimal fallback for cards
    /// persisted before `details` existed.
    private func details(of card: SavedCard) -> BusinessCard {
        card.details ?? {
            var c = BusinessCard()
            c.fullName = card.fullName
            c.company = card.company
            return c
        }()
    }

    private func shareItems(for card: SavedCard) -> [Any] {
        var items: [Any] = [URL(string: card.url) ?? card.url as Any]
        let prefs = account.preferences
        if let vcf = VCard.file(for: details(of: card), publicURL: card.url,
                                countryCode: prefs.countryCode) { items.append(vcf) }
        let preferred = CardQRTarget(card: card, mode: prefs.qrMode, preferences: prefs)
        let target = preferred.url != nil ? preferred : CardQRTarget(card: card, mode: .card, preferences: prefs)
        if let link = target.url,
           let qr = QRCodeImage.shareImage(payload: link, mode: target.mode) { items.append(qr) }
        return items
    }

    // ─── No card yet ────────────────────────────────────────────────────────

    private var hero: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accent, Color(hex: Constants.coralHex)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                VStack(spacing: 12) {
                    Image(systemName: "person.crop.rectangle.badge.plus")
                        .font(.system(size: 46, weight: .semibold))
                    Text("Scan a paper business card")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("We'll read it, set up your account, and publish a shareable digital card in seconds.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .opacity(0.92)
                }
                .foregroundStyle(.white)
                .padding(28)
            }
            .frame(minHeight: 240)

            Button {
                scanning = .own
            } label: {
                Label("Scan business card", systemImage: "camera.viewfinder")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
        }
    }

    /// Additional cards beyond the one on show — the primary card already
    /// leads the screen, so it isn't repeated here.
    private var otherCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("My other cards")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 4)
                .padding(.top, 8)
            ForEach(account.cards.dropFirst()) { card in
                NavigationLink {
                    SavedCardDetailView(card: card)
                } label: {
                    SavedCardRow(card: card, accent: accent)
                }
                .buttonStyle(.plain)
                // Long-press: Edit, or Delete (with confirmation).
                .contextMenu {
                    Button {
                        editingCard = card
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        pendingDelete = card
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "rectangle.stack.badge.person.crop")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("No cards yet")
                .font(.headline)
            Text("Scan your first business card to get started.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }
}

struct SavedCardRow: View {
    let card: SavedCard
    let accent: Color

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(accent.opacity(0.15))
                Text(initials)
                    .font(.headline)
                    .foregroundStyle(accent)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 2) {
                Text(card.fullName).font(.headline)
                if !card.company.isEmpty {
                    Text(card.company).font(.subheadline).foregroundStyle(.secondary)
                }
                Text("/c/\(card.slug)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var initials: String {
        card.fullName.split(separator: " ").prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased()
    }
}

/// What a paper card is scanned for.
enum ScanKind: String, Identifiable {
    /// Your own card — published as your digital card.
    case own
    /// Someone else's — saved to Contacts.
    case contact
    var id: String { rawValue }
}
