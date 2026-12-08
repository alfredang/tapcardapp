import SwiftUI
import UIKit

/// A business card drawn from a contact's details: the card photo for a
/// contact captured from a screenshot (an email signature has no paper card).
/// Colours are fixed: it becomes an image, so it never follows the app's
/// appearance. Everything is sized from the width, so the same view is the
/// live preview in the contact form and the 1575×900 px saved image.
struct ContactBannerView: View {
    let contact: Contact

    static let aspect: CGFloat = 1.75

    private let ink = Color(hex: "#19112D")
    private let muted = Color(hex: "#655C7A")

    var body: some View {
        GeometryReader { geo in
            let u = geo.size.width / 100
            HStack(spacing: 0) {
                brandBand(u)
                    .frame(width: 30 * u)
                details(u)
                    .padding(.horizontal, 5 * u)
                    .padding(.vertical, 4 * u)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(Color.white)
            }
        }
        .aspectRatio(Self.aspect, contentMode: .fit)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .combine)
    }

    private func brandBand(_ u: CGFloat) -> some View {
        ZStack {
            LinearGradient(colors: [palette.start, palette.end],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 2.4 * u) {
                Text(initials)
                    .font(.system(size: (initials.count > 2 ? 6 : 8) * u, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(2 * u)
                    .frame(width: 17 * u, height: 17 * u)
                    .background(.white.opacity(0.18), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.55), lineWidth: 0.35 * u))
                if !company.isEmpty {
                    Text(company)
                        .font(.system(size: 2.5 * u, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 2.5 * u)
                }
            }
        }
    }

    private func details(_ u: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(contact.name.trimmed.isEmpty ? "Name" : contact.name.trimmed)
                .font(.system(size: 5.6 * u, weight: .bold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if !contact.position.trimmed.isEmpty {
                Text(contact.position.trimmed)
                    .font(.system(size: 2.7 * u, weight: .medium))
                    .foregroundStyle(muted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 0.8 * u)
            }
            if !company.isEmpty {
                Text(company)
                    .font(.system(size: 2.7 * u, weight: .semibold))
                    .foregroundStyle(palette.start)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 0.5 * u)
            }
            Capsule()
                .fill(LinearGradient(colors: [palette.start, palette.end], startPoint: .leading, endPoint: .trailing))
                .frame(width: 10 * u, height: 0.5 * u)
                .padding(.vertical, 2.4 * u)
            VStack(alignment: .leading, spacing: 1.3 * u) {
                ForEach(rows, id: \.icon) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 1.8 * u) {
                        Image(systemName: row.icon)
                            .font(.system(size: 2.3 * u, weight: .semibold))
                            .foregroundStyle(palette.start)
                            .frame(width: 3 * u)
                        Text(row.text)
                            .font(.system(size: 2.5 * u))
                            .foregroundStyle(ink)
                            .lineLimit(row.icon == "mappin.and.ellipse" ? 2 : 1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
        }
    }

    // MARK: - Content

    private var company: String { contact.company.trimmed }

    private var rows: [(icon: String, text: String)] {
        var rows: [(String, String)] = []
        let phone = contact.phone.trimmed
        let office = contact.officePhone.trimmed
        if !phone.isEmpty { rows.append(("phone.fill", phone)) }
        if !office.isEmpty, office.filter(\.isNumber) != phone.filter(\.isNumber) {
            rows.append(("building.2.fill", office))
        }
        if !contact.email.trimmed.isEmpty { rows.append(("envelope.fill", contact.email.trimmed)) }
        let site = contact.website.trimmed
            .replacingOccurrences(of: #"^https?://"#, with: "", options: .regularExpression)
        if !site.isEmpty { rows.append(("globe", site)) }
        if !contact.address.trimmed.isEmpty { rows.append(("mappin.and.ellipse", contact.address.trimmed)) }
        return rows
    }

    /// "KWONG WAI SHIU HOSPITAL" → "KWSH"; the person's initials without a company.
    private var initials: String {
        let skip: Set<String> = ["pte", "ltd", "the", "of", "and", "&", "inc", "llc", "co", "corp", "sdn", "bhd"]
        let source = company.isEmpty ? contact.name : company
        let letters = source.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .filter { !skip.contains($0.lowercased()) }
            .compactMap(\.first)
        let result = String(letters.prefix(4)).uppercased()
        return result.isEmpty ? "?" : result
    }

    /// A dark gradient picked from the company (stable across launches), so
    /// one organisation's contacts share a colour.
    private var palette: (start: Color, end: Color) {
        let themes: [CardTheme] = [.corporate, .ocean, .forest, .indigo, .teal, .crimson,
                                   .midnight, .sky, .graphite, .modern]
        let key = (company.isEmpty ? contact.name : company).lowercased()
        let hash = key.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0x7fff_ffff }
        let hexes = themes[hash % themes.count].gradientHexes
        return (Color(hex: hexes.start), Color(hex: hexes.end))
    }
}

enum ContactBanner {
    /// Points; rendered at 1.5× → 1575×900 px (CardImageStore keeps ≤1600).
    static let size = CGSize(width: 1050, height: 600)

    @MainActor
    static func image(for contact: Contact) -> UIImage? {
        let renderer = ImageRenderer(content: ContactBannerView(contact: contact)
            .frame(width: size.width, height: size.height))
        renderer.scale = 1.5
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
