import SwiftUI

/// Top-level router — welcome/auth until signed in, then the five-tab app
/// (mirrors the Android navigation: Cards, Contacts, Planner, Analytics, Settings).
struct RootView: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.scenePhase) private var scenePhase
    @State private var unlockError: String?
    @State private var tab = 0
    @Environment(VoiceLaunch.self) private var voiceLaunch

    var body: some View {
        Group {
        if account.needsBiometricUnlock {
            VStack(spacing: 24) {
                Image(systemName: BiometricAuthService.label == "Touch ID" ? "touchid" : "faceid")
                    .font(.system(size: 64)).foregroundStyle(Theme.primary)
                Text("Welcome back").font(.largeTitle.bold())
                Text("Unlock your LahLah Card account with \(BiometricAuthService.label).")
                    .foregroundStyle(Theme.mutedForeground).multilineTextAlignment(.center)
                if let unlockError { Text(unlockError).font(.footnote).foregroundStyle(.red) }
                Button {
                    Task {
                        unlockError = nil
                        do { try await account.unlockSession() }
                        catch { unlockError = error.localizedDescription }
                    }
                } label: {
                    if account.isUnlocking { ProgressView() }
                    else { Text("Log in with \(BiometricAuthService.label)") }
                }.buttonStyle(GradientButtonStyle()).disabled(account.isUnlocking)
                Button("Use another login") { account.signOut() }
                    .buttonStyle(OutlineButtonStyle())
            }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).tapcardBackground()
        } else if account.isSignedIn {
            TabView(selection: $tab) {
                HomeView()
                    .tabItem { Label("Cards", systemImage: "person.crop.rectangle.stack") }.tag(0)
                ContactsView()
                    .tabItem { Label("Contacts", systemImage: "person.2") }.tag(1)
                PlannerView()
                    .tabItem { Label("Planner", systemImage: "checklist") }.tag(2)
                AnalyticsView()
                    .tabItem { Label("Analytics", systemImage: "chart.bar.xaxis") }.tag(3)
                // Settings opens from the gear on the Cards tab.
                AboutView()
                    .tabItem { Label("About", systemImage: "info.circle") }.tag(4)
            }
            // Siri / Shortcuts: "Add an opportunity in LahLah Card" opens Planner listening.
            .onChange(of: voiceLaunch.request) { _, request in if request != nil { tab = 2 } }
            .onAppear { if voiceLaunch.request != nil { tab = 2 } }
            .task {
                await account.refreshSession()
                await account.refreshServerCards()
                await account.refreshPreferences()
                await account.syncPhoneContacts()
            }
            // A contact whose save hit an expired session, back after sign-in.
            // Its card photo, if it was scanned, goes with it.
            .sheet(item: Binding(
                get: { account.pendingContact },
                set: { account.pendingContact = $0 }),
                onDismiss: { Task { await CardImageStore.shared.delete(CardImageStore.pendingID) } }
            ) { draft in
                ContactEditSheet(contact: draft) {
                    let saved = try await account.saveContact($0)
                    await CardImageStore.shared.adoptPending(as: saved.id, token: account.token)
                }
            }
        } else {
            WelcomeView()
        }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: account.didEnterBackground()
            case .active:
                account.checkSessionLifetime()
                // Pick up changes made on the website or another phone.
                Task { await account.refreshFromAccount() }
            default: break
            }
        }
        // Every card view builds WhatsApp / tel: links with the account's
        // default country code (Settings → Sharing).
        .environment(\.dialCountryCode, account.preferences.countryCode)
    }
}
