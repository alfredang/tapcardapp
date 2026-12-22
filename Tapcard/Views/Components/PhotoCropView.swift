import SwiftUI
import UIKit

/// A crop frame over a photo: drag a corner or an edge to shrink it to the
/// part you want read (e.g. just the contact details of a page), or drag
/// inside it to move it. The photo is not changed here: the owner applies
/// `crop` with `UIImage.cropped(toUnit:)`.
struct PhotoCropView: View {
    let image: UIImage
    /// The kept part, in unit coordinates of `image` (0…1, top-left origin).
    @Binding var crop: CGRect

    /// The crop when the current drag began.
    @State private var dragStart: CGRect?

    private static let space = "PhotoCropView"

    /// Smallest crop side, in points on screen.
    private static let minSide: CGFloat = 48

    var body: some View {
        GeometryReader { geo in
            let fitted = Self.fittedRect(for: image.size, in: geo.size)
            let box = CGRect(x: fitted.minX + crop.minX * fitted.width,
                             y: fitted.minY + crop.minY * fitted.height,
                             width: crop.width * fitted.width,
                             height: crop.height * fitted.height)

            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .accessibilityHidden(true)
                    .frame(width: fitted.width, height: fitted.height)
                    .offset(x: fitted.minX, y: fitted.minY)

                // Dim what will be cut away.
                Path { path in
                    path.addRect(fitted)
                    path.addRect(box)
                }
                .fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                // The frame itself: drag inside it to move it.
                Rectangle()
                    .stroke(.white, lineWidth: 2)
                    .background(thirds)
                    .contentShape(Rectangle())
                    .frame(width: box.width, height: box.height)
                    .offset(x: box.minX, y: box.minY)
                    .gesture(drag(nil, fitted: fitted))

                ForEach(Handle.allCases, id: \.self) { handle in
                    handleView(handle)
                        .accessibilityIdentifier("crop.\(handle)")
                        .gesture(drag(handle, fitted: fitted))
                        .position(handle.point(in: box))
                }
            }
            .coordinateSpace(.named(Self.space))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("photoCrop")
    }

    /// Rule-of-thirds lines, to help line up the text.
    private var thirds: some View {
        GeometryReader { g in
            Path { p in
                for i in 1...2 {
                    let x = g.size.width * CGFloat(i) / 3
                    let y = g.size.height * CGFloat(i) / 3
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: g.size.height))
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y))
                }
            }
            .stroke(.white.opacity(0.35), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }

    private func handleView(_ handle: Handle) -> some View {
        Group {
            if handle.isCorner {
                Circle().fill(.white).frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.4), radius: 2)
            } else {
                Capsule().fill(.white)
                    .frame(width: handle.isVertical ? 6 : 26, height: handle.isVertical ? 26 : 6)
                    .shadow(color: .black.opacity(0.4), radius: 2)
            }
        }
        .frame(width: 44, height: 44)   // finger-sized hit area
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Crop \(handle.isCorner ? "corner" : "edge")")
    }

    /// A drag on `handle`, or on the whole frame when nil.
    private func drag(_ handle: Handle?, fitted: CGRect) -> some Gesture {
        // Measured in the fixed space: the handle moves while it's dragged.
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let start = dragStart ?? crop
                if dragStart == nil { dragStart = crop }
                guard fitted.width > 0, fitted.height > 0 else { return }
                crop = Self.adjusted(start, handle: handle,
                                     dx: value.translation.width / fitted.width,
                                     dy: value.translation.height / fitted.height,
                                     minWidth: min(1, Self.minSide / fitted.width),
                                     minHeight: min(1, Self.minSide / fitted.height))
            }
            .onEnded { _ in dragStart = nil }
    }

    // ─── Geometry ───────────────────────────────────────────────────────────

    enum Handle: CaseIterable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

        var movesLeft: Bool { self == .topLeft || self == .left || self == .bottomLeft }
        var movesRight: Bool { self == .topRight || self == .right || self == .bottomRight }
        var movesTop: Bool { self == .topLeft || self == .top || self == .topRight }
        var movesBottom: Bool { self == .bottomLeft || self == .bottom || self == .bottomRight }
        var isCorner: Bool { (movesLeft || movesRight) && (movesTop || movesBottom) }
        /// A left or right edge handle.
        var isVertical: Bool { self == .left || self == .right }

        func point(in r: CGRect) -> CGPoint {
            CGPoint(x: movesLeft ? r.minX : movesRight ? r.maxX : r.midX,
                    y: movesTop ? r.minY : movesBottom ? r.maxY : r.midY)
        }
    }

    /// `rect` (unit space) after dragging `handle` by (dx, dy); nil moves the
    /// whole frame. Stays inside the photo and no smaller than the minimum.
    static func adjusted(_ rect: CGRect, handle: Handle?, dx: CGFloat, dy: CGFloat,
                         minWidth: CGFloat, minHeight: CGFloat) -> CGRect {
        guard let handle else {
            let x = min(max(0, rect.minX + dx), 1 - rect.width)
            let y = min(max(0, rect.minY + dy), 1 - rect.height)
            return CGRect(x: x, y: y, width: rect.width, height: rect.height)
        }
        var minX = rect.minX, minY = rect.minY, maxX = rect.maxX, maxY = rect.maxY
        if handle.movesLeft { minX = min(max(0, minX + dx), maxX - minWidth) }
        if handle.movesRight { maxX = max(min(1, maxX + dx), minX + minWidth) }
        if handle.movesTop { minY = min(max(0, minY + dy), maxY - minHeight) }
        if handle.movesBottom { maxY = max(min(1, maxY + dy), minY + minHeight) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Where an image of `imageSize` sits when fitted (aspect-fit, centred) in `container`.
    static func fittedRect(for imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (container.width - size.width) / 2,
                      y: (container.height - size.height) / 2,
                      width: size.width, height: size.height)
    }
}

extension CGRect {
    /// The whole photo, in unit coordinates.
    static let unit = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// Covers (almost) all of the photo: nothing worth cropping.
    var isWholeUnit: Bool {
        minX < 0.005 && minY < 0.005 && maxX > 0.995 && maxY > 0.995
    }
}

extension UIImage {
    /// The same picture as an upright (`.up`) bitmap at scale 1, so pixel
    /// coordinates match what is shown.
    func normalizedUp() -> UIImage {
        if imageOrientation == .up, scale == 1, cgImage != nil { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: pixels, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: pixels))
        }
    }

    /// The part of the picture inside `unit` (0…1, top-left origin).
    func cropped(toUnit unit: CGRect) -> UIImage {
        guard !unit.isWholeUnit else { return self }
        let upright = normalizedUp()
        guard let cg = upright.cgImage else { return self }
        let bounds = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
        let pixels = CGRect(x: unit.minX * bounds.width, y: unit.minY * bounds.height,
                            width: unit.width * bounds.width, height: unit.height * bounds.height)
            .integral.intersection(bounds)
        guard !pixels.isEmpty, let part = cg.cropping(to: pixels) else { return self }
        return UIImage(cgImage: part, scale: 1, orientation: .up)
    }

    /// Turned a quarter turn counter-clockwise: a photo taken with the phone
    /// held sideways (text running down the photo) comes upright in one turn.
    func rotatedCounterclockwise() -> UIImage {
        guard let cg = normalizedUp().cgImage else { return self }
        // `.left` shows the bitmap turned 90° counter-clockwise; normalizing bakes it in.
        return UIImage(cgImage: cg, scale: 1, orientation: .left).normalizedUp()
    }
}
