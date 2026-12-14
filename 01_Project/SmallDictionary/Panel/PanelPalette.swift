import AppKit

/// Shared by SwiftUI and the AppKit field and custom-drawn rows.
/// Resolve against each view's effective appearance, including changes while open.
enum PanelPalette {
    static let ivory = NSColor(srgbRed: 0.98, green: 0.96, blue: 0.92, alpha: 1)
    static let spine = NSColor(srgbRed: 0.53, green: 0.20, blue: 0.27, alpha: 1)
    static let paper = adaptive(light: ivory, dark: NSColor(srgbRed: 0.15, green: 0.14, blue: 0.15, alpha: 1))
    static let ink = adaptive(light: NSColor(srgbRed: 0.17, green: 0.14, blue: 0.13, alpha: 1), dark: ivory)
    static let secondary = adaptive(
        light: NSColor(srgbRed: 0.36, green: 0.33, blue: 0.31, alpha: 1),
        dark: NSColor(srgbRed: 0.82, green: 0.79, blue: 0.76, alpha: 1)
    )
    static let accent = adaptive(light: spine, dark: NSColor(srgbRed: 0.95, green: 0.55, blue: 0.63, alpha: 1))
    static let selection = accent.withAlphaComponent(0.19)

    private static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}
