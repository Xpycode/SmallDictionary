import AppKit
import SwiftUI

/// Search field that answers its own keyboard shortcuts. SmallDictionary is
/// an agent app: it has no menu bar and never becomes the active application,
/// so the usual menu-key-equivalent paths (select all, Preferences) are not in
/// play — the field must handle them directly. The delegate's `doCommandBy:`
/// covers the same selectors if AppKit delivers them as text commands instead.
final class PanelSearchField: NSTextField {

    /// Command-Comma action (opens Settings); owned by the representable.
    var onSettingsCommand: (() -> Void)?
    var onPersonalAdd: (() -> Void)?
    var onPersonalEdit: (() -> Bool)?
    weak var modeModel: LookupViewModel?
    var onCommandReturn: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        let focused = super.becomeFirstResponder()
        if focused, let editor = currentEditor() as? NSTextView {
            editor.insertionPointColor = PanelPalette.accent
        }
        return focused
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard modifiers == .command else {
            return super.performKeyEquivalent(with: event)
        }
        if event.keyCode == 36 || event.keyCode == 76 {
            onCommandReturn?()
            return true
        }
        if let key = event.charactersIgnoringModifiers, let number = Int(key),
           let mode = LookupPresentation.Mode(rawValue: number),
           modeModel?.selectMode(mode) == true {
            return true
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "n" where onPersonalAdd != nil:
            onPersonalAdd?()
            return true
        case "e" where onPersonalEdit?() == true:
            return true
        case "a":
            modeModel?.resumeEditing()
            if let editor = currentEditor() {
                editor.selectAll(nil)
            } else if let window, window.makeFirstResponder(self) {
                currentEditor()?.selectAll(nil)
            }
            return true
        case ",":
            onSettingsCommand?()
            return true
        default:
            return super.performKeyEquivalent(with: event)
        }
    }
}

/// Focused text entry for the lookup panel: an NSTextField wrapped in
/// NSViewRepresentable (house rule: interactive text controls are AppKit
/// views). Typing feeds `viewModel.query` live through the field delegate —
/// no Return needed. Escape is consumed by the field editor delegate and
/// routed to the same decision as the root view fallback.
///
/// The borderless field sits between the book spine and the Settings gear.
///
/// Keyboard navigation: in a single-line field editor the vertical arrows and
/// Return arrive here as `doCommandBy:` selectors (they do nothing to the
/// caret), so they are forwarded as `onMoveUp`/`onMoveDown`/`onConfirm`
/// callbacks for the results-list selection. Handled selectors return true so
/// the field editor performs no default behavior.
struct SearchField: NSViewRepresentable {

    let viewModel: LookupViewModel

    /// Arrow-key / Return callbacks for results-list navigation.
    var onMoveUp: () -> Void = {}
    var onMoveDown: () -> Void = {}
    var onConfirm: (Bool) -> Void = { _ in }
    var shortcutHelp: String = ""
    /// Command-Comma: opens Settings (same action as the gear).
    var onOpenSettings: () -> Void = {}
    var onPersonalAdd: (() -> Void)?
    var onPersonalEdit: (() -> Bool)?
    var onEscape: () -> Void = {}

