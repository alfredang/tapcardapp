import SwiftUI
import PhotosUI
import Photos

/// The screenshots in the photo library: the newest one, so "take a
/// screenshot of the signature, open LahLah Card" needs no picking.
@MainActor
enum ScreenshotLibrary {
    private static let handledKey = "tapcard.handledScreenshotID"

    static var hasAccess: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .authorized || status == .limited
    }

    static func requestAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    static func latest() -> PHAsset? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "(mediaSubtypes & %d) != 0",
                                        PHAssetMediaSubtype.photoScreenshot.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        return PHAsset.fetchAssets(with: .image, options: options).firstObject
    }

    /// A screenshot from the last 15 minutes not yet offered. Never asks for
    /// access: only works once the user has allowed Photos.
    static func fresh() -> PHAsset? {
        guard hasAccess, let asset = latest(), let date = asset.creationDate,
              date > Date().addingTimeInterval(-15 * 60),
              asset.localIdentifier != UserDefaults.standard.string(forKey: handledKey) else { return nil }
        return asset
    }

    static func markHandled(_ id: String) {
        UserDefaults.standard.set(id, forKey: handledKey)
    }

    static func image(of asset: PHAsset) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(for: asset, targetSize: PHImageManagerMaximumSize,
                                                  contentMode: .default, options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }
}

/// How the user asked for a screenshot.
enum ScreenshotRequest: Equatable {
    /// The newest screenshot in Photos (asks for access the first time).
    case latest
    /// The photo picker.
    case choose
    /// The image on the clipboard.
    case paste
    /// A screenshot from the last few minutes if there is one, else the picker.
    case best
    /// The camera: photograph a signature on a computer screen or on paper.
    case camera
}

/// Where a request's picture comes from.
@MainActor
enum PictureSource {
    enum Outcome {
        case image(UIImage)
        case picker
        case camera
        case message(String)
    }

    static func fetch(_ request: ScreenshotRequest) async -> Outcome {
        switch request {
        case .camera: return .camera
        case .choose: return .picker
        case .paste:
            if let image = UIPasteboard.general.image { return .image(image) }
            return .message("There's no image on the clipboard.")
        case .best:
            if let asset = ScreenshotLibrary.fresh() { return await open(asset) }
            return .picker
        case .latest:
            var allowed = ScreenshotLibrary.hasAccess
            if !allowed { allowed = await ScreenshotLibrary.requestAccess() }
            // No Photos access: the picker needs none.
            guard allowed else { return .picker }
            if let asset = ScreenshotLibrary.latest() { return await open(asset) }
            return .message("No screenshots in Photos yet. Take one (side button + volume up), then try again.")
        }
    }

    private static func open(_ asset: PHAsset) async -> Outcome {
        ScreenshotLibrary.markHandled(asset.localIdentifier)
        if let image = await ScreenshotLibrary.image(of: asset) { return .image(image) }
        return .message("Couldn't open the screenshot.")
    }
}

/// Gets a picture the way it was asked for (camera, latest screenshot,
/// Photos, clipboard) and hands it over; used to update an open contact.
struct PictureCapture: ViewModifier {
    @Binding var request: ScreenshotRequest?
    let onImage: (UIImage) -> Void

    @State private var showPicker = false
    @State private var item: PhotosPickerItem?
    @State private var showCamera = false
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, new in
                guard let new else { return }
                request = nil
                Task {
                    switch await PictureSource.fetch(new) {
                    case .image(let image): onImage(image)
                    case .picker: showPicker = true
                    case .camera: showCamera = true
                    case .message(let text): message = text
                    }
                }
            }
            .photosPicker(isPresented: $showPicker, selection: $item, matching: .images)
            .onChange(of: item) { _, picked in
                guard let picked else { return }
                Task {
                    if let data = try? await picked.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        onImage(image)
                    } else {
                        message = "Couldn't open that image."
                    }
                    item = nil
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CardScannerView(mode: .signature,
                                onScan: { image in showCamera = false; onImage(image) },
                                onCancel: { showCamera = false })
                    .ignoresSafeArea()
            }
            .alert("Picture", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
    }
}

