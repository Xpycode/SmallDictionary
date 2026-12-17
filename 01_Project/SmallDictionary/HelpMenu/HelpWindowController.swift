// Adapted from appHELP for æsh's menu-less agent and bundled articles.
import AppKit
import SwiftUI
import os

@MainActor
final class HelpWindowController: NSObject, NSWindowDelegate {
    private var window: HelpWindow?

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        // Match Settings when opened from the nonactivating lookup panel.
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        // SwiftUI attaches the field during the first layout pass. Focus it
        // after the window becomes key, once the sidebar has also mounted.
        window.contentView?.layoutSubtreeIfNeeded()
        DispatchQueue.main.async { [weak window] in
            guard let window, window.isKeyWindow else { return }
            window.focusSearch()
        }
    }

    func windowWillClose(_ notification: Notification) {
        // Reopening a closed window starts on the first topic, without a stale filter.
        window = nil
    }

    private func makeWindow() -> HelpWindow {
        let content: HelpContent
        do {
            content = try HelpContent(manifest: "help-manifest", in: .main)
        } catch {
            Logger(subsystem: "com.lucesumbrarum.SmallDictionary", category: "Help")
                .error("Could not load Help: \(error.localizedDescription)")
            content = HelpContent(topics: [], windowTitle: "\(AppIdentity.name) Help")
        }

        let window = HelpWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        window.delegate = self
        window.title = content.windowTitle
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentMinSize = NSSize(width: 640, height: 420)
        window.contentView = NSHostingView(rootView: HelpWindowView(
            model: HelpViewModel(content: content), searchField: window.searchField
        ))
        if !content.isEmpty { window.initialFirstResponder = window.searchField }
        window.center()
        return window
    }
}

@MainActor
private final class HelpWindow: NSWindow {
    let searchField = NSSearchField()

    func focusSearch() {
        guard searchField.window === self, makeFirstResponder(searchField) else { return }
        searchField.currentEditor()?.selectAll(nil)
    }

    // LSUIElement has no File or Edit menu to route these key equivalents.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard modifiers == .command else { return super.performKeyEquivalent(with: event) }
        let key = event.charactersIgnoringModifiers?.lowercased()
        switch key {
        case "w": performClose(nil)
        case "f": focusSearch()
        default:
            guard let text = firstResponder as? NSTextView else {
                return super.performKeyEquivalent(with: event)
            }
            switch key {
            case "a": text.selectAll(nil)
            case "c": text.copy(nil)
            case "x" where text.isEditable: text.cut(nil)
            case "v" where text.isEditable: text.paste(nil)
            default: return super.performKeyEquivalent(with: event)
            }
        }
        return true
    }
}
