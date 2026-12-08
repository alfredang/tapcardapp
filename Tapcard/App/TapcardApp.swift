import SwiftUI
import GoogleSignIn

@main
struct TapcardApp: App {
    @State private var account = AccountStore()
    @State private var planner = PlannerStore()
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(account)
                .environment(planner)
                .environment(VoiceLaunch.shared)
                .tint(Theme.primary)
                .onOpenURL { url in GIDSignIn.sharedInstance.handle(url) }
                // Settings → Appearance: System (the default), Light or Dark.
                .preferredColorScheme(appearance.colorScheme)
                .onAppear { appearance.applyToWindows() }
                .onChange(of: appearance) { _, new in new.applyToWindows() }
        }
    }
}
