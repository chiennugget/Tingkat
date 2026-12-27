// Draws the app icon (light, dark, tinted) from scripts/icon.svg, plus the copy
// shown on the first screen. Usage, from ios/: swift scripts/make_icon.swift
import AppKit

let assets = "Caltrack/Resources/Assets.xcassets"
guard let source = try? String(contentsOfFile: "scripts/icon.svg", encoding: .utf8) else {
    fatalError("scripts/icon.svg not found. Run this from the ios folder.")
}

func bitmap(_ side: Int, gray: Bool) -> CGContext {
    // No alpha channel: iOS rejects icons that have one.
    CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: gray ? CGColorSpace.genericGrayGamma2_2 : CGColorSpace.sRGB)!,
              bitmapInfo: gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue)!
}

func draw(_ path: String, back: String, art: String, side: Int = 1024, gray: Bool = false) {
    let svg = source.replacingOccurrences(of: "#31714C", with: back).replacingOccurrences(of: "#FFECB1", with: art)
    let full = CGRect(x: 0, y: 0, width: side, height: side)
    let color = bitmap(side, gray: false)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: color, flipped: false)
    color.interpolationQuality = .high
    NSImage(data: Data(svg.utf8))!.draw(in: full)
    var picture = color.makeImage()!
    if gray {
        // SVGs draw black straight into a grey bitmap, so convert the finished picture.
        let context = bitmap(side, gray: true)
        context.draw(picture, in: full)
        picture = context.makeImage()!
    }
    let png = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: "\(assets)/\(path).png"))
}

draw("AppIcon.appiconset/icon-1024", back: "#31714C", art: "#FFECB1")
draw("AppIcon.appiconset/icon-1024-dark", back: "#0F2118", art: "#EFDCA2")
draw("AppIcon.appiconset/icon-1024-tinted", back: "#141414", art: "#E6E6E6", gray: true)
draw("AppMark.imageset/mark", back: "#31714C", art: "#FFECB1", side: 384)
draw("AppMark.imageset/mark-dark", back: "#0F2118", art: "#EFDCA2", side: 384)
