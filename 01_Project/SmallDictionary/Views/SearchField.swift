import AppKit
import SwiftUI

/// Focused text entry for the lookup panel: an NSTextField wrapped in
/// NSViewRepresentable (house rule: interactive text controls are AppKit
/// views). Typing feeds `viewModel.query` live through the field delegate —
/// no Return needed. Escape is deliberately NOT intercepted here so the
/// panel (wave 4) can handle it at the window level.
struct SearchField: NSViewRepresentable {

    let viewModel: LookupViewModel

    // MARK: - NSViewRepresentable

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = "Look up a word"
        field.bezelStyle = .roundedBezel
        field.focusRingType = .exterior
        field.font = .systemFont(ofSize: 13)
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        field.stringValue = viewModel.query
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.viewModel = viewModel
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
    /// without a first responder on this field are left alone; when reset()
    /// triggers a SwiftUI update on a re-summon, this also restores focus.
    private func keepFieldFocused(_ field: NSTextField) {
        guard let window = field.window else { return }
        if field.currentEditor() == nil && window.firstResponder !== field {
            window.makeFirstResponder(field)
        }
    }

    // MARK: - Coordinator

    /// Forwards live text changes to the view model. @MainActor per house
    /// style: AppKit delivers delegate messages on the main thread.
    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var viewModel: LookupViewModel?

        init(viewModel: LookupViewModel?) {
            self.viewModel = viewModel
            super.init()
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            viewModel?.query = field.stringValue
        }
    }
}
