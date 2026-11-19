import SwiftUI
import GoogleSignIn

@main
struct TapcardApp: App {
    @State private var account = AccountStore()
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(account)
                .tint(Theme.primary)
                .onOpenURL { url in GIDSignIn.sharedInstance.handle(url) }
                // Settings → Appearance: System (the default), Light or Dark.
                .preferredColorScheme(appearance.colorScheme)
                .onAppear { appearance.applyToWindows() }
                .onChange(of: appearance) { _, new in new.applyToWindows() }
        }
    }
}
