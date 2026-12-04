import SwiftUI
import PhotosUI

// ─── Per-theme design tokens ────────────────────────────────────────────────

extension CardTheme {
    /// Dark-surface templates render light text on a dark card.
    var isDark: Bool {
        switch self {
        case .dark, .luxury, .midnight, .graphite: true
        default: false
        }
    }

    var accent: Color {
        switch self {
        case .minimalist: Color(hex: "#111111")
        case .dark: Color(hex: "#22D3EE")
        case .midnight: Color(hex: "#38BDF8")
        case .graphite: Color(hex: "#D4D4D8")
        case .lavender: Color(hex: "#7C3AED")
        case .mint: Color(hex: "#047857")
        case .peach: Color(hex: "#C2410C")
        default: Color(hex: gradientHexes.start)
        }
    }

    var banner: LinearGradient {
        LinearGradient(colors: [Color(hex: gradientHexes.start),
                                Color(hex: gradientHexes.end)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var actionGradient: LinearGradient {
        let solid: String?
        switch self {
        case .minimalist: solid = "#111111"
        case .amber: solid = "#B45309"
        case .lavender: solid = "#7C3AED"
        case .mint: solid = "#047857"
        case .peach: solid = "#C2410C"
        case .sky: solid = "#0369A1"
        case .dark: solid = "#26262E"
        case .graphite: solid = "#F4F4F5"
        default: solid = nil
        }
        return solid.map { LinearGradient(colors: [Color(hex: $0), Color(hex: $0)], startPoint: .leading, endPoint: .trailing) } ?? banner
    }

    var surface: Color { isDark ? Color(hex: "#17171D") : .white }
    var textColor: Color { isDark ? Color(hex: "#F4F4F5") : Theme.Light.foreground }
    var subtextColor: Color { isDark ? Color(hex: "#A1A1AA") : Theme.Light.mutedForeground }
    var chip: Color { accent.opacity(isDark ? 0.22 : 0.10) }
}

// ─── Native card preview ────────────────────────────────────────────────────

/// A field on the card — used to jump from a tapped preview element straight
/// to its form field.
enum CardField: Hashable {
    case fullName, jobTitle, tagline, company, email, mobile, officePhone,
         whatsapp, website, addressLine1, addressLine2, zipcode, bio,
         linkedin, facebook, instagram
}

/// The digital card rendered natively, Blinq-style — a pure function of
/// `BusinessCard`, so theme and field edits re-render instantly.
///
/// Two modes:
/// - read-only (`card:`) — how visitors see it;
/// - WYSIWYG (`editing:`) — every text element becomes an inline field,
///   edited in place with the card's own typography and colors.
struct CardPreviewView: View {
    private let stored: BusinessCard
    private var editing: Binding<BusinessCard>?
    /// The card's call-to-action. On the real card visitors tap "Save
    /// Contact" to download the vCard; in the app the button always does
    /// something real — save/publish/share — never a dead control.
    private let ctaTitle: String
    private let onCTA: (() -> Void)?
    /// Set by `fullBleed(top:)`: the card spans the screen edge to edge and
    /// its banner reaches up under the status and navigation bars.
    private var bleedTop: CGFloat?
    /// Set by `photoActions(_:)`: the read-only card (Home) gets a camera
    /// button on the profile photo, saving straight away.
    private var photoActions: PhotoActions?

    /// What the profile-photo button does on a read-only card.
    struct PhotoActions {
        /// Save the new photo (a data URL, or "" to remove it).
        let save: (String) -> Void
        /// "Use my LinkedIn photo", when the server can import it.
        var importLinkedIn: (() -> Void)?
    }

    init(card: BusinessCard, ctaTitle: String = "Save Contact",
         onCTA: (() -> Void)? = nil) {
        stored = card
        editing = nil
        self.ctaTitle = ctaTitle
        self.onCTA = onCTA
    }

    init(editing: Binding<BusinessCard>, ctaTitle: String,
         onCTA: @escaping () -> Void) {
        stored = editing.wrappedValue
        self.editing = editing
        self.ctaTitle = ctaTitle
        self.onCTA = onCTA
    }

    private var card: BusinessCard { editing?.wrappedValue ?? stored }
    private var isEditing: Bool { editing != nil }

    private var theme: CardTheme { card.theme }
    /// The owner's custom accent when set, else the design's own — the same
    /// rule the web card uses, so app and web always match.
    private var accent: Color { card.customAccentHex.map { Color(hex: $0) } ?? theme.accent }
    private var chip: Color { accent.opacity(theme.isDark ? 0.22 : 0.10) }
    @Environment(\.dialCountryCode) private var countryCode

    // Image editing (photo library) + maps chooser state.
    private enum ImageTarget { case avatar, banner }
    @State private var imageTarget: ImageTarget = .avatar
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    /// "Paste image URL" — the typed URL and its prompt.
    @State private var showImageURLPrompt = false
    @State private var imageURLEntry = ""
    @State private var imageURLError: String?
    @State private var showMapChooser = false
    /// Image Playground (Apple Intelligence) for `imageTarget`.
    @State private var showImagePlayground = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Banner + overlapping avatar (both replaceable while editing).
            // Images render as overlays: overlay content has no say in
            // layout, so a huge photo can't inflate the row height.
            Color.clear
                .frame(height: 136 + (bleedTop ?? 0))
                .frame(maxWidth: .infinity)
                .background(CardDesignBanner(theme: theme))
                .overlay {
                    if !card.coverBanner.trimmed.isEmpty {
                        CardImageView(source: card.coverBanner)
                    }
                }
                .clipped()
                .overlay(alignment: .topTrailing) {
                    if isEditing {
                        imageMenu(for: .banner).padding(8)
                    }
                }
            HStack {
                Spacer()
                ZStack(alignment: .bottomTrailing) {
                    avatar
                    if isEditing || photoActions != nil {
                        imageMenu(for: .avatar).offset(x: 4, y: 4)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.top, -58)

            // Identity — in editing mode every line is typed in place.
            VStack(alignment: .center, spacing: 5) {
                inlineText("Your Name", \.fullName,
                           font: theme.identityFont, color: theme.textColor)
                inlineText("Job title", \.jobTitle,
                           font: .subheadline, color: theme.subtextColor)
                inlineText("Tagline", \.tagline,
                           font: .footnote.italic(), color: accent)
                bioText
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 18)
            .padding(.top, 10)

            // Contact rows — inline-editable too.
            VStack(alignment: .leading, spacing: 8) {
                row("building.2.fill", "Company", \.company)
                row("iphone", "Mobile", \.mobile, keyboard: .phonePad)
                row("phone.fill", "Landline", \.officePhone, keyboard: .phonePad)
                row("message.fill", "WhatsApp", \.whatsapp, keyboard: .phonePad)
                row("envelope.fill", "Email", \.email, keyboard: .emailAddress)
                row("globe", "Website", \.website, keyboard: .URL)
                addressBlock
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)

            // The card's call-to-action. Tappable whenever a real action was
            // provided; plain artwork otherwise.
            Group {
                if let onCTA {
                    Button(action: onCTA) { ctaLabel }
                        .buttonStyle(.plain)
                } else {
                    ctaLabel
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .background(theme.surface)
        .clipShape(outline)
        .overlay(
            outline.stroke(theme.isDark ? .white.opacity(0.08) : Theme.Light.border,
                           lineWidth: bleedTop == nil ? 1 : 0)
        )
        .shadow(color: accent.opacity(0.18), radius: 18, y: 10)
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .appleIntelligenceImageSheet(
            isPresented: $showImagePlayground,
            // A photo of you lets it draw your likeness.
            sourceImage: imageTarget == .avatar ? CardImageView.decode(card.profilePhoto) : nil
        ) { applyImage($0) }
        .alert("Paste image URL", isPresented: $showImageURLPrompt) {
            TextField("https://…", text: $imageURLEntry)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button("Use image") { importImageURL() }
        } message: {
            Text("Save your LinkedIn photo, upload it anywhere public, and paste the link — or copy an image address straight from the web.")
        }
        .alert("Couldn't load that image",
               isPresented: Binding(get: { imageURLError != nil },
                                    set: { if !$0 { imageURLError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(imageURLError ?? "")
        }
        .onChange(of: photoItem) {
            guard let item = photoItem else { return }
            photoItem = nil
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self),
                          let image = UIImage(data: data) else {
                        imageURLError = "Choose a supported photo and try again."
                        return
                    }
                    applyImage(image)
                } catch { imageURLError = "Couldn't import that photo. Try again." }
            }
        }
    }

    /// A camera button on the profile photo of a read-only card.
    func photoActions(_ actions: PhotoActions) -> Self {
        var copy = self
        copy.photoActions = actions
        return copy
    }

    /// Edge to edge, the top corners sit off-screen, so only the bottom
    /// ones round.
    func fullBleed(top: CGFloat) -> Self {
        var copy = self
        copy.bleedTop = top
        return copy
    }

    private var outline: UnevenRoundedRectangle {
        let r = theme.cornerRadius
        let top: CGFloat = bleedTop == nil ? r : 0
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: r,
                                      bottomTrailingRadius: r, topTrailingRadius: top,
                                      style: .continuous)
    }

    // ─── Image editing ──────────────────────────────────────────────────────

    private var currentImage: String {
        imageTarget == .avatar ? card.profilePhoto : card.coverBanner
    }

    private func setImage(_ value: String) {
        if editing == nil, imageTarget == .avatar {
            photoActions?.save(value)
            return
        }
        switch imageTarget {
        case .avatar: editing?.wrappedValue.profilePhoto = value
        case .banner: editing?.wrappedValue.coverBanner = value
        }
    }

    private var imageKind: CardImageKind { imageTarget == .avatar ? .avatar : .banner }

    /// Downscale, compress and store as a base64 data URL (the same format
    /// the web builder uploads), keeping payloads well under the API cap.
    private func applyImage(_ image: UIImage) {
        guard let url = imageKind.dataURL(for: image) else { return }
        setImage(url)
    }

    /// Fetch a pasted image URL and store it like any picked photo — the
    /// bytes are downscaled into the card, so the card keeps working even if
    /// the original link later disappears.
    private func importImageURL() {
        let raw = imageURLEntry.trimmed
        guard !raw.isEmpty else { return }
        let normalized = raw.lowercased().hasPrefix("http") ? raw : "https://" + raw
        guard let url = URL(string: normalized) else {
            imageURLError = "That doesn't look like a valid link."
            return
        }
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                      let image = UIImage(data: data) else {
                    imageURLError = "That link didn't return an image. Try the direct image address, ending in .jpg or .png."
                    return
                }
                applyImage(image)
            } catch {
                imageURLError = error.localizedDescription
            }
        }
    }

    /// Camera badge that opens an anchored menu right where it sits — no
    /// detached bottom sheet.
    private func imageMenu(for target: ImageTarget) -> some View {
        Menu {
            if target == .avatar, let importLinkedIn = photoActions?.importLinkedIn {
                Button(action: importLinkedIn) {
                    Label("Use my LinkedIn photo", systemImage: "person.crop.square")
                }
            }
            Button {
                imageTarget = target
                showPhotoPicker = true
            } label: {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
            }
            IfImagePlaygroundSupported {
                Button {
                    imageTarget = target
                    showImagePlayground = true
                } label: {
                    Label("Create with Apple Intelligence", systemImage: "apple.intelligence")
                }
            }
            Button {
                imageTarget = target
                imageURLEntry = ""
                showImageURLPrompt = true
            } label: {
                Label("Paste image URL", systemImage: "link")
            }
            if !(target == .avatar ? card.profilePhoto : card.coverBanner).isEmpty {
                Button(role: .destructive) {
                    imageTarget = target
                    setImage("")
                } label: {
                    Label("Remove image", systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: "camera.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.55), in: Circle())
        }
        .accessibilityLabel(target == .avatar ? "Change profile photo" : "Change banner image")
    }


    private var avatar: some View {
        Circle()
            .fill(accent)
            .frame(width: 116, height: 116)
            .overlay {
                if !card.profilePhoto.trimmed.isEmpty {
                    CardImageView(source: card.profilePhoto)
                } else {
                    Text(initials)
                        .font(.largeTitle.bold())
                        .foregroundStyle(theme.isDark ? .black : .white)
                }
            }
            .clipShape(Circle())
            .overlay(Circle().stroke(theme.surface, lineWidth: 4))
    }

    // ─── Structured address ─────────────────────────────────────────────────

    /// Editing: line 1 / line 2 / postal code typed in place. Read-only: the
    /// composed address, tappable to open Apple Maps or Google Maps.
    @ViewBuilder
    private var addressBlock: some View {
        if isEditing {
            HStack(alignment: .top, spacing: 10) {
                addressChip
                VStack(spacing: 6) {
                    inlineText("Address line 1", \.addressLine1,
                               font: .footnote, color: theme.textColor)
                    inlineText("Address line 2", \.addressLine2,
                               font: .footnote, color: theme.textColor)
                    inlineText("Postal code", \.zipcode,
                               font: .footnote, color: theme.textColor)
                }
            }
        } else if !card.composedAddress.isEmpty {
            Button {
                showMapChooser = true
            } label: {
                HStack(spacing: 10) {
                    addressChip
                    Text(card.composedAddress)
                        .font(.footnote)
                        .foregroundStyle(theme.textColor)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.plain)
            .confirmationDialog("Open address in…", isPresented: $showMapChooser,
                                titleVisibility: .visible) {
                Button("Apple Maps") { openMaps(apple: true) }
                Button("Google Maps") { openMaps(apple: false) }
            }
        }
    }

    private var addressChip: some View {
        Image(systemName: "mappin.and.ellipse")
            .font(.caption)
            .foregroundStyle(accent)
            .frame(width: 30, height: 30)
            .background(chip, in: Circle())
    }

    private func openMaps(apple: Bool) {
        let query = card.composedAddress
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let raw = apple
            ? "https://maps.apple.com/?q=\(query)"
            : "https://www.google.com/maps/search/?api=1&query=\(query)"
        if let url = URL(string: raw) { openURL(url) }
    }

    /// The design's own button, unless the owner picked a colour scheme —
    /// then the button follows it like the icons and tagline do.
    private var ctaLabel: some View {
        let custom = card.customAccentHex
        let darkText = custom.map { Color.isLight(hex: $0) } ?? (theme == .luxury || theme == .graphite)
        return Text(ctaTitle)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(darkText ? .black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(custom.map { AnyShapeStyle(Color(hex: $0)) } ?? AnyShapeStyle(theme.actionGradient),
                        in: Capsule())
    }

    /// The short bio under the identity block — multiline, capped at 1000
    /// characters while editing.
    @ViewBuilder
    private var bioText: some View {
        if isEditing {
            TextField("Short bio (up to 1000 characters)",
                      text: Binding(
                          get: { editing?.wrappedValue.bio ?? "" },
                          set: { editing?.wrappedValue.bio = String($0.prefix(1000)) }
                      ),
                      axis: .vertical)
                .font(.footnote)
                .foregroundStyle(theme.subtextColor)
                .lineLimit(1...5)
                .padding(.top, 4)
        } else if !card.bio.trimmed.isEmpty {
            Text(card.bio)
                .font(.footnote)
                .foregroundStyle(theme.subtextColor)
                .padding(.top, 4)
        }
    }

    /// A binding into the edited card for one field.
    private func binding(_ keyPath: WritableKeyPath<BusinessCard, String>) -> Binding<String> {
        Binding(
            get: { editing?.wrappedValue[keyPath: keyPath] ?? "" },
            set: { editing?.wrappedValue[keyPath: keyPath] = $0 }
        )
    }

    /// Text that becomes an in-place field while editing; hidden entirely when
    /// read-only and empty (identity lines and rows share this rule).
    @ViewBuilder
    private func inlineText(_ placeholder: String,
                            _ keyPath: WritableKeyPath<BusinessCard, String>,
                            font: Font, color: Color,
                            keyboard: UIKeyboardType = .default) -> some View {
        if isEditing {
            TextField(placeholder, text: binding(keyPath))
                .font(font)
                .foregroundStyle(color)
                .keyboardType(keyboard)
                .textInputAutocapitalization(keyboard == .emailAddress || keyboard == .URL ? .never : .words)
                .autocorrectionDisabled(keyboard == .emailAddress || keyboard == .URL)
        } else if keyPath == \.fullName {
            Text(card.fullName.trimmed.isEmpty ? "Your Name" : card.fullName)
                .font(font)
                .foregroundStyle(color)
        } else if !card[keyPath: keyPath].trimmed.isEmpty {
            Text(card[keyPath: keyPath])
                .font(font)
                .foregroundStyle(color)
        }
    }

    @ViewBuilder
    private func row(_ icon: String, _ placeholder: String,
                     _ keyPath: WritableKeyPath<BusinessCard, String>,
                     keyboard: UIKeyboardType = .default) -> some View {
        if isEditing {
            rowContent(icon, placeholder, keyPath, keyboard: keyboard)
        } else if !card[keyPath: keyPath].trimmed.isEmpty {
            // Read-only rows act: website opens the default browser, email
            // composes, phone numbers dial.
            if let url = actionURL(for: keyPath) {
                Button {
                    openURL(url)
                } label: {
                    rowContent(icon, placeholder, keyPath, keyboard: keyboard)
                }
                .buttonStyle(.plain)
            } else {
                rowContent(icon, placeholder, keyPath, keyboard: keyboard)
            }
        }
    }

    private func rowContent(_ icon: String, _ placeholder: String,
                            _ keyPath: WritableKeyPath<BusinessCard, String>,
                            keyboard: UIKeyboardType) -> some View {
        HStack(spacing: 10) {
            if keyPath == \.whatsapp {
                // Outline mark in the accent on the same chip as the other
                // rows — the green brand badge stood out from them.
                ZStack {
                    WhatsAppBubble().stroke(accent, lineWidth: 1.5)
                    Image(systemName: "phone.fill")
                        .font(.system(size: 6.5, weight: .bold))
                        .foregroundStyle(accent)
                }
                .frame(width: 14, height: 14)
                .frame(width: 30, height: 30)
                .background(chip, in: Circle())
                .accessibilityLabel("WhatsApp")
            } else {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(accent)
                    .frame(width: 30, height: 30)
                    .background(chip, in: Circle())
            }
            inlineText(placeholder, keyPath,
                       font: .footnote, color: theme.textColor,
                       keyboard: keyboard)
                .lineLimit(2)
        }
    }

    /// The tap action for a read-only row, when it has one.
    private func actionURL(for keyPath: WritableKeyPath<BusinessCard, String>) -> URL? {
        let value = card[keyPath: keyPath].trimmed
        switch keyPath {
        case \.website:
            let raw = value.lowercased().hasPrefix("http") ? value : "https://" + value
            return URL(string: raw)
        case \.email:
            return URL(string: "mailto:\(value)")
        case \.mobile, \.officePhone:
            let number = PhoneNumber.international(value, countryCode: countryCode)
            return number.isEmpty ? nil : URL(string: "tel:\(number)")
        case \.whatsapp:
            // wa.me wants the full international number, digits only.
            let digits = PhoneNumber.internationalDigits(value, countryCode: countryCode)
            return digits.isEmpty ? nil : URL(string: "https://wa.me/\(digits)")
        default:
            return nil
        }
    }

    private var initials: String {
        let parts = card.fullName.trimmed.split(separator: " ").prefix(2)
        let letters = parts.compactMap(\.first).map(String.init).joined()
        return letters.isEmpty ? "T" : letters.uppercased()
    }
}

// ─── Card imagery ───────────────────────────────────────────────────────────

/// Renders a card image source — a base64 `data:` URL (uploaded/AI-generated)
/// or a hosted https URL — filling its frame.
struct CardImageView: View {
    let source: String

    var body: some View {
        if let ui = Self.decode(source) {
            Image(uiImage: ui).resizable().scaledToFill()
        } else if source.hasPrefix("http"), let url = URL(string: source) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.clear
            }
        }
    }

    /// Decode a `data:image/...;base64,` URL into a UIImage.
    static func decode(_ source: String) -> UIImage? {
        guard source.hasPrefix("data:"),
              let comma = source.firstIndex(of: ",") else { return nil }
        let base64 = String(source[source.index(after: comma)...])
        guard let data = Data(base64Encoded: base64) else { return nil }
        return UIImage(data: data)
    }
}

// ─── Theme swatch grid ──────────────────────────────────────────────────────

/// All 20 templates as tappable gradient swatches. Selection re-renders any
/// `CardPreviewView` bound to the same card instantly.
struct ThemeSwatchGrid: View {
    @Binding var selection: CardTheme
    /// The card's own banner (uploaded, or made with Apple Intelligence). When
    /// set, a "Custom" tile leads the grid as the selected design, and picking
    /// a template clears it so the template's artwork shows again.
    var customBanner: Binding<String>? = nil

    private var hasCustom: Bool { !(customBanner?.wrappedValue.trimmed.isEmpty ?? true) }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 12)], spacing: 14) {
            if hasCustom, let banner = customBanner?.wrappedValue {
                customTile(banner)
            }
            ForEach(CardTheme.allCases) { theme in
                let isSelected = !hasCustom && selection == theme
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        if hasCustom { customBanner?.wrappedValue = "" }
                        selection = theme
                    }
                } label: {
                    VStack(spacing: 0) {
                        CardDesignBanner(theme: theme).frame(height: 64)
                        Circle().fill(theme.accent)
                            .frame(width: 38, height: 38)
                            .overlay(Image(systemName: "person.fill").foregroundStyle(theme.isDark ? .black : .white))
                            .overlay(Circle().stroke(theme.surface, lineWidth: 3))
                            .padding(.top, -19)
                        Text(theme.designName).font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.textColor).padding(.top, 5)
                        Text(theme.label).font(.caption).foregroundStyle(theme.subtextColor)
                            .padding(.bottom, 12)
                    }
                    .frame(maxWidth: .infinity)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
                    .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius)
                        .stroke(isSelected ? Theme.primary : Theme.border, lineWidth: isSelected ? 3 : 1))
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.white, Theme.primary).padding(7)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(theme.designName), \(theme.label) design")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    /// The card's own banner, in the current design's colours.
    private func customTile(_ banner: String) -> some View {
        let theme = selection
        return VStack(spacing: 0) {
            Color.clear.frame(height: 64)
                .overlay { CardImageView(source: banner) }
                .clipped()
            Circle().fill(theme.accent)
                .frame(width: 38, height: 38)
                .overlay(Image(systemName: "sparkles").foregroundStyle(theme.isDark ? .black : .white))
                .overlay(Circle().stroke(theme.surface, lineWidth: 3))
                .padding(.top, -19)
            Text("Custom").font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.textColor).padding(.top, 5)
            Text("Your banner · \(theme.designName) colours").font(.caption).foregroundStyle(theme.subtextColor)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).stroke(Theme.primary, lineWidth: 3))
        .overlay(alignment: .topTrailing) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.white, Theme.primary).padding(7)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Custom design, your own banner")
        .accessibilityAddTraits(.isSelected)
    }
}

