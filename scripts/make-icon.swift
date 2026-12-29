// Renders the app icon PNGs into the asset catalog.
// Usage: swift scripts/make-icon.swift
import AppKit

let output = URL(filePath: "Peck/Resources/Assets.xcassets/AppIcon.appiconset")

func rgb(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

/// The menu bar ring with two of three tasks done.
func render(pixels: Int) -> Data {
    let cg = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Laid out on a 1024 grid with y pointing down.
    cg.translateBy(x: 0, y: CGFloat(pixels))
    cg.scaleBy(x: CGFloat(pixels) / 1024, y: -CGFloat(pixels) / 1024)

    // Standard macOS icon grid: an 824/1024 rounded rectangle, centered.
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    cg.addPath(CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil))
    cg.setFillColor(rgb(0x1F2126))
    cg.fillPath()

    let slice = CGFloat.pi * 2 / 3
    let gap = CGFloat.pi * 26 / 180
    cg.setLineWidth(84)
    for index in 0..<3 {
        let start = -CGFloat.pi / 2 + gap / 2 + CGFloat(index) * slice
        // With y pointing down, increasing angles run clockwise on screen.
        cg.addArc(center: CGPoint(x: 512, y: 512), radius: 250, startAngle: start, endAngle: start + slice - gap, clockwise: false)
        cg.setStrokeColor(rgb(index < 2 ? 0xFFFFFF : 0x4A4D55))
        cg.strokePath()
    }
    return NSBitmapImageRep(cgImage: cg.makeImage()!).representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)@\(scale)x.png"
        try render(pixels: points * scale).write(to: output.appending(path: name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: output.appending(path: "Contents.json"))

// The README's copy.
try FileManager.default.createDirectory(at: URL(filePath: "docs"), withIntermediateDirectories: true)
try render(pixels: 256).write(to: URL(filePath: "docs/icon.png"))
print("Wrote the icons")
