import AppKit
import SwiftUI

// MARK: - FirstMouseHostingView

/// NSHostingView subclass that forwards the first mouse-down event to SwiftUI
/// instead of swallowing it to raise the panel (LaunchAway pattern, cookbook #65).
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - MonitorToken

/// The opaque monitor token wrapped as Sendable so the nonisolated `deinit` can
/// hand it to a main-actor task. Inert data only — `NSEvent.removeMonitor` is
/// the only thing that ever consumes it.
private struct MonitorToken: @unchecked Sendable {
    let raw: Any
}

// MARK: - LookupPanelController

/// Manages the lookup panel lifecycle: summon, dismiss, toggle, positioning.
///
/// **Content injection:** `init<Content: View>(content:)` accepts any SwiftUI
/// view. The content is installed once into a `FirstMouseHostingView` and reused
/// across show/hide cycles — `dismiss()` calls `orderOut`, not `close`, so view
/// state survives to the next summon. The no-argument `init()` installs the
/// wave-2 placeholder (`PanelRootView`); wave 3+ passes the real lookup view.
///
/// **Panel size:** fixed at 480 × 320 pt. The controller is the sole authority
/// on the panel's size (see the `sizingOptions = []` note in `init`), so a
/// future wave can grow it dynamically by adding a resize entry point.
@MainActor
final class LookupPanelController: NSObject {

    // MARK: - Constants

    /// Fixed size of the lookup panel.
    static let panelSize = NSSize(width: 480, height: 320)

    /// Where the panel's TOP edge sits, as a fraction down from the top of the
    /// visible frame — ~0.20 places it in the upper third (Spotlight's spot).
    private static let topAnchorFraction: CGFloat = 0.20

    // MARK: - Storage

    private let panel: LookupPanel

    /// Token returned by `NSEvent.addGlobalMonitorForEvents`, `nil` while no
    /// click-away monitor is installed. `nonisolated(unsafe)` so the class's
    /// nonisolated `deinit` (Swift 6) can read it for the safety-net teardown:
    /// every other access is main-actor-confined, and deinit runs only after
    /// the last release, so no other accessor can race with it.
    nonisolated(unsafe) private var clickAwayMonitor: Any?

    /// Test seam: how many global click-away monitors this class currently has
    /// installed across all instances. Global monitors are process-global and
    /// invisible to XCTest, so the suite asserts on this counter to prove none
    /// leak across summon/dismiss/deinit cycles.
    static private(set) var installedClickAwayMonitors = 0

    /// Invoked on every dismiss (click-away, Escape, toggle-hide — whatever path
    /// got here first). The owner uses this to reset content state for the next
    /// summon. Lives here so the click-away path — which dismisses internally and
    /// never reaches the owner — is covered too.
    var onDismiss: (() -> Void)?

    // MARK: - Init

    init<Content: View>(content: Content) {
        panel = LookupPanel(contentRect: NSRect(origin: .zero, size: Self.panelSize))

        let hostingView = FirstMouseHostingView(rootView: content)
        hostingView.frame = NSRect(origin: .zero, size: Self.panelSize)
        // Track the panel as it resizes so the SwiftUI content fills each new frame.
        hostingView.autoresizingMask = [.width, .height]
        // The controller is the SOLE authority on the panel's size — it sets frames
        // deterministically via `setFrame`. NSHostingView's default sizingOptions
        // (.standardBounds) would ALSO vote, installing intrinsic-size constraints
        // that AppKit satisfies by resizing the window on the first layout pass
        // (LaunchAway saw the panel briefly flash open at the wrong height because
        // of exactly this). Clearing sizingOptions removes SwiftUI from the size
        // vote; autoresizingMask alone stretches the content to whatever frame the
        // controller sets.
        hostingView.sizingOptions = []
        panel.contentView = hostingView

        super.init()
    }

    /// Installs the wave-2 placeholder content. Wave 3+ constructs the
    /// controller with the real lookup view via `init(content:)`.
    /// (Overrides NSObject's designated `init()`.)
    override convenience init() {
        self.init(content: PanelRootView())
    }

    // MARK: - Public API

    /// `true` while the panel is on screen.
    var isVisible: Bool { panel.isVisible }

    /// Whether the global click-away monitor is currently installed
    /// (i.e. the panel is out and armed). Internal — test seam.
    var isClickAwayMonitorInstalled: Bool { clickAwayMonitor != nil }