// ─── Shared editable form sections ──────────────────────────────────────────

/// The card's editable fields — shared by the scan-review flow and the saved
/// card editor so the two never drift. Every field has a one-tap clear (⊗),
/// and the bound `FocusState` lets a tap on the preview jump straight here.
struct CardFormFields: View {
    @Binding var card: BusinessCard
    var focus: FocusState<CardField?>.Binding

    var body: some View {
        Section("Identity") {
            field("Full name", text: $card.fullName, icon: "person", focus: .fullName, required: true)
            field("Job title", text: $card.jobTitle, icon: "briefcase", focus: .jobTitle)
            field("Tagline", text: $card.tagline, icon: "quote.opening", focus: .tagline)
            field("Company", text: $card.company, icon: "building.2", focus: .company)
        }

        Section("Contact") {
            field("Email", text: $card.email, icon: "envelope", focus: .email,
                  keyboard: .emailAddress, required: true)
            field("Mobile", text: $card.mobile, icon: "iphone", focus: .mobile, keyboard: .phonePad)
            field("Landline", text: $card.officePhone, icon: "phone", focus: .officePhone, keyboard: .phonePad)
            field("WhatsApp", text: $card.whatsapp, icon: "message", focus: .whatsapp, keyboard: .phonePad)
            field("Website", text: $card.website, icon: "globe", focus: .website, keyboard: .URL)
            field("Address line 1", text: $card.addressLine1, icon: "mappin.and.ellipse", focus: .addressLine1)
            field("Address line 2", text: $card.addressLine2, icon: "mappin", focus: .addressLine2)
            field("Postal code", text: $card.zipcode, icon: "number", focus: .zipcode)
            bioField
        }

        Section("Social") {
            field("LinkedIn", text: $card.linkedin, icon: "link", focus: .linkedin)
            field("Facebook", text: $card.facebook, icon: "hand.thumbsup", focus: .facebook)
            field("Instagram", text: $card.instagram, icon: "camera", focus: .instagram)
        }

        Section("Choose a design · 20 templates") {
            ThemeSwatchGrid(selection: $card.theme, customBanner: $card.coverBanner)
        }
    }