/// Gets a screenshot the way it was asked for and opens the contact flow
/// on it (read the signature, draw the card, review, save).
struct ScreenshotContactCapture: ViewModifier {
    @Binding var request: ScreenshotRequest?
    let onSaved: (Contact) -> Void

    @State private var showPicker = false
    @State private var item: PhotosPickerItem?
    @State private var shot: Shot?
    @State private var message: String?

    struct Shot: Identifiable {
        let id = UUID()
        let source: ContactScanFlowView.Source
        init(image: UIImage) { source = .screenshot(image) }
        init(source: ContactScanFlowView.Source) { self.source = source }
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, new in
                guard let new else { return }
                request = nil
                Task { await handle(new) }
            }
            .photosPicker(isPresented: $showPicker, selection: $item, matching: .images)
            .onChange(of: item) { _, picked in
                guard let picked else { return }
                Task {
                    if let data = try? await picked.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        shot = Shot(image: image)
                    } else {
                        message = "Couldn't open that image."
                    }
                    item = nil
                }
            }
            .fullScreenCover(item: $shot) { shot in
                ContactScanFlowView(source: shot.source, onSaved: onSaved)
            }
            .alert("Screenshot", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
    }

    private func handle(_ request: ScreenshotRequest) async {
        switch await PictureSource.fetch(request) {
        case .image(let image): shot = Shot(image: image)
        case .picker: showPicker = true
        // The camera opens inside the contact flow (one cover, not two).
        case .camera: shot = Shot(source: .signatureCamera)
        case .message(let text): message = text
        }
    }
}

extension View {
    /// Set `request` to get a picture (camera, screenshot, Photos, clipboard).
    func pictureCapture(_ request: Binding<ScreenshotRequest?>,
                        onImage: @escaping (UIImage) -> Void) -> some View {
        modifier(PictureCapture(request: request, onImage: onImage))
    }

    /// Set `request` to read a screenshot into a new contact.
    func screenshotContactCapture(_ request: Binding<ScreenshotRequest?>,
                                  onSaved: @escaping (Contact) -> Void) -> some View {
        modifier(ScreenshotContactCapture(request: request, onSaved: onSaved))
    }
}

/// The Contacts entry: a banner for a screenshot just taken, otherwise
/// "Add from a screenshot" with its choices.
struct ScreenshotEntryRow: View {
    /// A screenshot from the last few minutes, offered first.
    let freshScreenshot: Bool
    let onRequest: (ScreenshotRequest) -> Void
    let onDismissFresh: () -> Void

    var body: some View {
        if freshScreenshot {
            HStack(spacing: 12) {
                icon("camera.viewfinder")
                VStack(alignment: .leading, spacing: 2) {
                    Text("You just took a screenshot").font(.subheadline.weight(.semibold))
                    Text("Add the contact in it, e.g. an email signature.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button("Add") { onRequest(.latest) }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.primary)
                Button { onDismissFresh() } label: {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Not now")
            }
        } else {
            Menu {
                Button { onRequest(.camera) } label: { Label("Take a photo of a signature", systemImage: "camera") }
                Button { onRequest(.latest) } label: { Label("Latest screenshot", systemImage: "clock.arrow.circlepath") }
                Button { onRequest(.choose) } label: { Label("Choose from Photos", systemImage: "photo.on.rectangle") }
                if UIPasteboard.general.hasImages {
                    Button { onRequest(.paste) } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                }
            } label: {
                HStack(spacing: 12) {
                    icon("photo.badge.plus")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add from a signature or screenshot").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text("Photograph an email signature, or pick a screenshot")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 38, height: 38)
            .background(Theme.gradientPrimary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
