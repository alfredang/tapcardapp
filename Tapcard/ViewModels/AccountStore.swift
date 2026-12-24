import SwiftUI
import Observation

/// A digital card the user has created on this device, persisted locally so the
/// Home screen can list previously published cards and re-open their links/QR.
struct SavedCard: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var fullName: String
    var company: String
    var slug: String
    var url: String
    var createdAt: Date
    /// Full field set + theme, for the native preview and in-app editor.
    /// Optional so cards persisted by older builds keep decoding.
    var details: BusinessCard?
}

/// App-level state: the signed-in account email and the cards created on this
/// device. Cards persist in UserDefaults; credentials live in the Keychain.
@MainActor
@Observable
final class AccountStore {
    private(set) var email: String?
    private(set) var cards: [SavedCard] = []

    /// Bearer token for the signed-in session (nil = signed out). Mirrors the
    /// Android app: the welcome/auth flow gates the app until a token exists.
    private(set) var token: String?
    private(set) var userName: String?

    var isSignedIn: Bool { token != nil }

    /// Why the app is back on the sign-in screen (an expired session), shown
    /// there until the next sign-in.
    private(set) var sessionNotice: String?

    /// A contact whose save was cut short by an expired session. Its form
    /// reopens after sign-in, so a scanned card is never lost.
    var pendingContact: Contact?

    /// Categories to file contacts under (see ContactTags).
    private(set) var contactTags: [String] = ContactTags.defaults
    /// The account's list has been read this session. Until then, tags
    /// learned from contacts stay local, so a new phone can't overwrite the
    /// account's list with the defaults.
    var contactTagsLoaded = false
    @ObservationIgnored private var lastAccountRefresh = Date.distantPast
    fileprivate let contactTagsKey = "tapcard.contactTags"

    private let tokenRefreshedKey = "tapcard.tokenRefreshedAt"

    /// The server rejected the token: back to sign-in, keeping the cards and
    /// settings cached on this device. Ignored for a token that is no longer
    /// the session's (a late reply to a previous sign-in).
    func expireSession(rejected: String? = nil) {
        guard !DemoSupport.seedCards, let token else { return }
        if let rejected, rejected != token { return }
        cardsGeneration += 1
        self.token = nil
        biometricEnabled = false
        KeychainStore.delete("biometricToken")
        KeychainStore.delete("token")
        UserDefaults.standard.removeObject(forKey: tokenRefreshedKey)
        sessionNotice = APIError.sessionExpiredMessage
    }

