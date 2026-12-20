import AppKit
import os

@MainActor
private final class EntryEditorWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command {
            let key = event.charactersIgnoringModifiers?.lowercased()
            if key == "w" {
                performClose(nil)
                return true
            }
            // An agent app has no Edit menu to route field-editor shortcuts.
            if let editor = firstResponder as? NSTextView {
                switch key {
                case "a": editor.selectAll(nil)
                case "x": editor.cut(nil)
                case "c": editor.copy(nil)
                case "v": editor.paste(nil)
                default: return super.performKeyEquivalent(with: event)
                }
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

@MainActor
final class PersonalDictionaryEditor: NSObject, NSWindowDelegate {
    private let store: PersonalDictionaryStore
    private var entry: PersonalDictionaryEntry?
    private var completion: ((Bool) -> Void)?
    private var busy = false
    private var changed = false

    private let direction = NSPopUpButton(frame: .zero, pullsDown: false)
    private let headword = NSTextField()
    private let translation = NSTextField()
    private let note = NSTextField()
    private let reverse = NSButton(checkboxWithTitle: "Also show in reverse lookup", target: nil, action: nil)
    private let message = NSTextField(wrappingLabelWithString: "")
    private lazy var saveButton = NSButton(title: "Save", target: self, action: #selector(save))
    private lazy var cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
    private lazy var removeButton = NSButton(title: "Delete", target: self, action: #selector(remove))
    private lazy var window = makeWindow()

    init(store: PersonalDictionaryStore) {
        self.store = store
    }

    func show(entry: PersonalDictionaryEntry, isSaved: Bool, onClose: @escaping (Bool) -> Void) {
        let window = self.window
        if self.entry == nil {
            self.entry = entry
            completion = onClose
            changed = false
            window.title = isSaved || entry.original != nil ? "Edit translation" : "Add translation"
            direction.selectItem(at: entry.language == .german ? 0 : 1)
            headword.stringValue = entry.headword
            translation.stringValue = entry.translation
            note.stringValue = entry.note ?? ""
            reverse.state = entry.showInReverse ? .on : .off
            removeButton.title = entry.original == nil ? "Delete" : "Restore original"
            removeButton.isHidden = !isSaved
            message.stringValue = ""
            setBusy(false)
            window.makeFirstResponder(entry.original == nil && entry.headword.isEmpty ? headword : translation)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeWindow() -> EntryEditorWindow {
        let window = EntryEditorWindow(contentRect: NSRect(x: 0, y: 0, width: 470, height: 282),
                                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        direction.addItems(withTitles: ["German → English", "English → German"])
        let fields: [(String, NSControl)] = [("Direction", direction), ("Headword", headword),
                                             ("Translation", translation), ("Note (optional)", note)]
        let grid = NSGridView(views: fields.map { title, field in
            field.setAccessibilityLabel(title)
            return [NSTextField(labelWithString: title), field]
        })
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 10
        grid.columnSpacing = 12

        message.textColor = .systemRed
        message.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        saveButton.keyEquivalent = "\r"
        cancelButton.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [removeButton, NSView(), cancelButton, saveButton])
        let content = NSView()
        window.contentView = content
        for view in [grid, reverse, message, buttons] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            reverse.leadingAnchor.constraint(equalTo: translation.leadingAnchor),
            reverse.topAnchor.constraint(equalTo: grid.bottomAnchor, constant: 10),
            message.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            message.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            message.topAnchor.constraint(equalTo: reverse.bottomAnchor, constant: 8),
            message.bottomAnchor.constraint(lessThanOrEqualTo: buttons.topAnchor, constant: -4),
            buttons.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            buttons.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16)
        ])
        window.center()
        return window
    }

    private func setBusy(_ value: Bool) {
        busy = value
        for control in [translation, note, reverse, cancelButton, saveButton, removeButton] as [NSControl] {
            control.isEnabled = !value
        }
        direction.isEnabled = !value && entry?.original == nil
        headword.isEnabled = direction.isEnabled
        window.standardWindowButton(.closeButton)?.isEnabled = !value
    }

    @objc private func save() {
        guard let entry, !busy else { return }
        let word = headword.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = translation.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if word.isEmpty || text.isEmpty {
            showError(word.isEmpty ? "Enter a headword." : "Enter a translation.")
            window.makeFirstResponder(word.isEmpty ? headword : translation)
            return
        }
        let noteText = note.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let draft = PersonalDictionaryEntry(id: entry.id,
                                            language: direction.indexOfSelectedItem == 0 ? .german : .english,
                                            headword: word, translation: text, note: noteText.isEmpty ? nil : noteText,
                                            showInReverse: reverse.state == .on, original: entry.original)
        persist { _ = try await self.store.save(draft) }
    }

    @objc private func remove() {
        guard let entry, !busy, !removeButton.isHidden else { return }
        persist { _ = try await self.store.delete(id: entry.id) }
    }

    private func persist(_ operation: @escaping @MainActor () async throws -> Void) {
        setBusy(true)
        Task {
            do {
                try await operation()
                changed = true
                window.close()
            } catch {
                Logger(subsystem: "com.lucesumbrarum.SmallDictionary", category: "PersonalDictionary")
                    .error("Editor operation failed: \(error.localizedDescription, privacy: .private)")
                setBusy(false)
                showError(error.localizedDescription)
            }
        }
    }

    private func showError(_ text: String) {
        message.stringValue = text
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    @objc private func cancel() {
        guard !busy else { return }
        window.performClose(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !busy }

    func windowWillClose(_ notification: Notification) {
        let callback = completion
        entry = nil
        completion = nil
        busy = false
        callback?(changed)
    }
}