    /// Multiline bio, capped at 1000 characters with a live count.
    private var bioField: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Image(systemName: "text.alignleft")
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                TextField("Short bio",
                          text: Binding(
                              get: { card.bio },
                              set: { card.bio = String($0.prefix(1000)) }
                          ),
                          axis: .vertical)
                    .lineLimit(2...6)
                    .focused(focus, equals: .bio)
                if !card.bio.isEmpty {
                    Button {
                        card.bio = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear bio")
                }
            }
            if !card.bio.isEmpty {
                Text("\(card.bio.count)/1000")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .id(CardField.bio)
    }

    @ViewBuilder
    private func field(
        _ title: String,
        text: Binding<String>,
        icon: String,
        focus focusField: CardField,
        keyboard: UIKeyboardType = .default,
        required: Bool = false
    ) -> some View {
        HStack {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            TextField(required ? "\(title) (required)" : title, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(keyboard == .emailAddress || keyboard == .URL ? .never : .words)
                .autocorrectionDisabled(keyboard == .emailAddress || keyboard == .URL)
                .focused(focus, equals: focusField)
            if !text.wrappedValue.isEmpty {
                Button {
                    text.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear \(title)")
            }
        }
        .id(focusField)
    }
}


// ─── WhatsApp brand glyph ───────────────────────────────────────────────────

/// A drawn WhatsApp mark — green speech bubble with a tail and a white
/// handset — since SF Symbols carries no brand icons.
struct WhatsAppGlyph: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                WhatsAppBubble()
                    .fill(Color(hex: "#25D366"))
                Image(systemName: "phone.fill")
                    .font(.system(size: s * 0.40, weight: .semibold))
                    .foregroundStyle(.white)
                    .offset(x: s * 0.01, y: -s * 0.02)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("WhatsApp")
    }
}

/// Speech-bubble circle with the characteristic bottom-left tail.
struct WhatsAppBubble: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let s = min(rect.width, rect.height)
        let bubble = CGRect(x: rect.midX - s / 2, y: rect.midY - s / 2, width: s, height: s)
        path.addEllipse(in: bubble.insetBy(dx: s * 0.02, dy: s * 0.02))
        // Tail: small wedge poking out at the lower-left.
        path.move(to: CGPoint(x: bubble.minX + s * 0.10, y: bubble.maxY - s * 0.30))
        path.addLine(to: CGPoint(x: bubble.minX + s * 0.02, y: bubble.maxY - s * 0.02))
        path.addLine(to: CGPoint(x: bubble.minX + s * 0.34, y: bubble.maxY - s * 0.10))
        path.closeSubpath()
        return path
    }
}
