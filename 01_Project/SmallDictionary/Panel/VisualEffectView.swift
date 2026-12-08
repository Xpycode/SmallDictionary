import AppKit
import SwiftUI

/// SwiftUI wrapper around `NSVisualEffectView` for behind-window blur.
/// Ported from LaunchAway's `VisualEffectView` with the same defaults:
/// - material:      `.underWindowBackground` — appearance-adaptive frost
///                  (light in Light mode, dark in Dark).
/// - blendingMode:  `.behindWindow`   — composites the desktop/windows behind
///                  the panel; the panel's own background is clear.
/// - state:         `.active`         — stays vibrant even when the panel is
///                  non-key, which it always is as a non-activating panel.
struct VisualEffectView: NSViewRepresentable {

    var material:     NSVisualEffectView.Material      = .underWindowBackground
    var blendingMode: NSVisualEffectView.BlendingMode  = .behindWindow
    var state:        NSVisualEffectView.State         = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material     = material
        view.blendingMode = blendingMode
        view.state        = state
        // Ensure the view is transparent at the NSView level so the blend shows.
        view.wantsLayer   = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material     = material
        nsView.blendingMode = blendingMode
        nsView.state        = state
    }
}
