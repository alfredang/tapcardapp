import SwiftUI

/// The LahLah Card design system — a port of the web app's `globals.css`
/// (tapcard.tertiaryinfotech.com): a violet primary, coral accent and teal
/// highlight, in the site's light and dark palettes. Which one shows follows
/// Settings → Appearance (System / Light / Dark).
///
/// Hex values are the sRGB equivalents of the site's HSL custom properties.
enum Theme {
    // Neutrals — `--background` … `--input`
    static let background = Color(light: "#FCFBFF", dark: "#0D0916")
    static let surface = Color(light: "#FFFFFF", dark: "#130E20")
    static let surface2 = Color(light: "#F7F4FB", dark: "#1D162C")
    static let foreground = Color(light: "#19112D", dark: "#F9F8FC")
    static let mutedForeground = Color(light: "#655C7A", dark: "#A8A0BA")
    static let border = Color(light: "#E4DDEE", dark: "#2E2640")

    // Brand — `--primary`, `--accent` (coral), `--highlight` (teal)
    static let primary = Color(light: "#6A47F5", dark: "#886CF9")
    static let accent = Color(light: "#F86E59", dark: "#F77864")
    static let highlight = Color(light: "#16B6A0", dark: "#23C7B2")
    static let success = Color(light: "#259D65", dark: "#3BC283")

    /// The light palette, fixed. Card designs are the owner's published look
    /// and must not change with the app's appearance.
    enum Light {
        static let foreground = Color(hex: "#19112D")
        static let mutedForeground = Color(hex: "#655C7A")
        static let border = Color(hex: "#E4DDEE")
    }

    /// `.gradient-primary` — linear-gradient(100deg, primary, accent).
    static let gradientPrimary = LinearGradient(
        colors: [primary, accent],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// `--radius: 0.85rem` ≈ 14pt — the web's default corner radius.
    static let radius: CGFloat = 14
}

// ─── Reusable web-styled chrome ─────────────────────────────────────────────

/// The web `Surface` card: translucent white, hairline border, soft shadow.
struct SurfaceCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.surface.opacity(0.8),
                        in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
            .shadow(color: Theme.primary.opacity(0.10), radius: 24, y: 12)
    }
}

/// The web `variant="primary"` button: violet→coral gradient, white text,
/// violet glow shadow.
struct GradientButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Theme.gradientPrimary,
                        in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .shadow(color: Theme.primary.opacity(configuration.isPressed ? 0.15 : 0.30),
                    radius: 14, y: 8)
            .opacity(configuration.isPressed ? 0.9 : 1)
    }
}

/// The web `variant="outline"` button: transparent on white, hairline border.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.foreground)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(configuration.isPressed ? Theme.surface2 : Theme.surface,
                        in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}

extension View {
    /// Wrap in a web-style `Surface` card.
    func surfaceCard() -> some View { modifier(SurfaceCard()) }

    /// The auth/landing page backdrop: light lavender with the site's
    /// top violet wash (`from-primary/10 via-transparent`).
    func tapcardBackground() -> some View {
        background(
            ZStack {
                Theme.background
                LinearGradient(colors: [Theme.primary.opacity(0.10), .clear, .clear],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        )
    }
}

/// "LahLah Card" wordmark in the site's `.gradient-text` style.
struct GradientText: View {
    let text: String
    var font: Font = .system(size: 40, weight: .bold, design: .rounded)

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(Theme.gradientPrimary)
    }
}

extension Color {
    /// A colour that follows the app's appearance.
    init(light: String, dark: String) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

/// Settings → Appearance. Kept on the device; "System" follows the iPhone.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "tapcard.appearance"

    var id: Self { self }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// What to show now. The welcome and sign-in screens are light unless the
    /// user picked Dark; "System" follows the iPhone only once signed in.
    func shown(signedOut: Bool) -> AppAppearance {
        self == .system && signedOut ? .light : self
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    /// Sheets and full-screen covers follow the window, so set it there too.
    @MainActor
    func applyToWindows() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows { window.overrideUserInterfaceStyle = interfaceStyle }
        }
    }
}
