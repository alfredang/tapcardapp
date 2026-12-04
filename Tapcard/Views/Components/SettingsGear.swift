import SwiftUI

extension View {
    /// The Settings gear at the top right of a tab's navigation bar. Every
    /// tab has it, so Settings is one tap away wherever you are. Use inside a
    /// NavigationStack.
    func settingsGear() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
    }
}
