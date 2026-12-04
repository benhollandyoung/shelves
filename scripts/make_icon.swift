// Draws the YT Client app icon and writes Resources/AppIcon.icns.
// Run from the project root:  swift scripts/make_icon.swift
import Foundation
import CoreGraphics
import ImageIO

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

/// Draws the icon on a 1024-unit canvas, scaled into `size` pixels.
func drawIcon(in ctx: CGContext, size: CGFloat) {
    ctx.saveGState()
    ctx.scaleBy(x: size / 1024, y: size / 1024)

    // Rounded-square body, in the app's accent indigo.
    let body = CGRect(x: 40, y: 40, width: 944, height: 944)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 215, cornerHeight: 215, transform: nil)
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [rgb(0x4F62E0), rgb(0x3B4CCA), rgb(0x1E2870)] as CFArray,
                              locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 984), end: CGPoint(x: 512, y: 40), options: [])
    // A soft light from the top left, like a reading lamp.
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [rgb(0xFFFFFF, 0.22), rgb(0xFFFFFF, 0)] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 270, y: 800), startRadius: 0,
                           endCenter: CGPoint(x: 270, y: 800), endRadius: 620, options: [])
    ctx.restoreGState()

    // The shelf: a paper-coloured plank with a soft shadow.
    let shelfTop: CGFloat = 318
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 26, color: rgb(0x0B1140, 0.45))
    let plank = CGPath(roundedRect: CGRect(x: 170, y: shelfTop - 44, width: 684, height: 44),
                       cornerWidth: 16, cornerHeight: 16, transform: nil)
    ctx.addPath(plank)
    ctx.setFillColor(rgb(0xF4EFE6))
    ctx.fillPath()
    ctx.restoreGState()

    // Four book spines standing on the plank. The tallest carries a play button.
    struct Spine { let x: CGFloat; let height: CGFloat; let color: UInt32 }
    let spines = [
        Spine(x: 262, height: 430, color: 0xE0A526), // amber
        Spine(x: 384, height: 528, color: 0xD9577A), // rose, tallest
        Spine(x: 506, height: 470, color: 0x2A9D8F), // teal
        Spine(x: 628, height: 386, color: 0xF4EFE6), // paper
    ]
    let width: CGFloat = 104
    for spine in spines {
        let rect = CGRect(x: spine.x, y: shelfTop, width: width, height: spine.height)
        let path = CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: rgb(0x0B1140, 0.28))
        ctx.addPath(path)
        ctx.setFillColor(rgb(spine.color))
        ctx.fillPath()
        ctx.restoreGState()

        // Hinge band on the left edge, then two binding bands near the top.
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.setFillColor(rgb(0x000000, 0.10))
        ctx.fill(CGRect(x: spine.x, y: shelfTop, width: 11, height: spine.height))
        ctx.setFillColor(rgb(0x000000, 0.13))
        ctx.fill(CGRect(x: spine.x, y: shelfTop + spine.height - 58, width: width, height: 14))
        ctx.fill(CGRect(x: spine.x, y: shelfTop + spine.height - 96, width: width, height: 8))
        ctx.restoreGState()
    }

    // Play button on the tallest spine: a white rounded triangle.
    let tall = spines[1]
    let cx = tall.x + width / 2 + 4
    let cy = shelfTop + tall.height / 2 + 20
    let s: CGFloat = 74
    let play = CGMutablePath()
    play.move(to: CGPoint(x: cx - s * 0.42, y: cy + s * 0.62))
    play.addLine(to: CGPoint(x: cx + s * 0.62, y: cy))
    play.addLine(to: CGPoint(x: cx - s * 0.42, y: cy - s * 0.62))
    play.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: rgb(0x0B1140, 0.3))
    ctx.setStrokeColor(rgb(0xFFFFFF))
    ctx.setFillColor(rgb(0xFFFFFF))
    ctx.setLineWidth(18)
    ctx.setLineJoin(.round)
    ctx.addPath(play)
    ctx.drawPath(using: .fillStroke)
    ctx.restoreGState()

    ctx.restoreGState()
}

func writePNG(size: Int, to url: URL) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    drawIcon(in: ctx, size: CGFloat(size))
    let image = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: "build/AppIcon.iconset", isDirectory: true)
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)

let entries: [(name: String, px: Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for entry in entries {
    writePNG(size: entry.px, to: iconset.appendingPathComponent("\(entry.name).png"))
}
try! fm.createDirectory(at: URL(fileURLWithPath: "Resources"), withIntermediateDirectories: true)
let icns = Process()
icns.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
icns.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try! icns.run()
icns.waitUntilExit()
print(icns.terminationStatus == 0 ? "wrote Resources/AppIcon.icns" : "iconutil failed")
