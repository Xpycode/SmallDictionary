import AppKit

/// AppKit and SwiftUI share the same adaptive colors, including while
/// macOS changes appearance with the panel open.
@MainActor
struct PanelPalette {
    static let ivory = NSColor(srgbRed: 0.98, green: 0.96, blue: 0.92, alpha: 1)
    static let spine = NSColor(srgbRed: 0.53, green: 0.20, blue: 0.27, alpha: 1)

    let paper: NSColor
    let ink: NSColor
    let secondary: NSColor
    let accent: NSColor
    var selection: NSColor { accent.withAlphaComponent(0.19) }

    private static let book = PanelPalette(
        paper: adaptive(ivory, rgb(0x262426)), ink: adaptive(rgb(0x2B2421), ivory),
        secondary: adaptive(rgb(0x5C544F), rgb(0xD1C9C2)), accent: adaptive(spine, rgb(0xF28CA1))
    )
    private static let indigo = PanelPalette(
        paper: adaptive(rgb(0xF5F5FF), rgb(0x1E1E33)), ink: adaptive(rgb(0x202036), rgb(0xF4F3FF)),
        secondary: adaptive(rgb(0x56556F), rgb(0xC8C7E4)), accent: adaptive(rgb(0x5147CB), rgb(0x9998FF))
    )
    private static let language = PanelPalette(
        paper: adaptive(rgb(0xFFFAF0), rgb(0x242123)), ink: adaptive(rgb(0x28221C), rgb(0xFFF9ED)),
        secondary: adaptive(rgb(0x65594D), rgb(0xD9CFC0)), accent: adaptive(rgb(0x935500), rgb(0xFFBE28))
    )

    static func palette(for theme: PanelTheme) -> Self {
        switch theme {
        case .bookSpine: book
        case .indigoBookmark: indigo
        case .languagePair: language
        }
    }

    private static var current: Self { palette(for: AppSettings.shared.theme) }
    static var paper: NSColor { current.paper }
    static var ink: NSColor { current.ink }
    static var secondary: NSColor { current.secondary }
    static var accent: NSColor { current.accent }
    static var selection: NSColor { current.selection }

    private static func rgb(_ value: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    private static func adaptive(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}
