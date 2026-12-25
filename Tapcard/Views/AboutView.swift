import SwiftUI

/// The About tab: what LahLah Card is, its version, and a feedback box that goes
/// to the Tertiary Infotech WhatsApp support line. (Settings is reached from
/// the gear on the Cards tab.)
struct AboutView: View {
    @Environment(\.openURL) private var openURL
    @FocusState private var feedbackFocused: Bool

    @State private var feedbackTitle = ""
    @State private var feedback = ""
    @State private var sentVia: String?

    static let supportWhatsApp = "6588666375"
    static let supportEmail = "enquiry@tertiaryinfotech.com"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    header
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                Section("About") {
                    Text("LahLah Card turns any paper business card into a live digital card. Scan a card and it's read entirely on-device; review the details, pick one of 20 illustrated designs, and publish a shareable page with its own link and QR code. Edit everything right on the card, capture leads from people who view it, keep contacts, categories and follow-ups organised in the built-in planner, and watch views, taps and leads in Analytics — all from your phone.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                    LabeledContent("Version", value: Self.appVersion)
                    LabeledContent("Developer", value: "Tertiary Infotech Academy Pte Ltd")
                    Link(destination: Constants.supportURL) {
                        Label("tertiaryinfotech.com", systemImage: "globe")
                    }
                    Link(destination: Constants.privacyPolicyURL) {
                        Label("Privacy Policy", systemImage: "hand.raised.fill")
                    }
                    Link(destination: Constants.termsURL) {
                        Label("Terms of Service", systemImage: "doc.text.fill")
                    }
                }

                Section {
                    feedbackForm
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("About")
            .settingsGear()
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { feedbackFocused = false }
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            appIcon
                .frame(width: 84, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            Text("LahLah Card").font(.title2.bold())
            Text("Version \(Self.appVersion)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var appIcon: some View {
        if let icon = Self.appIconImage {
            Image(uiImage: icon).resizable().scaledToFill()
        } else {
            ZStack {
                Theme.gradientPrimary
                Image(systemName: "person.crop.rectangle.stack.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
    }

    /// The installed app icon, from the bundle's icon files.
    static var appIconImage: UIImage? {
        guard let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
              let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
              let files = primary["CFBundleIconFiles"] as? [String],
              let name = files.last else { return nil }
        return UIImage(named: name)
    }

    static var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    // MARK: Feedback

    private var feedbackForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Feedback").font(.title2.bold())
            Text("Tell us what you love or what we can improve — your note opens in WhatsApp or Mail, ready to send.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            fieldLabel("Title")
            TextField("A short subject", text: $feedbackTitle)
                .focused($feedbackFocused)
                .submitLabel(.next)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(fieldBackground)

            fieldLabel("Message")
            TextField("Share your thoughts…", text: $feedback, axis: .vertical)
                .focused($feedbackFocused)
                .lineLimit(6...12)
                .padding(14)
                .frame(minHeight: 150, alignment: .topLeading)
                .background(fieldBackground)

            sendButton("Send via WhatsApp", icon: "paperplane.fill",
                       color: Color(hex: "#25D366"), url: whatsAppURL, via: "WhatsApp")
            sendButton("Send via Email", icon: "envelope.fill",
                       color: Theme.primary, url: emailURL, via: "Mail")

            Text(sentVia.map { "Thanks! Finish sending in \($0)." }
                 ?? "WhatsApp +65 8866 6375 · \(Self.supportEmail). Your app version is added.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 4)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, -6)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.secondary.opacity(0.25), lineWidth: 1))
    }

    private var canSend: Bool { !feedback.trimmed.isEmpty }

    private func sendButton(_ title: String, icon: String, color: Color, url: URL?, via: String) -> some View {
        Button {
            guard let url else { return }
            openURL(url)
            feedbackFocused = false
            sentVia = via
        } label: {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Capsule().fill(color.opacity(canSend ? 1 : 0.45)))
        }
        .buttonStyle(.plain)
        .disabled(!canSend)
    }

    /// "LahLah Card feedback: <title>" plus the message and the app version.
    private var feedbackBody: String {
        let title = feedbackTitle.trimmed
        let heading = title.isEmpty ? "LahLah Card feedback" : "LahLah Card feedback: \(title)"
        return "\(heading)\n\n\(feedback.trimmed)\n\n— LahLah Card iOS \(Self.appVersion)"
    }

    private var whatsAppURL: URL? {
        var components = URLComponents(string: "https://wa.me/\(Self.supportWhatsApp)")!
        components.queryItems = [URLQueryItem(name: "text", value: feedbackBody)]
        return components.url
    }

    private var emailURL: URL? {
        let title = feedbackTitle.trimmed
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = Self.supportEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: title.isEmpty ? "LahLah Card feedback" : "LahLah Card feedback: \(title)"),
            URLQueryItem(name: "body", value: "\(feedback.trimmed)\n\n— LahLah Card iOS \(Self.appVersion)"),
        ]
        return components.url
    }
}