    /// Show if hidden, hide if visible. The hotkey (wave 4) drives this.
    func toggle() {
        if isVisible { dismiss() } else { summon() }
    }

    /// Position and show the panel. The previously focused app stays active
    /// because we call `makeKeyAndOrderFront` on the panel itself, never
    /// `NSApp.activate(ignoringOtherApps:)`.
    ///
    /// The panel opens centered horizontally on the screen that contains the
    /// mouse, with its top edge ~20% down the visible frame — the upper third,
    /// Spotlight-style. Calling `summon()` while already visible is safe: the
    /// panel is merely repositioned and the click-away monitor is not
    /// duplicated.
    func summon() {
        place(panelFrame(), display: false)
        panel.makeKeyAndOrderFront(nil)
        installClickAwayMonitor()
    }

    /// Hide the panel and tear down the global mouse monitor. Idempotent: a
    /// second `dismiss()` while already hidden does nothing (and does not fire
    /// `onDismiss` again).
    func dismiss() {
        guard panel.isVisible else { return }
        removeClickAwayMonitor()
        panel.orderOut(nil)
        onDismiss?()
    }

    // MARK: - Teardown

    /// Safety net so a controller deallocated while its panel is out never
    /// leaves a process-global mouse monitor behind. `dismiss()` normally
    /// removes the monitor first; this only matters if the owner drops the
    /// controller mid-session (tests do exactly that).
    ///
    /// A `@MainActor` class's `deinit` is nonisolated under Swift 6 and cannot
    /// call the main-actor-isolated `NSEvent.removeMonitor` directly (LaunchAway
    /// cookbook #64: never rely on deinit for isolated teardown). Reading the
    /// stored property is fine, so the token is detached as Sendable and the
    /// removal hops to the main actor.
    deinit {
        guard let monitor = clickAwayMonitor else { return }
        let token = MonitorToken(raw: monitor)
        Task { @MainActor in
            NSEvent.removeMonitor(token.raw)
            LookupPanelController.installedClickAwayMonitors -= 1
        }
    }

    // MARK: - Positioning

    /// Set the panel frame directly (no drag-tracking bookkeeping needed —
    /// the wave-2 panel has a fixed size and re-anchors at every summon).
    private func place(_ rect: NSRect, display: Bool) {
        panel.setFrame(rect, display: display)
    }

    /// Frame for the fixed panel size, centered horizontally on the mouse's
    /// screen with the top edge at `topAnchorFraction` of the visible frame,
    /// clamped so the panel never leaves the visible frame.
    private func panelFrame() -> NSRect {
        let vf = mouseScreen().visibleFrame
        let size = Self.panelSize

        // Top-anchored in the upper third of the visible frame.
        let topEdge = vf.maxY - vf.height * Self.topAnchorFraction
        var originY = topEdge - size.height
        if originY < vf.minY     { originY = vf.minY }             // clamp bottom
        if originY + size.height > vf.maxY { originY = vf.maxY - size.height } // clamp top

        var originX = vf.midX - size.width / 2
        if size.width <= vf.width {
            originX = min(max(originX, vf.minX), vf.maxX - size.width)
        } else {
            originX = vf.minX
        }

        return NSRect(x: originX, y: originY, width: size.width, height: size.height)
    }

    /// The screen whose frame contains the mouse cursor; falls back to main.
    private func mouseScreen() -> NSScreen {
        let cursor = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    // MARK: - Click-away monitor

    /// Installs a global mouse monitor that dismisses the panel when the user
    /// clicks in any other app. Global monitors fire only for events outside
    /// our own windows, so clicks inside the panel are not affected.
    /// No permissions required for mouse-down global monitors.
    private func installClickAwayMonitor() {
        guard clickAwayMonitor == nil else { return }
        Self.installedClickAwayMonitors += 1
        clickAwayMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            // Global monitor callbacks are delivered on the main thread for
            // mouse events, so Task @MainActor is a safe dispatch wrapper.
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible else { return }
                self.dismiss()
            }
        }
    }

    private func removeClickAwayMonitor() {
        if let monitor = clickAwayMonitor {
            NSEvent.removeMonitor(monitor)
            clickAwayMonitor = nil
            Self.installedClickAwayMonitors -= 1
        }
    }
}
