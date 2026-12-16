#!/usr/bin/env swift
// Rebuild the macOS AppIcon catalog with swift scripts/make-icon.swift.
import AppKit
import CoreText

let iconSet = "01_Project/SmallDictionary/Resources/Assets.xcassets/AppIcon.appiconset"
let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ivory = NSColor(srgbRed: 250/255, green: 245/255, blue: 235/255, alpha: 1)

func canvas(_ size: Int) -> CGContext {
    guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        fatalError("could not create \(size)px context")
    }
    return context
}

// Keep the tile on the macOS icon grid. Draw in Core Graphics' bottom-left coordinates.
func drawTile(in ctx: CGContext, pixels: Int) {
    // At 16 px leave one pixel of padding around the 13-pixel wordmark.
    let tile = pixels == 16 ? CGRect(x: 64, y: 32, width: 960, height: 960)
                            : CGRect(x: 100, y: 100, width: 824, height: 824)
    let path = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    let charcoal = CGColor(srgbRed: 0.15, green: 0.14, blue: 0.15, alpha: 1)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28,
                  color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35))
    ctx.addPath(path)
    ctx.setFillColor(charcoal)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [
        CGColor(srgbRed: 0.25, green: 0.23, blue: 0.24, alpha: 1),
        charcoal,
        CGColor(srgbRed: 0.09, green: 0.08, blue: 0.09, alpha: 1),
    ] as CFArray, locations: [0, 0.58, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: tile.midX, y: tile.maxY),
                           end: CGPoint(x: tile.midX, y: tile.minY), options: [])
    ctx.addPath(path)
    ctx.setLineWidth(6)
    ctx.setStrokeColor(ivory.withAlphaComponent(0.18).cgColor)
    ctx.strokePath()
    ctx.restoreGState()
}

// A downsampled serif loses the spaces inside æ at 16 px. Draw directly on the pixel grid.
func drawSmallestWordmark(in ctx: CGContext) {
    let rows = [
        "..........#..",
        "..........#..",
        ".#.#...##.##.",
        "..#.#.#...#.#",
        ".####..#..#.#",
        "#.#.....#.#.#",
        ".#.##.##..#.#",
    ]
    ctx.setFillColor(ivory.cgColor)
    for (row, cells) in rows.enumerated() {
        for (column, cell) in cells.enumerated() where cell == "#" {
            ctx.fill(CGRect(x: column + 2, y: 11 - row, width: 1, height: 1))
        }
    }
}

func drawWordmark(in ctx: CGContext, pixels: Int) {
    // At Finder list sizes, open the spacing and reinforce Baskerville's hairlines.
    let small = pixels <= 64
    guard let font = NSFont(name: small ? "Baskerville-SemiBold" : "Baskerville", size: 480) else {
        fatalError("Baskerville is required to generate the app icon")
    }
    let text = NSAttributedString(string: "æsh", attributes: [
        .font: font, .foregroundColor: ivory, .kern: small ? 6 : -12,
    ])
    let line = CTLineCreateWithAttributedString(text)
    let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    let scale = (small ? 720 : 652) / ink.width
    // Lift the visual center of the lowercase forms to compensate for the lone ascender.
    ctx.translateBy(x: 512, y: 546)
    ctx.scaleBy(x: scale, y: scale)
    ctx.textPosition = CGPoint(x: -ink.midX, y: -ink.midY)
    ctx.setTextDrawingMode(.fillStroke)
    ctx.setStrokeColor(ivory.cgColor)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(3)
    CTLineDraw(line, ctx)
}

func write(_ px: Int, to name: String) throws {
    let master = canvas(side)
    drawTile(in: master, pixels: px)
    if px > 16 { drawWordmark(in: master, pixels: px) }
    let output = canvas(px)
    output.interpolationQuality = .high
    output.draw(master.makeImage()!, in: CGRect(x: 0, y: 0, width: px, height: px))
    if px == 16 { drawSmallestWordmark(in: output) }
    let rep = NSBitmapImageRep(cgImage: output.makeImage()!)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encode failed for \(name)")
    }
    try data.write(to: URL(fileURLWithPath: "\(iconSet)/\(name)"), options: .atomic)
    print("wrote \(name) (\(px)px)")
}

for base in [16, 32, 128, 256, 512] {
    try write(base, to: "icon_\(base)x\(base)@1x.png")
    try write(base * 2, to: "icon_\(base)x\(base)@2x.png")
}
