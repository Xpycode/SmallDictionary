import AppKit
import SwiftUI
import os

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
    var onHelp: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if let field = firstResponder as? ShortcutRecorderField, field.isRecording {
            if event.type == .keyDown {
                field.keyDown(with: event)
                return
            }
            if event.type == .leftMouseDown,
               !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) {
                field.cancelRecording()
            }
        }
        super.sendEvent(event)
    }

    override func resignKey() {
        (firstResponder as? ShortcutRecorderField)?.cancelRecording()
        super.resignKey()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let field = firstResponder as? ShortcutRecorderField, field.isRecording, event.type == .keyDown {
            field.keyDown(with: event)
            return true
        }
        if let onHelp, HelpShortcut.matches(event) {
            onHelp()
            return true
        }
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
/// Settings commits a shortcut only after successful global registration.
@MainActor
final class SettingsWindowController: NSObject {

    // MARK: - Storage

    /// The single settings window, `nil` until the first `show()`.
    private var window: SettingsWindow?
    private let onHelp: () -> Void
    private let makeSupportActions: @MainActor () -> SupportActions

    /// `makeSupportActions` runs once, when the window is first created.
    init(onHelp: @escaping () -> Void,
         makeSupportActions: @escaping @MainActor () -> SupportActions = { SupportActions() }) {
        self.onHelp = onHelp
        self.makeSupportActions = makeSupportActions
    }

    private func loginService() -> LaunchAtLogin {
        #if DEBUG
        if AppSettings.testProfile != nil { return .inMemory() }
        #endif
        return LaunchAtLogin()
    }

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
        let window = prepareWindow()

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

    static let restartArgument = "--reopen-settings"

    private static func restart() {
        // Wait for this instance to release its Carbon shortcut. Keep the
        // bundle path as a separate argument, even when it contains quotes.
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", """
            remaining=200
            while kill -0 "$1" 2>/dev/null; do
                [ "$remaining" -gt 0 ] || exit 1
                remaining=$((remaining - 1))
                /bin/sleep 0.05
            done
            exec /usr/bin/open -n "$2" --args "$3"
            """, "SmallDictionary-restart", String(ProcessInfo.processInfo.processIdentifier),
            Bundle.main.bundlePath, restartArgument]
        do {
            try helper.run()
        } catch {
            Logger(subsystem: "com.lucesumbrarum.SmallDictionary", category: "Restart")
                .error("Could not start relaunch helper: \(error.localizedDescription)")
            let alert = NSAlert(error: error)
            alert.messageText = "\(AppIdentity.name) couldn’t restart and is still running."
            alert.runModal()
            return
        }
        NSApp.terminate(nil)
        // A cancelled termination must never leave a later relaunch pending.
        if helper.isRunning { helper.terminate() }
    }

    // MARK: - Window construction

    // Keep creation separate from activation for offscreen layout and focus checks.
    func prepareWindow(service: LaunchAtLogin? = nil) -> NSWindow {
        if let window { return window }
        let created = makeWindow(service: service ?? loginService())
        window = created
        return created
    }

    static func resize(_ window: NSWindow, from current: SettingsPage, to next: SettingsPage) {
        // Preserve the user's extra height and anchor the title bar on page changes.
        let frame = window.frame
        var content = window.contentRect(forFrameRect: frame)
        let extra = max(0, content.height - current.minimumSize.height)
        content.size.height = next.minimumSize.height + extra
        var target = window.frameRect(forContentRect: content)
        target.origin.y = frame.maxY - target.height
        window.contentMinSize = next.minimumSize
        window.setFrame(target, display: window.isVisible)
    }

    private func makeWindow(service: LaunchAtLogin) -> SettingsWindow {
        let window = SettingsWindow(
            contentRect: NSRect(origin: .zero, size: SettingsView.initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(AppIdentity.name) Settings"
        // Reopening Settings should follow the Space where it was requested.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        // AppKit must not release the NSWindow on close (LaunchAway pattern):
        // the stored reference would dangle. Closing merely orders the window
        // out, so a later `show()` reuses the same instance and its SwiftUI
        // state instead of rebuilding the hierarchy.
        window.isReleasedWhenClosed = false
        // Mirrors the SwiftUI minimum in SettingsView so the window and its
        // content never fight over the smallest legal size.
        window.contentMinSize = SettingsView.minimumSize
        window.onHelp = onHelp

        let hostingView = NSHostingView(rootView: SettingsView(
            loginService: service,
            supportActions: makeSupportActions(),
            onHelp: onHelp,
            onRestart: Self.restart,
            onQuit: { NSApp.terminate(nil) }
        ))
        // Track the window as it resizes so the SwiftUI content fills the frame.
        hostingView.sizingOptions = [.minSize]
        hostingView.autoresizingMask = [.width, .height]
        window.contentView = hostingView

        // Center only on first creation; later `show()` calls keep the
        // user-moved position (standard macOS settings-window behaviour).
        window.center()
        return window
    }
}
