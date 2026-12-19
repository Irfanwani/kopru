#!/usr/bin/env swift
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Renders the Köprü app icon at every size macOS asks for.
// Usage: swift scripts/make_icon.swift <AppIcon.appiconset directory>

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255
    let g = CGFloat((hex >> 8) & 0xFF) / 255
    let b = CGFloat(hex & 0xFF) / 255
    return CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, alpha])!
}

func linearGradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: locations)!
}

func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func fillLinear(_ ctx: CGContext, path: CGPath, colors: [CGColor], locations: [CGFloat] = [0, 1], start: CGPoint, end: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(linearGradient(colors, locations), start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

func fillRadialGlow(_ ctx: CGContext, center: CGPoint, radius: CGFloat, hex: UInt32, alpha: CGFloat) {
    ctx.saveGState()
    let gradient = linearGradient([color(hex, alpha), color(hex, 0)], [0, 1])
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    ctx.restoreGState()
}

func drawArrow(_ ctx: CGContext, from: CGPoint, to: CGPoint, headBase: CGPoint? = nil, headTip: CGPoint? = nil, headTop: CGPoint? = nil, headBottom: CGPoint? = nil, gradientStart: CGPoint, gradientEnd: CGPoint) {
    let path = CGMutablePath()
    path.move(to: from)
    path.addLine(to: to)
    if let headBase, let headTip, let headTop, let headBottom {
        _ = headBase
        path.move(to: headTop)
        path.addLine(to: headTip)
        path.addLine(to: headBottom)
    }
    ctx.saveGState()
    ctx.setLineWidth(21)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(path)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(
        linearGradient([color(0x72EEDF), color(0xFFFFFF), color(0xFF8F7F)], [0, 0.5, 1]),
        start: gradientStart, end: gradientEnd,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()
}

func drawIcon(in ctx: CGContext, size: CGFloat) {
    let scale = size / 1024.0
    ctx.saveGState()
    ctx.scaleBy(x: scale, y: scale)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Flip to a top-left origin so the layout below reads like a design file.
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)

    // macOS icon grid: 824 pt rounded square centered on a 1024 canvas.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = roundedRect(tile, 186)

    // Drop shadow beneath the tile.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 34, color: color(0x000000, 0.45))
    ctx.addPath(tilePath)
    ctx.setFillColor(color(0x0A1424))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Base gradient.
    fillLinear(
        ctx, path: tilePath,
        colors: [color(0x12233A), color(0x0A1526), color(0x060D18)],
        locations: [0, 0.55, 1],
        start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924)
    )
    // Ambient glows.
    fillRadialGlow(ctx, center: CGPoint(x: 250, y: 250), radius: 470, hex: 0x2FD9CF, alpha: 0.42)
    fillRadialGlow(ctx, center: CGPoint(x: 790, y: 790), radius: 480, hex: 0xF2555D, alpha: 0.40)
    fillRadialGlow(ctx, center: CGPoint(x: 860, y: 180), radius: 300, hex: 0x3B82F6, alpha: 0.20)

    // Faint bridge rings for depth.
    ctx.setLineWidth(2.5)
    ctx.setStrokeColor(color(0xFFFFFF, 0.055))
    for radius in [330.0, 410.0] {
        ctx.strokeEllipse(in: CGRect(x: 512 - radius, y: 512 - radius, width: radius * 2, height: radius * 2))
    }

    // Rim highlight.
    ctx.addPath(tilePath)
    ctx.setStrokeColor(color(0xFFFFFF, 0.14))
    ctx.setLineWidth(3)
    ctx.strokePath()

    // --- Teal bubble (top-left) ---
    let tealRect = CGRect(x: 118, y: 322, width: 316, height: 238)
    let tealRectPath = roundedRect(tealRect, 86)
    let tealTail = CGMutablePath()
    tealTail.move(to: CGPoint(x: 178, y: 520))
    tealTail.addQuadCurve(to: CGPoint(x: 136, y: 668), control: CGPoint(x: 150, y: 588))
    tealTail.addQuadCurve(to: CGPoint(x: 292, y: 548), control: CGPoint(x: 196, y: 626))
    tealTail.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 16), blur: 28, color: color(0x000000, 0.42))
    ctx.addPath(tealTail)
    ctx.addPath(tealRectPath)
    ctx.setFillColor(color(0x3FC7E4))
    ctx.fillPath()
    ctx.restoreGState()

    let tealColors = [color(0x8BF6E8), color(0x45C9EE), color(0x259FE0)]
    let tealStart = CGPoint(x: 140, y: 320)
    let tealEnd = CGPoint(x: 430, y: 580)
    fillLinear(ctx, path: tealTail, colors: tealColors, locations: [0, 0.55, 1], start: tealStart, end: tealEnd)
    fillLinear(ctx, path: tealRectPath, colors: tealColors, locations: [0, 0.55, 1], start: tealStart, end: tealEnd)
    // Soft top sheen.
    ctx.saveGState()
    ctx.addPath(tealRectPath)
    ctx.clip()
    ctx.addEllipse(in: CGRect(x: 110, y: 250, width: 340, height: 170))
    ctx.setFillColor(color(0xFFFFFF, 0.16))
    ctx.fillPath()
    ctx.restoreGState()

    // Typing dots in the teal bubble.
    for x in [222.0, 276.0, 330.0] {
        ctx.setFillColor(color(0x061524, 0.9))
        ctx.fillEllipse(in: CGRect(x: x - 23, y: 443 - 23, width: 46, height: 46))
    }

    // --- Coral bubble (bottom-right) ---
    let coralRect = CGRect(x: 590, y: 470, width: 316, height: 238)
    let coralPath = CGMutablePath()
    coralPath.addPath(roundedRect(coralRect, 86))
    coralPath.move(to: CGPoint(x: 838, y: 696))
    coralPath.addQuadCurve(to: CGPoint(x: 890, y: 816), control: CGPoint(x: 868, y: 744))
    coralPath.addQuadCurve(to: CGPoint(x: 748, y: 714), control: CGPoint(x: 838, y: 780))
    coralPath.closeSubpath()

    // Dark cut-out so the bubbles separate cleanly where they meet.
    ctx.saveGState()
    ctx.addPath(coralPath)
    ctx.setStrokeColor(color(0x081220, 0.9))
    ctx.setLineWidth(26)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 16), blur: 28, color: color(0x000000, 0.42))
    ctx.addPath(coralPath)
    ctx.setFillColor(color(0xF86A6C))
    ctx.fillPath()
    ctx.restoreGState()

    fillLinear(
        ctx, path: coralPath,
        colors: [color(0xFFB4A3), color(0xFF7F72), color(0xEF4B59)],
        locations: [0, 0.5, 1],
        start: CGPoint(x: 610, y: 468), end: CGPoint(x: 900, y: 730)
    )
    ctx.saveGState()
    ctx.addPath(coralPath)
    ctx.clip()
    ctx.addEllipse(in: CGRect(x: 580, y: 400, width: 340, height: 170))
    ctx.setFillColor(color(0xFFFFFF, 0.16))
    ctx.fillPath()
    ctx.restoreGState()

    for x in [694.0, 748.0, 802.0] {
        ctx.setFillColor(color(0x1F0A10, 0.86))
        ctx.fillEllipse(in: CGRect(x: x - 23, y: 589 - 23, width: 46, height: 46))
    }

    // --- Exchange arrows bridging the two bubbles ---
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 26, color: color(0xFFFFFF, 0.38))

    // Top arrow: left → right.
    drawArrow(
        ctx,
        from: CGPoint(x: 446, y: 474), to: CGPoint(x: 578, y: 474),
        headBase: CGPoint(x: 556, y: 474), headTip: CGPoint(x: 582, y: 474),
        headTop: CGPoint(x: 554, y: 448), headBottom: CGPoint(x: 554, y: 500),
        gradientStart: CGPoint(x: 430, y: 474), gradientEnd: CGPoint(x: 594, y: 474)
    )
    // Bottom arrow: right → left.
    drawArrow(
        ctx,
        from: CGPoint(x: 578, y: 550), to: CGPoint(x: 446, y: 550),
        headBase: CGPoint(x: 468, y: 550), headTip: CGPoint(x: 442, y: 550),
        headTop: CGPoint(x: 470, y: 524), headBottom: CGPoint(x: 470, y: 576),
        gradientStart: CGPoint(x: 430, y: 550), gradientEnd: CGPoint(x: 594, y: 550)
    )
    ctx.restoreGState()

    // Small sparkle above the arrows.
    let sparkle = CGMutablePath()
    let sc = CGPoint(x: 512, y: 286)
    let sr: CGFloat = 22
    sparkle.move(to: CGPoint(x: sc.x, y: sc.y - sr))
    sparkle.addQuadCurve(to: CGPoint(x: sc.x + sr, y: sc.y), control: sc)
    sparkle.addQuadCurve(to: CGPoint(x: sc.x, y: sc.y + sr), control: sc)
    sparkle.addQuadCurve(to: CGPoint(x: sc.x - sr, y: sc.y), control: sc)
    sparkle.addQuadCurve(to: CGPoint(x: sc.x, y: sc.y - sr), control: sc)
    ctx.addPath(sparkle)
    ctx.setFillColor(color(0xFFFFFF, 0.82))
    ctx.fillPath()

    ctx.restoreGState() // tile clip
    ctx.restoreGState() // scale
}

