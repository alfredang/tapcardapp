import SwiftUI
import GoogleSignIn

@main
struct TapcardApp: App {
    @State private var account = AccountStore()
    @State private var planner = PlannerStore()
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    /// Matches RootView's routing: the welcome screen shows when neither holds.
    private var shownAppearance: AppAppearance {
        appearance.shown(signedOut: !account.isSignedIn && !account.needsBiometricUnlock)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(account)
                .environment(planner)
                .environment(VoiceLaunch.shared)
                .tint(Theme.primary)
                .onOpenURL { url in GIDSignIn.sharedInstance.handle(url) }
                // Settings → Appearance: System (the default), Light or Dark.
                .preferredColorScheme(shownAppearance.colorScheme)
                .onAppear { shownAppearance.applyToWindows() }
                .onChange(of: shownAppearance) { _, new in new.applyToWindows() }
        }
    }
}
