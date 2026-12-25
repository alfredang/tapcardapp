import SwiftUI

/// First-run landing: the LahLah hero banner (a personal business card),
/// feature rows, and a gradient "Create free card" CTA. Light by default,
/// see `AppAppearance.shown(signedOut:)`.
struct WelcomeView: View {
    @Environment(AccountStore.self) private var account
    @State private var authMode: AuthView.Mode?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Centred; scrolls only when it has to (small iPhones, large text).
                GeometryReader { geo in
                    ScrollView {
                        content.frame(maxWidth: .infinity, minHeight: geo.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                }

                if let notice = account.sessionNotice {
                    Label(notice, systemImage: "lock.rotation")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.foreground)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.accent.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        .padding(.horizontal, 24)
                        .padding(.top, 12)
                }

                VStack(spacing: 12) {
                    Button("Create free card") { authMode = .signUp }
                        .buttonStyle(GradientButtonStyle())

                    Button("Log in") { authMode = .logIn }
                        .buttonStyle(OutlineButtonStyle())
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
            }
            .padding(.bottom, 16)
            // iPad: a readable column, not edge to edge.
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .tapcardBackground()
            .navigationDestination(item: $authMode) { mode in
                AuthView(mode: mode)
            }
            .onAppear {
                // Screenshot hook — no effect in a normal launch.
                if authMode == nil, let demo = DemoSupport.startInAuth { authMode = demo }
            }
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            GradientText(text: "LahLah Card",
                         font: .system(.title2, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            HeroBanner()

            VStack(alignment: .leading, spacing: 12) {
                featureRow("camera.viewfinder", "Scan paper cards with on-device OCR")
                featureRow("qrcode", "Share your card by QR code in seconds")
                featureRow("person.2.fill", "Keep leads and contacts in one place")
                featureRow("chart.bar.fill", "See views, taps and leads for your card")
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 16)
            .surfaceCard()
        }
        // Inside the scroll view, so it doesn't clip the shadows.
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }

    private func featureRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 28)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.foreground)
            Spacer(minLength: 0)
        }
    }
}
