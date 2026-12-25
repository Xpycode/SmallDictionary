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

// MARK: - PanelHeightRelay

/// Buffers content-height reports until the controller exists to consume
/// them: `PanelRootView` is constructed before the controller that resizes
/// the panel, so the first `onHeightChange` can arrive early. Once attached,
/// the relay forwards directly.
@MainActor
final class PanelHeightRelay {
    private var sink: ((CGFloat) -> Void)?
    private var latest: CGFloat?

    func send(_ height: CGFloat) {
        if let sink {
            sink(height)
        } else {
            latest = height
        }
    }

    func attach(_ sink: @escaping (CGFloat) -> Void) {
        self.sink = sink
        if let latest {
            sink(latest)
            self.latest = nil
        }
    }
}

// MARK: - LookupPanelController

/// Manages the lookup panel lifecycle: summon, dismiss, toggle, positioning.
///
/// **Content injection:** `init<Content: View>(content:)` accepts any SwiftUI
/// view. The content is installed once into a `FirstMouseHostingView` and reused
/// across show/hide cycles — `dismiss()` calls `orderOut`, not `close`, so view
/// state survives to the next summon. The no-argument `init()` builds default
/// content (tests, previews); the app graph constructs the controller with
/// the wired-up lookup view via `init(content:)`.
///
/// **Panel size:** width fixed, height content-driven (Spotlight-style). The
/// content reports its desired height through `PanelRootView.onHeightChange`
/// (wired via `PanelHeightRelay` in the app graph, or `setContentHeight`
/// directly); `setContentHeight` resizes a visible panel in place with its
/// top edge anchored, so it grows downward and shrinks upward. The controller
/// remains the sole authority on the panel's frame (see the
/// `sizingOptions = []` note in `init`).
@MainActor
final class LookupPanelController: NSObject, NSWindowDelegate {

    // MARK: - Constants

    /// Fixed width of the lookup panel (height is content-driven).
    static let panelWidth = PanelPresentation.panelWidth

    /// Where the panel's TOP edge sits, as a fraction down from the top of the
    /// visible frame — ~0.20 places it in the upper third (Spotlight's spot).
    private static let topAnchorFraction: CGFloat = 0.20

    // MARK: - Storage

    private let panel: LookupPanel
    private let workspaceNotifications = NSWorkspace.shared.notificationCenter
    private var isDismissing = false

    /// Current content-driven panel height. Starts at the bare idle bar.
    private var contentHeight: CGFloat = PanelPresentation.searchBarHeight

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
    /// got here first). The owner clears transient feedback while retaining
    /// the current search for the next summon. Lives here so the click-away
    /// path, which dismisses internally, is covered too.
    var onDismiss: (() -> Void)?

    // MARK: - Init

    init<Content: View>(content: Content, onBack: (() -> Bool)? = nil,
                        onPersonalDictionary: (() -> Void)? = nil, onHelp: (() -> Void)? = nil) {
        let initialSize = NSSize(width: Self.panelWidth, height: PanelPresentation.searchBarHeight)
        panel = LookupPanel(contentRect: NSRect(origin: .zero, size: initialSize))
        panel.onBack = onBack
        panel.onPersonalDictionary = onPersonalDictionary
        panel.onHelp = onHelp

        let hostingView = FirstMouseHostingView(rootView: content)
        hostingView.frame = NSRect(origin: .zero, size: initialSize)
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
        panel.delegate = self
        workspaceNotifications.addObserver(self, selector: #selector(frontmostApplicationChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    /// Builds default content (`PanelRootView()` with an isolated view model).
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
        // SwiftUI can defer mounting the native field until the first layout.
        panel.contentView?.layoutSubtreeIfNeeded()
        restoreSearchFocus(in: panel.contentView)
        installClickAwayMonitor()
    }

    /// Hide the panel and tear down the global mouse monitor. Idempotent: a
    /// second `dismiss()` while already hidden does nothing (and does not fire
    /// `onDismiss` again).
    func dismiss() {
        guard panel.isVisible, !isDismissing else { return }
        isDismissing = true
        defer { isDismissing = false }
        removeClickAwayMonitor()
        panel.orderOut(nil)
        onDismiss?()
    }

    /// Consumes a content-height report (from `PanelRootView.onHeightChange`)
    /// and resizes the panel. While visible the resize keeps the panel's TOP
    /// edge anchored — the panel grows downward and shrinks upward, clamped to
    /// the visible frame — so live typing never makes the search bar jump.
    /// While hidden only the stored height changes; the next `summon()`
    /// positions the new size normally.
    func setContentHeight(_ height: CGFloat) {
        // Preserve the requested height so summoning on a larger screen can
        // recover space previously capped by a smaller screen.
        contentHeight = max(height, PanelPresentation.searchBarHeight)
        guard panel.isVisible else { return }
        let vf = panel.screen?.visibleFrame ?? mouseScreen().visibleFrame
        let newHeight = min(contentHeight, panel.frame.maxY - vf.minY)
        guard abs(newHeight - panel.frame.height) > 0.5 else { return }

        var newFrame = panel.frame
        newFrame.size.height = newHeight
        newFrame.origin.y = panel.frame.maxY - newHeight   // anchor the top edge
        if newFrame.origin.y < vf.minY { newFrame.origin.y = vf.minY }
        if newFrame.maxY > vf.maxY { newFrame.origin.y = vf.maxY - newHeight }
        panel.setFrame(newFrame, display: true)
    }

    /// Retained state may produce no SwiftUI update on summon. Restore the
    /// native editor explicitly without rewriting text or changing selection.
    private func restoreSearchFocus(in view: NSView?) {
        guard let view else { return }
        if let field = view as? PanelSearchField {
            if field.currentEditor() == nil { panel.makeFirstResponder(field) }
            return
        }
        for child in view.subviews { restoreSearchFocus(in: child) }
    }

    func windowDidResignKey(_ notification: Notification) {
        dismiss()
    }

    @objc private func frontmostApplicationChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        // Nonactivating panels leave the previous app active, so application
        // deactivation alone is insufficient for Command-Tab dismissal.
        dismiss()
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
        workspaceNotifications.removeObserver(self)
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

    /// Frame for the current content size, centered horizontally on the
    /// mouse's screen with the top edge at `topAnchorFraction` of the visible
    /// frame, clamped so the panel never leaves the visible frame.
    private func panelFrame() -> NSRect {
        let vf = mouseScreen().visibleFrame
        let size = NSSize(width: min(Self.panelWidth, vf.width), height: min(contentHeight, vf.height * (1 - Self.topAnchorFraction)))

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