func render(size: Int, to url: URL) throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { throw NSError(domain: "icon", code: 1) }
    ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
    drawIcon(in: ctx, size: CGFloat(size))
    guard let image = ctx.makeImage() else { throw NSError(domain: "icon", code: 2) }
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "icon", code: 3)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "icon", code: 4) }
}

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let outputURL = URL(fileURLWithPath: outputPath, isDirectory: true)
try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)

let entries: [(name: String, pixels: Int, pointSize: String, scale: String)] = [
    ("icon_16x16.png", 16, "16x16", "1x"),
    ("icon_16x16@2x.png", 32, "16x16", "2x"),
    ("icon_32x32.png", 32, "32x32", "1x"),
    ("icon_32x32@2x.png", 64, "32x32", "2x"),
    ("icon_128x128.png", 128, "128x128", "1x"),
    ("icon_128x128@2x.png", 256, "128x128", "2x"),
    ("icon_256x256.png", 256, "256x256", "1x"),
    ("icon_256x256@2x.png", 512, "256x256", "2x"),
    ("icon_512x512.png", 512, "512x512", "1x"),
    ("icon_512x512@2x.png", 1024, "512x512", "2x")
]

for entry in entries {
    try render(size: entry.pixels, to: outputURL.appendingPathComponent(entry.name))
}

let imagesJSON = entries.map { entry in
    """
        {
          "filename" : "\(entry.name)",
          "idiom" : "mac",
          "scale" : "\(entry.scale)",
          "size" : "\(entry.pointSize)"
        }
    """
}.joined(separator: ",\n")

let contents = """
{
  "images" : [
\(imagesJSON)
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""
try contents.write(to: outputURL.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("Wrote \(entries.count) icon files to \(outputURL.path)")
