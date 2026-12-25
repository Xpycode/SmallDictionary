import AppKit

/// Borderless, non-activating panel that becomes key so the user can type
/// immediately after summon, without making SmallDictionary the active app.
///
/// Ported from LaunchAway's `LauncherPanel`. `canBecomeKey` returns `true`
/// (the HUD pattern uses `becomesKeyOnlyIfNeeded`; the search field needs key
/// status from the start). `canBecomeMain` stays `false` — we never want to
/// displace the focused app's main-window status.
final class LookupPanel: NSPanel {
    var onBack: (() -> Bool)?
    var onPersonalDictionary: (() -> Void)?
    var onHelp: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, PersonalDictionaryShortcut.matches(event) || BackShortcut.matches(event),
           performKeyEquivalent(with: event) { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let onBack, BackShortcut.matches(event),
           (firstResponder as? NSTextView)?.hasMarkedText() != true {
            return event.isARepeat || onBack()
        }
        if let onPersonalDictionary, PersonalDictionaryShortcut.matches(event) {
            if !event.isARepeat { onPersonalDictionary() }
            return true
        }
        if let onHelp, HelpShortcut.matches(event) {
            onHelp()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override var canBecomeKey: Bool  { true  }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        // Style mask is set once at creation and never mutated afterwards.
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        configure()
    }

    private func configure() {
        isOpaque                  = false
        backgroundColor           = .clear        // SwiftUI draws the rounded shape
        isFloatingPanel           = true
        level                     = .floating
        collectionBehavior        = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hasShadow                 = true
        // Drag the panel by its background, Raycast/Alfred-style. SwiftUI controls
        // (search field, result rows — wave 3) consume their own clicks, so only
        // the empty chrome around them initiates a window drag.
        isMovableByWindowBackground = true
        hidesOnDeactivate         = false
        becomesKeyOnlyIfNeeded    = false          // we always want key status on summon
        acceptsMouseMovedEvents   = true
    }
}

enum BackShortcut {
    /// Match the active keyboard layout. Option-5 by itself always belongs to the editor.
    static func matches(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        return matches(key: event.charactersIgnoringModifiers, flags: event.modifierFlags,
                       optionKey: event.characters(byApplyingModifiers: .option))
    }

    static func matches(key: String?, flags: NSEvent.ModifierFlags, optionKey: @autoclosure () -> String?) -> Bool {
        let modifiers = flags.intersection([.command, .option, .control, .shift])
        if modifiers == .command { return key == "[" }
        return modifiers == [.command, .option] && key == "5" && optionKey() == "["
    }
}
