import AppKit
import ImageIO
import UniformTypeIdentifiers

// Renders the LahLah Card icon in the LahLah family style (same paper, white disc and ember ring
// as LahLah PDF, Voice and Video), with a business card in the centre.
//
// Usage (from the repo root): swift scripts/icon/make_icon.swift [android repo] [website repo]
// Writes the iPhone/iPad icon, then the Android, Play Store and website icons when those repos exist.

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}
let ink = color(0.11, 0.106, 0.098)
let ember = color(0.91, 0.455, 0.231)
let white = color(1, 1, 1)

enum Style {
    case square      // opaque, full bleed: App Store, Play Store, website
    case layer       // no paper, inside Android's adaptive-icon safe area
    case monochrome  // the layer as one colour, for Android's themed icons
}

/// App Store icons must have no alpha channel; favicon.ico must have one (Next.js rejects RGB).
func render(size: Int, style: Style, alphaChannel: Bool = false) -> CGImage {
    let alpha: CGImageAlphaInfo = style == .square && !alphaChannel ? .noneSkipLast : .premultipliedLast
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: alpha.rawValue)!
    // Everything is drawn on a 1024 grid, origin at the bottom left.
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    if style == .square {
        let paper = CGGradient(colorsSpace: space,
                               colors: [color(0.985, 0.978, 0.958), color(0.925, 0.912, 0.878)] as CFArray,
                               locations: [0, 1])!
        context.drawLinearGradient(paper, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
    } else {
        context.translateBy(x: 512, y: 512)
        context.scaleBy(x: 0.74, y: 0.74)
        context.translateBy(x: -512, y: -512)
    }

    let mono = style == .monochrome
    let accent = mono ? ink : ember
    let centre = CGPoint(x: 512, y: 512)
    let radius: CGFloat = 390

    // The white disc with a soft shadow, then the ember ring.
    if !mono {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -14 * CGFloat(size) / 1024),
                          blur: 40 * CGFloat(size) / 1024, color: color(0, 0, 0, 0.2))
        context.setFillColor(white)
        context.addArc(center: centre, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        context.fillPath()
        context.restoreGState()
    }
    context.setStrokeColor(accent)
    context.setLineWidth(52)
    context.addArc(center: centre, radius: radius - 26, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()

    // The business card: an ink outline, centred in the disc.
    let card = CGRect(x: 266, y: 352, width: 492, height: 320)
    context.setStrokeColor(ink)
    context.setLineWidth(34)
    context.addPath(CGPath(roundedRect: card, cornerWidth: 56, cornerHeight: 56, transform: nil))
    context.strokePath()

    // The person on the card: head and shoulders.
    let personX: CGFloat = 393
    context.setFillColor(accent)
    context.addArc(center: CGPoint(x: personX, y: 566), radius: 43, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.fillPath()
    let shoulders = CGMutablePath()
    shoulders.move(to: CGPoint(x: personX - 70, y: 436))
    shoulders.addArc(center: CGPoint(x: personX, y: 436), radius: 70, startAngle: .pi, endAngle: 0, clockwise: true)
    shoulders.closeSubpath()
    context.addPath(shoulders)
    context.fillPath()

    // Name, title and contact lines.
    context.setFillColor(ink)
    for bar in [CGRect(x: 506, y: 562, width: 190, height: 36),
                CGRect(x: 506, y: 496, width: 136, height: 32),
                CGRect(x: 506, y: 432, width: 168, height: 32)] {
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 14, cornerHeight: 14, transform: nil))
        context.fillPath()
    }
    return context.makeImage()!
}

func png(_ image: CGImage) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

func write(_ data: Data, to path: String) {
    let url = URL(fileURLWithPath: path)
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! data.write(to: url)
    print("Wrote \(path)")
}

/// A .ico holding one PNG (every current browser reads this).
func ico(_ image: CGImage) -> Data {
    let body = png(image)
    var data = Data([0, 0, 1, 0, 1, 0, UInt8(image.width), UInt8(image.height), 0, 0, 1, 0, 32, 0])
    withUnsafeBytes(of: UInt32(body.count).littleEndian) { data.append(contentsOf: $0) }
    withUnsafeBytes(of: UInt32(22).littleEndian) { data.append(contentsOf: $0) }
    return data + body
}

// iOS rounds the icon itself, so it is an opaque square.
write(png(render(size: 1024, style: .square)), to: "Tapcard/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")

let arguments = CommandLine.arguments.dropFirst()
let android = arguments.first ?? "../../Android/lahlahcardapp"
if FileManager.default.fileExists(atPath: android) {
    let drawable = "\(android)/app/src/main/res/drawable-nodpi"
    write(png(render(size: 432, style: .layer)), to: "\(drawable)/ic_launcher_foreground.png")
    write(png(render(size: 432, style: .monochrome)), to: "\(drawable)/ic_launcher_monochrome.png")
    write(png(render(size: 512, style: .square)), to: "\(android)/store/assets/icon-512.png")
}
let website = arguments.dropFirst().first ?? "../../../lahlahcard"
if FileManager.default.fileExists(atPath: website) {
    write(png(render(size: 256, style: .square)), to: "\(website)/public/brand-icon.png")
    write(png(render(size: 64, style: .square)), to: "\(website)/src/app/icon.png")
    write(png(render(size: 512, style: .square)), to: "\(website)/src/app/apple-icon.png")
    write(ico(render(size: 32, style: .square, alphaChannel: true)), to: "\(website)/src/app/favicon.ico")
}
