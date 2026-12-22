import XCTest
import UIKit
@testable import Tapcard

/// The crop frame on the photo-confirm screen and the image edits it drives.
final class PhotoCropTests: XCTestCase {
    private typealias Crop = PhotoCropView

    func testCornerDragShrinksAndStaysInside() {
        let r = Crop.adjusted(.unit, handle: .topLeft, dx: 0.2, dy: 0.3, minWidth: 0.1, minHeight: 0.1)
        XCTAssertEqual(r.minX, 0.2, accuracy: 1e-9)
        XCTAssertEqual(r.minY, 0.3, accuracy: 1e-9)
        XCTAssertEqual(r.maxX, 1, accuracy: 1e-9)
        XCTAssertEqual(r.maxY, 1, accuracy: 1e-9)

        // Dragged past the photo's edge: clamped.
        let out = Crop.adjusted(r, handle: .topLeft, dx: -5, dy: -5, minWidth: 0.1, minHeight: 0.1)
        XCTAssertEqual(out, .unit)

        // Dragged past the opposite edge: kept at the minimum size.
        let tiny = Crop.adjusted(.unit, handle: .bottomRight, dx: -5, dy: -5, minWidth: 0.1, minHeight: 0.2)
        XCTAssertEqual(tiny.width, 0.1, accuracy: 1e-9)
        XCTAssertEqual(tiny.height, 0.2, accuracy: 1e-9)
    }

    func testEdgeHandleMovesOneSideOnly() {
        let r = Crop.adjusted(.unit, handle: .top, dx: 0.4, dy: 0.25, minWidth: 0.1, minHeight: 0.1)
        XCTAssertEqual(r, CGRect(x: 0, y: 0.25, width: 1, height: 0.75))
    }

    func testMovingTheFrameKeepsItsSize() {
        let start = CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.4)
        let moved = Crop.adjusted(start, handle: nil, dx: 0.9, dy: -0.9, minWidth: 0.1, minHeight: 0.1)
        XCTAssertEqual(moved.size, start.size)
        XCTAssertEqual(moved.maxX, 1, accuracy: 1e-9)
        XCTAssertEqual(moved.minY, 0, accuracy: 1e-9)
    }

    func testFittedRectCentresTheImage() {
        let r = Crop.fittedRect(for: CGSize(width: 300, height: 400), in: CGSize(width: 600, height: 600))
        XCTAssertEqual(r, CGRect(x: 75, y: 0, width: 450, height: 600))
    }

    func testCropTakesThePixelsInTheFrame() {
        // Left half red, right half blue.
        let image = render(CGSize(width: 200, height: 100), scale: 3) { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            UIColor.blue.setFill(); ctx.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        }
        let right = image.cropped(toUnit: CGRect(x: 0.5, y: 0.25, width: 0.5, height: 0.5))
        XCTAssertEqual(right.cgImage?.width, 300)    // 600 px wide at 3x → half
        XCTAssertEqual(right.cgImage?.height, 150)
        XCTAssertEqual(right.scale, 1)
        XCTAssertEqual(color(of: right, x: 10, y: 10), .blue)

        XCTAssertTrue(image.cropped(toUnit: .unit) === image, "the whole frame is no crop")
    }

    func testRotateIsAQuarterTurnCounterclockwise() {
        // Top half red, bottom half blue: a counter-clockwise turn puts red on the left.
        let image = render(CGSize(width: 100, height: 60), scale: 1) { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 30))
            UIColor.blue.setFill(); ctx.fill(CGRect(x: 0, y: 30, width: 100, height: 30))
        }
        let turned = image.rotatedCounterclockwise()
        XCTAssertEqual(turned.cgImage?.width, 60)
        XCTAssertEqual(turned.cgImage?.height, 100)
        XCTAssertEqual(color(of: turned, x: 5, y: 50), .red)
        XCTAssertEqual(color(of: turned, x: 55, y: 50), .blue)
    }

    func testNormalizedUpUsesThePhotosOwnPixels() {
        let image = render(CGSize(width: 40, height: 20), scale: 3) { _ in }
        let up = UIImage(cgImage: image.cgImage!, scale: 1, orientation: .right).normalizedUp()
        XCTAssertEqual(up.cgImage?.width, 60)       // turned, not upscaled to the screen's 3x
        XCTAssertEqual(up.cgImage?.height, 120)
    }

    // ─── Helpers ────────────────────────────────────────────────────────────

    private enum Tone { case red, blue, other }

    private func render(_ size: CGSize, scale: CGFloat,
                        draw: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image(actions: draw)
    }

    private func color(of image: UIImage, x: Int, y: Int) -> Tone {
        guard let cg = image.cgImage else { return .other }
        var pixel = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: -x, y: y - cg.height + 1, width: cg.width, height: cg.height))
        let (r, b) = (pixel[0], pixel[2])
        if r > 200 && b < 60 { return .red }
        if b > 200 && r < 60 { return .blue }
        return .other
    }
}
