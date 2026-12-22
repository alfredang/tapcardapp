import SwiftUI

/// Ways to reach a saved contact: phone, WhatsApp and email links built
/// from its fields with the account's default country code.
struct ContactLinks {
    let contact: Contact
    /// The office line (kept in the notes; the form passes its live value).
    var office: String
    var countryCode: String

    init(_ contact: Contact, office: String? = nil, countryCode: String) {
        self.contact = contact
        self.office = office ?? contact.officePhone
        self.countryCode = countryCode
    }

    /// Numbers to call, labelled: mobile first, then office.
    var callTargets: [(label: String, url: URL)] {
        var seen = Set<String>()
        return [("Mobile", contact.phone), ("Office", office)].compactMap { label, raw in
            let number = PhoneNumber.international(raw, countryCode: countryCode)
            guard number.count >= 7, seen.insert(number).inserted,
                  let url = URL(string: "tel:\(number)") else { return nil }
            return (label, url)
        }
    }

    /// wa.me chat with the WhatsApp number, or the mobile when none is set.
    var whatsapp: URL? {
        let raw = contact.whatsapp.trimmed.isEmpty ? contact.phone : contact.whatsapp
        let digits = PhoneNumber.internationalDigits(raw, countryCode: countryCode)
        guard digits.count >= 7 else { return nil }
        return URL(string: "https://wa.me/\(digits)")
    }

    var email: URL? {
        let address = contact.email.trimmed
        guard address.contains("@"), !address.contains(" ") else { return nil }
        return URL(string: "mailto:\(address)")
    }

    var isEmpty: Bool { callTargets.isEmpty && whatsapp == nil && email == nil }

    /// Settings → "Save to iPhone Contacts": adds or completes the person in
    /// the phone's Contacts (WhatsApp names chats from them).
    func saveToPhoneContacts() async {
        await PhoneContacts.save(contact, office: office, countryCode: countryCode)
    }
}

/// Call · WhatsApp · Email buttons at the top of a contact. A button with
/// nothing to use is shown dimmed; a contact with a mobile and an office
/// line asks which to call.
struct ContactActionBar: View {
    let links: ContactLinks
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 12) {
            callButton
            // The person goes into the phone's Contacts first, so WhatsApp shows their name.
            action("WhatsApp", "message.fill", Color(hex: "#25D366"), links.whatsapp) {
                await links.saveToPhoneContacts()
            }
            action("Email", "envelope.fill", Theme.primary, links.email)
        }
    }

    @ViewBuilder
    private var callButton: some View {
        let targets = links.callTargets
        if targets.count > 1 {
            Menu {
                ForEach(targets, id: \.url) { target in
                    Button {
                        openURL(target.url)
                    } label: {
                        Label("\(target.label)  \(target.url.absoluteString.dropFirst(4))", systemImage: "phone")
                    }
                }
            } label: {
                tile("Call", "phone.fill", Color(hex: "#34C759"), enabled: true)
            }
        } else {
            action("Call", "phone.fill", Color(hex: "#34C759"), targets.first?.url)
        }
    }

    private func action(_ title: String, _ icon: String, _ color: Color, _ url: URL?,
                        before: (@MainActor () async -> Void)? = nil) -> some View {
        Button {
            guard let url else { return }
            if let before {
                Task { await before(); openURL(url) }
            } else {
                openURL(url)
            }
        } label: {
            tile(title, icon, color, enabled: url != nil)
        }
        .buttonStyle(.plain)
        .disabled(url == nil)
    }

    private func tile(_ title: String, _ icon: String, _ color: Color, enabled: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(enabled ? color : Color.secondary.opacity(0.35)))
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(enabled ? Color.primary : Color.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .opacity(enabled ? 1 : 0.6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(enabled ? title : "\(title), not available")
    }
}

extension View {
    /// Long-press a contact row for Call / WhatsApp / Email.
    func contactActionsMenu(_ links: ContactLinks) -> some View {
        contextMenu {
            ForEach(links.callTargets, id: \.url) { target in
                Link(destination: target.url) { Label("Call \(target.label.lowercased())", systemImage: "phone") }
            }
            if let url = links.whatsapp {
                Button {
                    Task {
                        await links.saveToPhoneContacts()
                        await UIApplication.shared.open(url)
                    }
                } label: { Label("Chat on WhatsApp", systemImage: "message") }
            }
            if let url = links.email {
                Link(destination: url) { Label("Send email", systemImage: "envelope") }
            }
        }
    }
}
