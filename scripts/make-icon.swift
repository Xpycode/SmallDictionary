#!/usr/bin/env swift
// make-icon.swift — render SmallDictionary's placeholder app icon.
//
// Draws a 1024×1024 master (macOS icon grid: 824 pt rounded square inset 100 pt,
// soft drop shadow, indigo→teal gradient, white centered "ä" in SF Pro Rounded)
// and writes every size the AppIcon.appiconset expects.
//
// Usage: swift scripts/make-icon.swift            (from the repo root)
//
// The glyph is centered on its *ink* bounds (CTLineGetImageBounds), not the font's
// line metrics, so the letter plus its umlaut sit optically centered. Text is drawn
// in CoreGraphics' native bottom-left space — no flip transform (the wave-4 icon
// came out upside down from a flipped context).
import AppKit
import CoreText

let iconSet = "01_Project/SmallDictionary/Resources/Assets.xcassets/AppIcon.appiconset"
let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                          bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("could not create bitmap context")
}

// Rounded-square tile on the standard macOS grid.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Soft shadow under the tile.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28,
              color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35))
ctx.addPath(tilePath)
ctx.setFillColor(CGColor(srgbRed: 0.25, green: 0.25, blue: 0.55, alpha: 1))
ctx.fillPath()
ctx.restoreGState()

// Gradient fill: indigo (top-left) → teal (bottom-right).
ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()
let gradient = CGGradient(colorsSpace: space, colors: [
    CGColor(srgbRed: 0.36, green: 0.30, blue: 0.82, alpha: 1),
    CGColor(srgbRed: 0.10, green: 0.58, blue: 0.56, alpha: 1),
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: tile.minX, y: tile.maxY),
                       end: CGPoint(x: tile.maxX, y: tile.minY), options: [])
ctx.restoreGState()

// White "ä", SF Pro Rounded heavy, centered on its ink bounds.
var font = NSFont.systemFont(ofSize: 560, weight: .bold)
if let rounded = font.fontDescriptor.withDesign(.rounded) {
    font = NSFont(descriptor: rounded, size: 560) ?? font
}
let text = NSAttributedString(string: "ä", attributes: [
    .font: font,
    .foregroundColor: NSColor.white,
])
let line = CTLineCreateWithAttributedString(text)
let ink = CTLineGetImageBounds(line, ctx)
ctx.textPosition = CGPoint(x: tile.midX - ink.midX, y: tile.midY - ink.midY)
CTLineDraw(line, ctx)

guard let master = ctx.makeImage() else { fatalError("could not render image") }

// Write each size by redrawing the master with high-quality interpolation.
func write(_ px: Int, to name: String) {
    guard let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8,
                            bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        fatalError("could not create \(px)px context")
    }
    c.interpolationQuality = .high
    c.draw(master, in: CGRect(x: 0, y: 0, width: px, height: px))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encode failed for \(name)")
    }
    let url = URL(fileURLWithPath: "\(iconSet)/\(name)")
    do { try data.write(to: url) } catch { fatalError("write \(url.path): \(error)") }
    print("wrote \(name) (\(px)px)")
}

for base in [16, 32, 128, 256, 512] {
    write(base, to: "icon_\(base)x\(base)@1x.png")
    write(base * 2, to: "icon_\(base)x\(base)@2x.png")
}
