import AppKit
import SwiftUI

// MARK: - SettingsWindow

/// The settings window's custom behaviour: Escape closes it (settings-window
/// convention), and Command-W does too. `performClose` — rather than
/// `orderOut` — is used everywhere so every path matches the red
/// traffic-light button exactly: it goes through `windowShouldClose` (if a
/// delegate is ever attached) and respects `isReleasedWhenClosed`.
///
/// Command-W must be answered by the window itself: an agent app has no menu
/// bar, so there is no File → Close item to supply the standard equivalent.
@MainActor
private final class SettingsWindow: NSWindow {

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(self)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        performClose(self)
    }
}

// MARK: - SettingsWindowController

/// Owns the single, self-managed settings window (LaunchAway pattern).
///
/// Under LSUIElement the SwiftUI `Settings` scene is unreachable, so this
/// controller hosts `SettingsView` in a plain NSWindow. The window is created
/// lazily on first `show()` and reused for the app's lifetime.
///
/// Wave 4 wiring: the coordinator holds one instance and calls `show()` (or
/// `toggle()`) from the panel's gear button. Nothing else is required — the
/// hotkey recorder inside the window writes validated bindings straight to
/// `AppSettings.shared.hotKeyBinding`, and wave 4's AppDelegate observes
/// `onHotKeyChange` to re-register the Carbon hotkey.
@MainActor
final class SettingsWindowController: NSObject {

    // MARK: - Storage

    /// The single settings window, `nil` until the first `show()`.
    private var window: SettingsWindow?

    // MARK: - Public API

    /// `true` while the settings window is on screen.
    var isVisible: Bool { window?.isVisible ?? false }

    /// Create (once), focus, and order-front the settings window. Idempotent:
    /// a second call while visible just re-focuses the existing window — no
    /// duplicate windows, and the SwiftUI hierarchy (including any in-progress
    /// recording state) survives.
    ///
    /// Unlike the lookup panel, a settings window SHOULD take focus:
    /// `NSApp.activate()` is required because an LSUIElement app is not active
    /// by default, and the in-window hotkey recorder's local key-down monitor
    /// only fires while this window is key.
    func show() {
        let window = self.window ?? makeWindow()
        self.window = window

        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        // Explicit user request: make Settings visible even while the system
        // is still processing activation of this normally inactive agent app.
        window.orderFrontRegardless()
        // This is an explicit Settings command from a nonactivating panel.
        // Plain activate() can leave an accessory app inactive behind the
        // previous foreground app. Request the user-selected focus directly.
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Hide the settings window without destroying it. Idempotent: hiding
    /// while already hidden does nothing. The window and its SwiftUI state are
    /// kept for the next `show()`.
    func hide() {
        window?.orderOut(nil)
    }

    /// Show if hidden, hide if visible — convenience for a toolbar/gear button
    /// that toggles the settings window.
    func toggle() {
        if isVisible { hide() } else { show() }
    }

    // MARK: - Window construction

    private func makeWindow() -> SettingsWindow {
        let window = SettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 510),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "SmallDictionary Settings"
        // Reopening Settings should follow the Space where it was requested.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        // AppKit must not release the NSWindow on close (LaunchAway pattern):
        // the stored reference would dangle. Closing merely orders the window
        // out, so a later `show()` reuses the same instance and its SwiftUI
        // state instead of rebuilding the hierarchy.
        window.isReleasedWhenClosed = false
        // Mirrors the SwiftUI minimum in SettingsView so the window and its
        // content never fight over the smallest legal size.
        window.contentMinSize = NSSize(width: 480, height: 470)

        let hostingView = NSHostingView(rootView: SettingsView())
        // Track the window as it resizes so the SwiftUI content fills the frame.
        hostingView.autoresizingMask = [.width, .height]
        window.contentView = hostingView

        // Center only on first creation; later `show()` calls keep the
        // user-moved position (standard macOS settings-window behaviour).
        window.center()
        return window
    }
}