    // MARK: - NSViewRepresentable

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = PanelSearchField()
        field.onSettingsCommand = { [onOpenSettings] in onOpenSettings() }
        field.onCommandReturn = { [onConfirm] in onConfirm(true) }
        field.toolTip = shortcutHelp
        let font = NSFont.systemFont(ofSize: 18, weight: .regular)
        field.font = font
        field.textColor = PanelPalette.ink
        field.placeholderAttributedString = NSAttributedString(
            string: "Look up a word…", attributes: [.font: font, .foregroundColor: PanelPalette.secondary]
        )
        field.setAccessibilityLabel("Look up a word")
        // Flat launcher look: no bezel, no fill, no focus ring — the panel's
        // own surface is the field's background.
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        context.coordinator.field = field
        field.stringValue = viewModel.query
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.viewModel = viewModel
        context.coordinator.onMoveUp = onMoveUp
        context.coordinator.onMoveDown = onMoveDown
        context.coordinator.onConfirm = onConfirm
        field.toolTip = shortcutHelp
        context.coordinator.onEscape = onEscape
        (field as? PanelSearchField)?.onPersonalAdd = onPersonalAdd
        (field as? PanelSearchField)?.onPersonalEdit = onPersonalEdit
        (field as? PanelSearchField)?.modeModel = viewModel
        (field as? PanelSearchField)?.onSettingsCommand = { [onOpenSettings] in onOpenSettings() }
        (field as? PanelSearchField)?.onCommandReturn = { [onConfirm] in onConfirm(true) }
        sync(query: viewModel.query, into: field)
        keepFieldFocused(field)
    }

    // MARK: - Helpers

    /// Pushes the view model's query into the field without disturbing active
    /// editing: while the user types, the field editor's contents already
    /// match `query` (typing drove the change), so the comparison is a no-op
    /// and no update loop can form. Only external changes — `reset()` above
    /// all — rewrite the text.
    private func sync(query: String, into field: NSTextField) {
        if let editor = field.currentEditor() {
            if editor.string != query {
                editor.string = query
            }
        } else if field.stringValue != query {
            field.stringValue = query
        }
    }

    /// A lookup panel lives on its search field: if focus drifted somewhere
    /// else in the panel, hand it back. Active editing sessions and windows
    /// already editing this field are left alone. Summon also restores focus
    /// explicitly, since retaining state need not trigger a SwiftUI update.
    private func keepFieldFocused(_ field: NSTextField) {
        guard let window = field.window else { return }
        if field.currentEditor() == nil && window.firstResponder !== field {
            window.makeFirstResponder(field)
        }
    }

    // MARK: - Coordinator

    /// Forwards live text changes and navigation commands to the view model.
    /// @MainActor per house style: AppKit delivers delegate messages on the
    /// main thread.
    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        weak var field: PanelSearchField?
        var viewModel: LookupViewModel?
        var onMoveUp: (() -> Void)?
        var onMoveDown: (() -> Void)?
        var onConfirm: ((Bool) -> Void)?
        var onEscape: (() -> Void)?

        init(viewModel: LookupViewModel?) {
            self.viewModel = viewModel
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(selectionChanged),
                name: NSTextView.didChangeSelectionNotification, object: nil)
        }

        @objc private func selectionChanged(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView, editor === field?.currentEditor() else { return }
            viewModel?.resumeEditing()
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            viewModel?.query = field.stringValue
        }

        /// Single-line field editors send arrow/Return keys here as no-op
        /// command selectors. Forwarded to the results navigation; anything
        /// else returns false so normal editing behavior is untouched. Escape
        /// returns true: it must not bubble to the root and run twice.
        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.insertTab(_:)):
                return !textView.hasMarkedText() && viewModel?.cycleMode() == true
            case #selector(NSResponder.insertBacktab(_:)):
                return !textView.hasMarkedText() && viewModel?.cycleMode(backwards: true) == true
            case #selector(NSResponder.cancelOperation(_:)):
                guard !textView.hasMarkedText() else { return false }
                onEscape?()
                return true
            case #selector(NSResponder.moveLeft(_:)), #selector(NSResponder.moveRight(_:)):
                guard !textView.hasMarkedText(),
                      NSApp.currentEvent?.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty != false
                else { return false }
                return viewModel?.moveHorizontally(left: commandSelector == #selector(NSResponder.moveLeft(_:))) == true
            case #selector(NSResponder.moveDown(_:)):
                guard !textView.hasMarkedText() else { return false }
                onMoveDown?()
                return true
            case #selector(NSResponder.moveUp(_:)):
                guard !textView.hasMarkedText() else { return false }
                onMoveUp?()
                return true
            case #selector(NSResponder.insertNewline(_:)):
                guard !textView.hasMarkedText() else { return false }
                let modifiers = NSApp.currentEvent?.modifierFlags.intersection([.command, .option, .control, .shift])
                onConfirm?(modifiers == .command)
                return true
            case #selector(NSResponder.selectAll(_:)):
                // Belt-and-braces with PanelSearchField.performKeyEquivalent:
                // handle it here too if the key arrives as a text command.
                textView.selectAll(nil)
                return true
            default:
                return false
            }
        }
    }
}
