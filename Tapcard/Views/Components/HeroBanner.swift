import SwiftUI

/// Welcome-screen hero, in the LahLah family style (see LahLah Passport Photo):
/// a tilted pair of sample business cards and the app's tagline on a brand
/// gradient. Cards above the text on iPhone, beside it on iPad.
struct HeroBanner: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        let layout = sizeClass == .regular
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 28))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
        layout {
            cards.frame(maxWidth: sizeClass == .regular ? nil : .infinity)
            tagline
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 20)
        // Fixed colours: white text needs the same contrast in light and dark.
        .background(LinearGradient(colors: [Color(hex: "#6A47F5"), Color(hex: "#3B2199")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(alignment: .topTrailing) {
            Circle()
                .fill(.white.opacity(0.08))
                .frame(width: 170, height: 170)
                .offset(x: 60, y: -70)
                .allowsHitTesting(false)
        }
        .clipShape(Self.shape)
        .shadow(color: Theme.primary.opacity(0.25), radius: 18, y: 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("heroBanner")
    }

    private var cards: some View {
        ZStack {
            MockBusinessCard(accent: Color(hex: "#F86E59"))
                .rotationEffect(.degrees(-9))
                .offset(x: -14, y: 6)
                .opacity(0.85)
            MockBusinessCard(accent: Color(hex: "#6A47F5"))
                .rotationEffect(.degrees(4))
                .offset(x: 10)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.green)
                        .background(Circle().fill(.white).padding(4))
                        .offset(x: 20, y: -10)
                }
        }
        .frame(width: 270, height: 176)
        .accessibilityHidden(true)
    }

    private var tagline: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your business card,\nnow digital.")
                .font(.title.weight(.heavy))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text("Create it, share it and capture leads in under two minutes.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A drawn personal business card for a made-up person: portrait, name, job,
/// contact lines and a QR code. Artwork, so its type sizes are fixed.
struct MockBusinessCard: View {
    let accent: Color

    private static let ink = Color(hex: "#19112D")
    private static let muted = Color(hex: "#655C7A")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                MockPortrait()
                    .frame(width: 46, height: 46)
                    .overlay(Circle().stroke(accent, lineWidth: 2))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Jordan Avery")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Self.ink)
                    Text("Product Design Lead")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Self.muted)
                    Text("Lumen Studio")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    line("phone.fill", "+65 9123 4567")
                    line("envelope.fill", "jordan@lumen.studio")
                    line("globe", "lumen.studio")
                }
                Spacer(minLength: 0)
                Image(systemName: "qrcode")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .foregroundStyle(Self.ink)
            }
        }
        .padding(14)
        .frame(width: 228, height: 138)
        .background(.white)
        .overlay(alignment: .leading) { accent.frame(width: 5) }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 8, y: 5)
    }

    private func line(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 11)
            Text(verbatim: text)
                .font(.system(size: 9.5))
                .foregroundStyle(Self.muted)
                .lineLimit(1)
        }
    }
}

/// A stylised head and shoulders, so no real person's photo is used.
private struct MockPortrait: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func oval(_ x: CGFloat, _ y: CGFloat, _ ow: CGFloat, _ oh: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: w * x, y: h * y, width: w * ow, height: h * oh))
            }
            let hair = Color(hex: "#33241A")
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#E7E0FF")))
            context.fill(oval(0.12, 0.72, 0.76, 0.6), with: .color(Color(hex: "#29385C")))
            context.fill(Path(CGRect(x: w * 0.42, y: h * 0.6, width: w * 0.16, height: h * 0.17)),
                         with: .color(Color(hex: "#E3B899")))
            context.fill(oval(0.28, 0.15, 0.44, 0.42), with: .color(hair))
            context.fill(oval(0.31, 0.24, 0.38, 0.42), with: .color(Color(hex: "#F2C7A6")))
            context.fill(oval(0.40, 0.42, 0.045, 0.045), with: .color(hair))
            context.fill(oval(0.555, 0.42, 0.045, 0.045), with: .color(hair))
        }
        .clipShape(Circle())
    }
}

#Preview {
    HeroBanner().padding()
}
