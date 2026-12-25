// Draws the app icon into the asset catalog: a drive with a gauge showing space in use.
// Usage, from the project root: swift generate_icon.swift

import AppKit

let outputDir = "MacStorageCleanupApp/Assets.xcassets/AppIcon.appiconset"

func color(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1
    )
}

let blue = color(0x2456E6), pale = color(0xB4C7F9), white = color(0xFFFFFF)

func draw(in context: CGContext, pixels: Int) {
    func fill(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat, _ fillColor: CGColor) {
        context.addPath(CGPath(
            roundedRect: CGRect(x: x, y: y, width: width, height: height),
            cornerWidth: radius, cornerHeight: radius, transform: nil
        ))
        context.setFillColor(fillColor)
        context.fillPath()
    }

    // Coordinates below are on a 1024 grid with the origin at the top left.
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: CGFloat(pixels) / 1024, y: -CGFloat(pixels) / 1024)

    fill(100, 100, 824, 824, 186, blue)

    let lid = CGMutablePath()
    lid.move(to: CGPoint(x: 352, y: 300))
    lid.addLine(to: CGPoint(x: 672, y: 300))
    lid.addCurve(to: CGPoint(x: 716, y: 332), control1: CGPoint(x: 694, y: 300), control2: CGPoint(x: 710, y: 312))
    lid.addLine(to: CGPoint(x: 770, y: 520))
    lid.addLine(to: CGPoint(x: 254, y: 520))
    lid.addLine(to: CGPoint(x: 308, y: 332))
    lid.addCurve(to: CGPoint(x: 352, y: 300), control1: CGPoint(x: 314, y: 312), control2: CGPoint(x: 330, y: 300))
    context.addPath(lid)
    context.setFillColor(pale)
    context.fillPath()

    fill(236, 500, 552, 224, 52, white)

    // Five segments blur into one at small sizes, so those get a single bar.
    if pixels <= 32 {
        fill(304, 572, 416, 80, 20, pale)
        fill(304, 572, 230, 80, 20, blue)
    } else {
        for (index, x) in [316, 400, 484, 568, 652].enumerated() {
            fill(CGFloat(x), 560, 48, 104, 16, index < 3 ? blue : pale)
        }
    }
}

for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    draw(in: context, pixels: pixels)
    let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    let filename = "\(outputDir)/icon_\(pixels)x\(pixels).png"
    try! data.write(to: URL(fileURLWithPath: filename))
    print("Generated: \(filename)")
}
