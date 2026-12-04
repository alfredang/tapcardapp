import SwiftUI

/// The scanned business card at the top of a contact: tap for full screen.
struct CardPhotoHeader: View {
    let image: UIImage
    @State private var showFull = false

    var body: some View {
        Button { showFull = true } label: {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 220)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Business card photo")
        .accessibilityHint("Shows the card full screen")
        .fullScreenCover(isPresented: $showFull) {
            CardPhotoViewer(image: image)
        }
    }
}

/// Full-screen card photo with pinch to zoom; double-tap toggles 2×.
struct CardPhotoViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale * pinch)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(16)
                .gesture(
                    MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded { value in scale = min(max(scale * value.magnification, 1), 4) }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(duration: 0.3)) { scale = scale > 1 ? 1 : 2 }
                }
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .accessibilityLabel("Close")
            .padding(20)
        }
        .statusBarHidden()
    }
}

/// Small card photo for a contact row; nothing when the contact has none.
struct CardPhotoThumbnail: View {
    @Environment(AccountStore.self) private var account
    let contactID: String
    /// The contact's `cardImageAt` ("" = none known).
    var imageAt: String = ""
    /// Bump to reload after the photo changes.
    var version: Int = 0
    @State private var thumbnail: UIImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                    .accessibilityHidden(true)
            }
        }
        .task(id: "\(contactID)#\(imageAt)#\(version)") {
            guard let full = await CardImageStore.shared.image(for: contactID, version: imageAt,
                                                                token: account.token) else {
                thumbnail = nil
                return
            }
            thumbnail = await full.byPreparingThumbnail(ofSize: CGSize(width: 192, height: 120)) ?? full
        }
    }
}