    /// Renew the session's token, at most once a day. A failure other than a
    /// rejected token (offline, server down) keeps the current one.
    func refreshSession() async {
        guard let token, !DemoSupport.seedCards else { return }
        let last = UserDefaults.standard.double(forKey: tokenRefreshedKey)
        guard Date().timeIntervalSince1970 - last > 86_400 else { return }
        guard let result = try? await TapcardAPI.refreshToken(token: token),
              self.token == token else { return }
        self.token = result.token
        KeychainStore.set(result.token, for: "token")
        if biometricEnabled { try? KeychainStore.setBiometricToken(result.token) }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: tokenRefreshedKey)
    }

    /// Create or update a contact. A session that expires mid-save keeps the
    /// contact as `pendingContact` before the error reaches the form.
    func saveContact(_ contact: Contact) async throws -> Contact {
        var contact = contact
        // WhatsApp defaults to the mobile (no way to look a number up on WhatsApp),
        // never a landline.
        if contact.whatsapp.trimmed.isEmpty, contact.phone.filter(\.isNumber).count >= 6,
           !PhoneNumber.isLikelyLandline(contact.phone, countryCode: preferences.countryCode) {
            contact.whatsapp = contact.phone.trimmed
        }
        guard let token else {
            pendingContact = contact
            throw APIError.sessionExpired
        }
        do {
            let saved = contact.id.isEmpty
                ? try await TapcardAPI.createContact(token: token, contact)
                : try await TapcardAPI.updateContact(token: token, contact)
            // Into the iPhone's Contacts too (Settings → Save to iPhone Contacts).
            let countryCode = preferences.countryCode
            Task { await PhoneContacts.save(saved, countryCode: countryCode) }
            return saved
        } catch APIError.sessionExpired {
            pendingContact = contact
            throw APIError.sessionExpired
        }
    }

    /// Synced account preferences (Settings → Sharing). Cached so the QR and
    /// phone links are right offline; refreshed from the server on launch.
    private(set) var preferences = UserPreferences()
    private let preferencesKey = "tapcard.preferences"
    private let preferencesDirtyKey = "tapcard.preferencesDirty"
    private(set) var biometricEnabled = false
    private(set) var isUnlocking = false
    var needsBiometricUnlock: Bool { biometricEnabled && token == nil }

    /// Settings → Security → Stay signed in.
    private(set) var sessionDuration: SessionDuration = .default
    /// When the user last signed in or unlocked with Face ID.
    private let lastAuthKey = "tapcard.lastAuthAt"
    private var backgroundedAt: Date?

    func setBiometricEnabled(_ enabled: Bool) async throws {
        let context = try await BiometricAuthService.authenticate()
        // The Face ID copy of the token is what unlocks the app once the
        // "Stay signed in" time runs out; until then the session's own copy
        // keeps the app open without asking.
        if enabled {
            guard let token else { return }
            try KeychainStore.setBiometricToken(token)
            biometricEnabled = true
        } else {
            let restored = try token ?? KeychainStore.biometricToken(context: context)
            KeychainStore.set(restored, for: "token")
            KeychainStore.delete("biometricToken")
            biometricEnabled = false
        }
    }

    func setSessionDuration(_ duration: SessionDuration) {
        sessionDuration = duration
        duration.save()
    }

    /// The app went to the background.
    func didEnterBackground() {
        backgroundedAt = Date()
    }

    /// The app is in front again: ask to sign in again when the "Stay signed
    /// in" time has run out (or, for "every time", after a minute away).
    func checkSessionLifetime() {
        let away = backgroundedAt.map { Date().timeIntervalSince($0) } ?? 0
        backgroundedAt = nil
        guard token != nil, !DemoSupport.seedCards, DemoSupport.testToken == nil, !isUnlocking else { return }
        if sessionLapsed(awayFor: away, coldLaunch: false) { requireSignInAgain() }
    }

    private func sessionLapsed(awayFor away: TimeInterval, coldLaunch: Bool) -> Bool {
        guard let lifetime = sessionDuration.lifetime else {
            return coldLaunch || away >= SessionDuration.alwaysGrace
        }
        let last = UserDefaults.standard.double(forKey: lastAuthKey)
        return last > 0 && Date().timeIntervalSince1970 - last > lifetime
    }

    /// Back to Face ID unlock, or to the sign-in screen (cards and settings
    /// stay cached on this device).
    private func requireSignInAgain() {
        cardsGeneration += 1
        token = nil
        KeychainStore.delete("token")
        if !biometricEnabled {
            sessionNotice = sessionDuration == .always
                ? "Please sign in again."
                : "Please sign in again. LahLah Card keeps you signed in for \(sessionDuration.label); you can change this in Settings."
        }
    }

    private func markAuthenticated() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastAuthKey)
    }

    func unlockSession() async throws {
        guard !isUnlocking else { return }
        isUnlocking = true
        defer { isUnlocking = false }
        let context = try await BiometricAuthService.authenticate()
        let unlocked = try KeychainStore.biometricToken(context: context)
        KeychainStore.set(unlocked, for: "token")
        markAuthenticated()
        token = unlocked
        await refreshSession()
        await refreshServerCards()
        await refreshPreferences()
    }

    private let cardsKey = "tapcard.savedCards"
    private let emailKey = "tapcard.email"

    init() {
        // The store lives as long as the app, so the observer is never removed.
        _ = NotificationCenter.default.addObserver(
            forName: .tapcardSessionExpired, object: nil, queue: .main
        ) { [weak self] note in
            let rejected = note.object as? String
            MainActor.assumeIsolated { self?.expireSession(rejected: rejected) }
        }
        if DemoSupport.seedCards {
            email = "jordan@lumen.studio"
            token = "demo-token"
            userName = "Jordan Avery"
            cards = DemoSupport.demoSavedCards
            if let link = DemoSupport.whatsappQr { preferences.whatsappQr = link }
            return
        }
        email = UserDefaults.standard.string(forKey: emailKey)
        biometricEnabled = KeychainStore.hasBiometricToken
        sessionDuration = SessionDuration.load(biometricEnabled: biometricEnabled)
        if let testToken = DemoSupport.testToken {
            token = testToken
        } else if let stored = KeychainStore.get("token") {
            // Signed in before "Stay signed in" existed: the clock starts now.
            if UserDefaults.standard.double(forKey: lastAuthKey) == 0 { markAuthenticated() }
            token = stored
            if sessionLapsed(awayFor: 0, coldLaunch: true) { requireSignInAgain() }
        }
        userName = UserDefaults.standard.string(forKey: "tapcard.userName")
        if let saved = UserDefaults.standard.stringArray(forKey: contactTagsKey) {
            contactTags = saved
        }
        if let data = UserDefaults.standard.data(forKey: preferencesKey),
           let saved = try? JSONDecoder().decode(UserPreferences.self, from: data) {
            preferences = saved
        }
        if let data = UserDefaults.standard.data(forKey: cardsKey),
           let decoded = try? JSONDecoder().decode([SavedCard].self, from: data) {
            cards = decoded.sorted { $0.createdAt > $1.createdAt }
        }
    }

    /// Store a successful login / register / OTP-verify session.
    func startSession(_ result: AuthResult) {
        cardsGeneration += 1
        KeychainStore.delete("biometricToken")
        biometricEnabled = false
        sessionNotice = nil
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: tokenRefreshedKey)
        markAuthenticated()
        token = result.token
        userName = result.name
        email = result.email ?? email
        KeychainStore.set(result.token, for: "token")
        if let email { UserDefaults.standard.set(email, forKey: emailKey) }
        if let name = result.name { UserDefaults.standard.set(name, forKey: "tapcard.userName") }
        Task {
            await refreshServerCards()
            await refreshPreferences()
        }
    }

    // ─── Preferences (synced with the web's /settings) ──────────────────────

    /// Pull the account's preferences. A change made offline is pushed first,
    /// so it isn't overwritten by the server's older copy.
    func refreshPreferences() async {
        guard let token, !DemoSupport.seedCards else { return }
        if UserDefaults.standard.bool(forKey: preferencesDirtyKey) {
            let local: [String: Any] = ["countryCode": preferences.countryCode,
                                        "qrMode": preferences.qrMode.rawValue,
                                        "whatsappQr": preferences.whatsappQr]
            guard (try? await TapcardAPI.updateSettings(token: token, local)) != nil else { return }
            UserDefaults.standard.set(false, forKey: preferencesDirtyKey)
        }
        guard let server = try? await TapcardAPI.fetchSettings(token: token), self.token == token else { return }
        preferences = server
        persistPreferences()
        await syncContactTags(server: server.contactTags)
    }

    /// Apply a preference change immediately (it works offline — the QR
    /// switch at an event can't wait on signal), then sync it to the account.
    /// Returns an error message when the sync failed; it's retried on the
    /// next refresh.
    func updatePreferences(countryCode: String? = nil, qrMode: QRMode? = nil,
                           whatsappQr: String? = nil) async -> String? {
        var changes: [String: Any] = [:]
        if let countryCode { preferences.countryCode = countryCode; changes["countryCode"] = countryCode }
        if let qrMode { preferences.qrMode = qrMode; changes["qrMode"] = qrMode.rawValue }
        if let whatsappQr { preferences.whatsappQr = whatsappQr; changes["whatsappQr"] = whatsappQr }
        persistPreferences()
        guard let token, !changes.isEmpty, !DemoSupport.seedCards else { return nil }
        do {
            let saved = try await TapcardAPI.updateSettings(token: token, changes)
            UserDefaults.standard.set(false, forKey: preferencesDirtyKey)
            preferences = saved
            persistPreferences()
            return nil
        } catch {
            UserDefaults.standard.set(true, forKey: preferencesDirtyKey)
            return "Saved on this device; it will sync to your account when you're back online. (\(error.localizedDescription))"
        }
    }

    private func persistPreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: preferencesKey)
        }
    }

    // ─── Card edits from outside the editor ────────────────────────────────

    /// Cards re-published to this account get a new server id; views opened
    /// with the old id follow it through here.
    private var movedCardIDs: [String: String] = [:]

    func card(withID id: String) -> SavedCard? {
        let id = movedCardIDs[id] ?? id
        return cards.first { $0.id == id }
    }

    /// Change a card's design and accent — live in the app at once, then
    /// saved to the server so the web card matches. Returns an error message
    /// (and reverts) on failure.
    func updateDesign(of cardID: String, theme: CardTheme, accentColor: String) async -> String? {
        let cardID = movedCardIDs[cardID] ?? cardID
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return nil }
        let previous = cards[index].details
        var details = previous ?? BusinessCard()
        details.theme = theme
        details.accentColor = accentColor
        cardsGeneration += 1
        cards[index].details = details
        persist()
        guard let token, !DemoSupport.seedCards else { return nil }
        do {
            try await TapcardAPI.updateCardDesign(token: token, id: cardID, theme: theme, accentColor: accentColor)
            return nil
        } catch APIError.server(let message) where message.localizedCaseInsensitiveContains("not found") {
            do {
                try await adopt(cardID, details: details, token: token)
                return nil
            } catch {
                if let i = cards.firstIndex(where: { $0.id == cardID }) { cards[i].details = previous }
                persist()
                return error.localizedDescription
            }
        } catch {
            if let i = cards.firstIndex(where: { $0.id == cardID }) { cards[i].details = previous }
            persist()
            return error.localizedDescription
        }
    }

    /// Save an edit to a card (the editor, a new banner or photo, a LinkedIn
    /// profile added from the QR panel). `original` is the card as the edit
    /// began: only the fields that differ from it are sent and applied, so
    /// the rest of the card keeps what the server and this device hold now.
    func saveCard(_ cardID: String, details: BusinessCard, editedFrom original: BusinessCard) async -> String? {
        guard let token else { return "You're signed out. Sign in again to edit." }
        let cardID = movedCardIDs[cardID] ?? cardID
        let changes = TapcardAPI.cardChanges(from: original, to: details)
        guard !changes.isEmpty else { return nil }
        // Another save may have landed since the edit began: keep its fields.
        let merged = (card(withID: cardID)?.details).map { $0.applying(details, editedFrom: original) } ?? details
        do {
            do {
                try await TapcardAPI.updateCard(token: token, id: cardID, changes: changes)
                if let i = cards.firstIndex(where: { $0.id == cardID }) {
                    cardsGeneration += 1
                    cards[i].details = (cards[i].details ?? details).applying(details, editedFrom: original)
                    persist()
                }
            } catch APIError.server(let message) where message.localizedCaseInsensitiveContains("not found") {
                try await adopt(cardID, details: merged, token: token)
            }
            await refreshServerCards()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    enum LinkedInPhotoResult: Equatable {
        case imported
        /// LinkedIn isn't connected yet (or the connection expired): the app
        /// signs in to LinkedIn itself (`linkedInConnectURL`).
        case needsConnect(String)
        case failed(String)
    }

    /// Put the owner's LinkedIn profile photo on a card, through the server.
    func importLinkedInPhoto(cardID: String) async -> LinkedInPhotoResult {
        guard let token else { return .failed("You're signed out. Sign in again.") }
        let cardID = movedCardIDs[cardID] ?? cardID
        do {
            try await TapcardAPI.importLinkedInPhoto(token: token, cardID: cardID)
            await refreshServerCards()
            return .imported
        } catch APIError.server(let message) where message.localizedCaseInsensitiveContains("connect") {
            return .needsConnect(message)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// Your card's WhatsApp defaults to its mobile, the number the WhatsApp
    /// QR already chats with, so the card and the QR agree. Done once per
    /// card: clearing WhatsApp afterwards is respected.
    func fillWhatsAppIfMissing(cardID: String) async {
        let key = "tapcard.whatsappFilled.\(cardID)"
        guard !UserDefaults.standard.bool(forKey: key),
              let original = card(withID: cardID)?.details else { return }
        var updated = original
        guard updated.fillWhatsAppFromMobile() else { return }
        if await saveCard(cardID, details: updated, editedFrom: original) == nil {
            UserDefaults.standard.set(true, forKey: key)
        }
    }

    /// A card with no photo gets the LinkedIn one by default: tried quietly,
    /// at most once a day per card, until it works or a photo is set.
    func importLinkedInPhotoIfMissing(cardID: String) async {
        guard !DemoSupport.seedCards,
              let details = card(withID: cardID)?.details,
              details.profilePhoto.trimmed.isEmpty else { return }
        let key = "tapcard.linkedinPhotoTried.\(cardID)"
        let last = UserDefaults.standard.double(forKey: key)
        guard Date().timeIntervalSince1970 - last > 86_400 else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: key)
        _ = await importLinkedInPhoto(cardID: cardID)
    }

    /// A card published under a different account — e.g. scanned with a
    /// work email before signing in with Apple — can't be edited by this
    /// session (the server answers "Not found"), which made every design
    /// tap snap back. Publish it to the signed-in account and swap the local
    /// copy for that one, keeping its place in the list.
    private func adopt(_ cardID: String, details: BusinessCard, token: String) async throws {
        let response = try await TapcardAPI.onboard(details, token: token)
        movedCardIDs[cardID] = response.card.id
        guard let i = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cardsGeneration += 1
        cards[i].id = response.card.id
        cards[i].slug = response.card.slug
        cards[i].url = response.card.url
        cards[i].details = details
        persist()
    }

    /// Bumped by every local mutation (delete/publish); a refresh whose fetch
    /// started before the mutation is stale and must not overwrite the list —
    /// otherwise a deleted card "comes back" when the old response lands.
    private var cardsGeneration = 0

    /// Pull the account's published cards from the backend so Home lists them
    /// on any device, not just the one that created them.
    /// Back in the app: reload cards and settings so edits made on the web
    /// or another phone show. At most once every 30 seconds.
    func refreshFromAccount() async {
        guard token != nil, Date().timeIntervalSince(lastAccountRefresh) > 30 else { return }
        lastAccountRefresh = Date()
        await refreshServerCards()
        await refreshPreferences()
    }

    /// Every account contact into the iPhone's Contacts (those not copied
    /// before), at launch, so it happens without opening the Contacts tab.
    /// `everyone` re-checks people copied before (Settings → Add all now).
    @discardableResult
    func syncPhoneContacts(everyone: Bool = false) async -> PhoneContacts.Summary? {
        guard let token, !DemoSupport.seedCards, PhoneContacts.isEnabled || everyone,
              let contacts = try? await TapcardAPI.fetchContacts(token: token) else { return nil }
        return await PhoneContacts.saveAll(contacts, countryCode: preferences.countryCode, everyone: everyone)
    }

    func refreshServerCards() async {
        guard let token else { return }
        cardsGeneration += 1
        let generation = cardsGeneration
        guard let server = try? await TapcardAPI.fetchCards(token: token) else { return }
        guard generation == cardsGeneration, self.token == token else { return } // superseded mid-flight
        let mapped = server.map { c in
            SavedCard(id: c.id, fullName: c.fullName, company: c.company ?? "",
                      slug: c.slug ?? "", url: c.publicURL, createdAt: Date(),
                      details: c.asBusinessCard)
        }
        // Server is the source of truth when signed in. Keep only cards that were
        // never published (no slug). A published card the account doesn't list was
        // deleted, or belongs to another account used on this phone earlier.
        let serverIds = Set(mapped.map(\.id))
        cards = mapped + cards.filter { !serverIds.contains($0.id) && $0.slug.isEmpty }
        persist()
    }

    /// Delete a card on the server, then locally. Returns an error message to
    /// surface, or nil on success. A server "Not found" (a local-only card)
    /// still removes the local copy.
    func deleteCard(_ card: SavedCard) async -> String? {
        if let token {
            do {
                try await TapcardAPI.deleteCard(token: token, id: card.id)
            } catch APIError.server(let message)
                        where message.localizedCaseInsensitiveContains("not found") {
                // Never synced — nothing to delete remotely.
            } catch {
                return error.localizedDescription
            }
        }
        cardsGeneration += 1   // invalidate any in-flight refresh
        cards.removeAll { $0.id == card.id }
        persist()
        // Converge with the server's post-delete state.
        Task { await refreshServerCards() }
        return nil
    }

    func record(_ response: OnboardResponse, card: BusinessCard) {
        cardsGeneration += 1   // invalidate any in-flight refresh
        // Signed in, the card joined this account — the email on the card
        // isn't the account's, so keep the session's identity.
        if token == nil {
            email = response.email
            UserDefaults.standard.set(response.email, forKey: emailKey)
            KeychainStore.set(response.email, for: "email")
            if let pw = response.password {
                KeychainStore.set(pw, for: "password")
            }
        }

        let saved = SavedCard(
            id: response.card.id,
            fullName: card.fullName.trimmingCharacters(in: .whitespacesAndNewlines),
            company: card.company.trimmingCharacters(in: .whitespacesAndNewlines),
            slug: response.card.slug,
            url: response.card.url,
            createdAt: Date(),
            details: card
        )
        cards.insert(saved, at: 0)
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(cards) {
            UserDefaults.standard.set(data, forKey: cardsKey)
        }
    }

    /// Permanently delete the account on the backend, then sign out locally.
    /// Required by App Store Guideline 5.1.1(v): the backend deactivates +
    /// anonymizes the account so the user can no longer sign in.
    func deleteAccount() async throws {
        guard let email else { return }
        if let token {
            try await TapcardAPI.deleteAccount(token: token, email: email)
        } else {
            let password = KeychainStore.get("password")
            try await TapcardAPI.deleteAccount(email: email, password: password)
        }
        signOut()
    }

    /// Clear all locally-held account state: the email, the saved cards, and the
    /// Keychain credentials. Returns the app to its "no account yet" state.
    func signOut() {
        cardsGeneration += 1
        biometricEnabled = false
        KeychainStore.delete("biometricToken")
        sessionNotice = nil
        pendingContact = nil
        Task { await CardImageStore.shared.clearLocalCache() }
        UserDefaults.standard.removeObject(forKey: tokenRefreshedKey)
        UserDefaults.standard.removeObject(forKey: lastAuthKey)
        UserDefaults.standard.removeObject(forKey: contactTagsKey)
        UserDefaults.standard.removeObject(forKey: "tapcard.contactTagsDirty")
        contactTagsLoaded = false
        contactTags = ContactTags.defaults
        email = nil
        token = nil
        userName = nil
        cards = []
        preferences = UserPreferences()
        UserDefaults.standard.removeObject(forKey: preferencesKey)
        UserDefaults.standard.removeObject(forKey: preferencesDirtyKey)
        UserDefaults.standard.removeObject(forKey: emailKey)
        UserDefaults.standard.removeObject(forKey: cardsKey)
        UserDefaults.standard.removeObject(forKey: "tapcard.userName")
        KeychainStore.delete("email")
        KeychainStore.delete("password")
        KeychainStore.delete("token")
    }
}

// ─── Contact categories ─────────────────────────────────────────────────────

extension AccountStore {

    private var contactTagsDirtyKey: String { "tapcard.contactTagsDirty" }

    /// Keep the list on this device and in the account (so it is the same
    /// on every phone and on the web). A failed push is retried on the next
    /// preferences refresh.
    private func storeContactTags(_ tags: [String], push: Bool = true) {
        contactTags = tags
        UserDefaults.standard.set(tags, forKey: contactTagsKey)
        guard push else { return }
        UserDefaults.standard.set(true, forKey: contactTagsDirtyKey)
        Task { await pushContactTags() }
    }

    private func pushContactTags() async {
        guard let token, !DemoSupport.seedCards else { return }
        if let saved = try? await TapcardAPI.updateSettings(token: token, ["contactTags": contactTags]) {
            UserDefaults.standard.set(false, forKey: contactTagsDirtyKey)
            preferences.contactTags = saved.contactTags
        }
    }

    /// After loading the account's preferences: a change made on this phone
    /// and not yet sent goes up; otherwise the account's list wins. An
    /// account that never had one gets this phone's list (pre-1.7.0 phones
    /// kept it locally) when it differs from the defaults.
    func syncContactTags(server: [String]) async {
        defer { contactTagsLoaded = true }
        if UserDefaults.standard.bool(forKey: contactTagsDirtyKey) {
            await pushContactTags()
        } else if !server.isEmpty {
            if server != contactTags { storeContactTags(server, push: false) }
        } else if contactTags != ContactTags.defaults {
            UserDefaults.standard.set(true, forKey: contactTagsDirtyKey)
            await pushContactTags()
        }
    }

    /// Add any category these contacts carry that isn't in the list yet
    /// (one typed on the web, say).
    func learnTags(from contacts: [Contact]) {
        var tags = contactTags
        for tag in contacts.flatMap(\.tagList) where !tags.contains(where: { ContactTags.same($0, tag) }) {
            tags.append(tag)
        }
        if tags != contactTags { storeContactTags(tags, push: contactTagsLoaded) }
    }

    /// The category as stored: an existing one with that name (any case), or
    /// the new one added. nil when the name is empty.
    @discardableResult
    func addTag(_ name: String) -> String? {
        let clean = ContactTags.clean(name)
        guard !clean.isEmpty else { return nil }
        if let existing = contactTags.first(where: { ContactTags.same($0, clean) }) { return existing }
        storeContactTags(contactTags + [clean])
        return clean
    }

    func moveTags(fromOffsets source: IndexSet, toOffset destination: Int) {
        var tags = contactTags
        tags.move(fromOffsets: source, toOffset: destination)
        storeContactTags(tags)
    }

    /// Rename a category on every contact that has it. Renaming onto another
    /// category's name merges the two. Returns the contacts as saved.
    func renameTag(_ old: String, to newName: String, in contacts: [Contact]) async throws -> [Contact] {
        let new = ContactTags.clean(newName)
        guard !new.isEmpty, new != old else { return contacts }
        let updated = try await retag(contacts) { tags in
            guard tags.contains(where: { ContactTags.same($0, old) }) else { return nil }
            var result: [String] = []
            for tag in tags {
                let renamed = ContactTags.same(tag, old) ? new : tag
                if !result.contains(where: { ContactTags.same($0, renamed) }) { result.append(renamed) }
            }
            return result
        }
        var tags = contactTags
        let merging = tags.contains { ContactTags.same($0, new) && !ContactTags.same($0, old) }
        if merging {
            tags.removeAll { ContactTags.same($0, old) }
        } else if let i = tags.firstIndex(where: { ContactTags.same($0, old) }) {
            tags[i] = new
        }
        storeContactTags(tags)
        return updated
    }

    /// Remove a category from the list and from every contact that has it.
    func deleteTag(_ tag: String, in contacts: [Contact]) async throws -> [Contact] {
        let updated = try await retag(contacts) { tags in
            tags.contains(where: { ContactTags.same($0, tag) })
                ? tags.filter { !ContactTags.same($0, tag) } : nil
        }
        storeContactTags(contactTags.filter { !ContactTags.same($0, tag) })
        return updated
    }

    /// Apply `change` (nil = leave alone) to each contact's categories and
    /// save the ones that changed.
    private func retag(_ contacts: [Contact],
                       _ change: ([String]) -> [String]?) async throws -> [Contact] {
        var result = contacts
        for (i, contact) in contacts.enumerated() {
            guard let tags = change(contact.tagList) else { continue }
            var edited = contact
            edited.tagList = tags
            guard let token else { throw APIError.sessionExpired }
            result[i] = try await TapcardAPI.updateContact(token: token, edited)
        }
        return result
    }
}

extension AccountStore {
    /// Your addresses (account and cards): in an email header they're the To/Cc,
    /// never the contact's.
    var ownEmails: Set<String> {
        Set(([email ?? ""] + cards.compactMap { $0.details?.email })
            .map { $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }
}
