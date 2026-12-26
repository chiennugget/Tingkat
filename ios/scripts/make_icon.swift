// Draws the three app icons (light, dark, tinted) from the mascot SVG.
// Usage, from ios/: swift scripts/make_icon.swift
import AppKit

let assets = "Caltrack/Resources/Assets.xcassets"
guard let mascot = NSImage(contentsOfFile: "\(assets)/Mascot.imageset/mascot-happy.svg") else {
    fatalError("Mascot not found. Run this from the ios folder.")
}

func draw(_ name: String, top: NSColor, bottom: NSColor, gray: Bool = false) {
    let side = 1024
    let space = CGColorSpace(name: gray ? CGColorSpace.genericGrayGamma2_2 : CGColorSpace.sRGB)!
    // No alpha channel: iOS rejects icons that have one.
    let info = gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                            bytesPerRow: 0, space: space, bitmapInfo: info)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    context.interpolationQuality = .high
    let full = NSRect(x: 0, y: 0, width: side, height: side)
    NSGradient(starting: top, ending: bottom)!.draw(in: full, angle: -90)
    let width = 780.0
    let height = width * mascot.size.height / mascot.size.width
    mascot.draw(in: NSRect(x: (1024 - width) / 2, y: (1024 - height) / 2, width: width, height: height))
    let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: "\(assets)/AppIcon.appiconset/\(name).png"))
}

func rgb(_ hex: Int) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
            blue: Double(hex & 255) / 255, alpha: 1)
}

draw("icon-1024", top: rgb(0xEFF6DF), bottom: rgb(0xBFDB9C))
draw("icon-1024-dark", top: rgb(0x2C3B20), bottom: rgb(0x141A0F))
draw("icon-1024-tinted", top: rgb(0x262626), bottom: rgb(0x0E0E0E), gray: true)
