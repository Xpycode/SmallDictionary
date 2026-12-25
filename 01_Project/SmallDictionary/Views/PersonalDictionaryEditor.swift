import AppKit
import os

@MainActor
private final class EntryEditorWindow: NSWindow {
    var returnToLookup: (() -> Void)?
    var saveEntry: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, PersonalDictionaryShortcut.matches(event),
           performKeyEquivalent(with: event) { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if PersonalDictionaryShortcut.matches(event), let returnToLookup {
            if !event.isARepeat { returnToLookup() }
            return true
        }
        if modifiers == .command {
            let key = event.charactersIgnoringModifiers?.lowercased()
            if key == "s", let saveEntry {
                if !event.isARepeat { saveEntry() }
                return true
            }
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
final class PersonalDictionaryEditor: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private let store: PersonalDictionaryStore
    private var entry: PersonalDictionaryEntry?
    private var completion: (() -> Void)?
    private var busy = false
    private var miss: PersonalMiss?
    private lazy var wordLanguage = NSSegmentedControl(labels: ["English", "German"], trackingMode: .selectOne,
                                                       target: self, action: #selector(chooseLanguage))
    private var languageRow: NSGridRow?
    var onMissSaved: ((PersonalMiss, PersonalDictionaryEntry) -> Void)?
    var onChange: (() -> Void)?

    private let lookupOptions = NSPopUpButton(frame: .zero, pullsDown: false)
    private let english = NSTextField()
    private let german = NSTextField()
    private let note = NSTextField()
    private let message = NSTextField(wrappingLabelWithString: "")
    private lazy var saveButton = NSButton(title: "Save", target: self, action: #selector(save))
    private lazy var cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
    private lazy var removeButton = NSButton(title: "Delete", target: self, action: #selector(remove))
    private(set) lazy var window: NSWindow = makeWindow()

    init(store: PersonalDictionaryStore) {
        self.store = store
    }

    private let search = NSSearchField()
    private let table = NSTableView()
    private let listStatus = NSTextField(labelWithString: "")
    private let detail = NSView()
    private var saved: [PersonalDictionaryEntry] = []
    private var visible: [PersonalDictionaryEntry] = []
    private var syncingSelection = false
    private var isSaved = false
    private var loading: Task<Void, Never>?

    func show(request: PersonalEditorRequest?, onClose: @escaping () -> Void) {
        let window = self.window
        let opening = completion == nil
        prepare(request: request, onClose: onClose)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if miss != nil && wordLanguage.selectedSegment == -1 {
            window.makeFirstResponder(wordLanguage)
        } else if opening || request != nil {
            window.makeFirstResponder(request == nil ? search : (english.isEnabled && (english.stringValue.isEmpty || !german.isEnabled) ? english : german))
        }
    }

    private(set) var writeTask: Task<Void, Never>?

    @discardableResult
    func prepare(request: PersonalEditorRequest?, onClose: @escaping () -> Void) -> Task<Void, Never>? {
        _ = window
        let opening = completion == nil
        if opening {
            completion = onClose
            display(nil, saved: false)
            search.stringValue = ""
        }
        if let miss, request?.miss == miss { return loading }
        if opening || (request != nil && canNavigate()) {
            loading?.cancel()
            if let request {
                search.stringValue = ""
                display(request.entry, saved: request.isSaved, miss: request.miss)
            }
            loading = Task {
                do {
                    let entries = try await store.entries()
                    guard !Task.isCancelled else { return }
                    saved = entries
                    reloadList()
                    if request == nil && entry == nil {
                        display(visible.first, saved: !visible.isEmpty)
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    showError(error.localizedDescription)
                }
            }
        }
        return loading
    }

    private func display(_ item: PersonalDictionaryEntry?, saved: Bool, miss: PersonalMiss? = nil) {
        self.miss = miss
        languageRow?.isHidden = miss == nil
        wordLanguage.selectedSegment = -1
        var item = item
        if miss != nil {
            item?.headword = ""
            item?.translation = ""
            item?.showInReverse = true
        }
        entry = item
        isSaved = saved
        let englishFirst = item?.language == .english
        english.stringValue = (englishFirst ? item?.headword : item?.translation) ?? ""
        german.stringValue = (englishFirst ? item?.translation : item?.headword) ?? ""
        note.stringValue = item?.note ?? ""
        lookupOptions.selectItem(at: item.map(optionIndex) ?? 0)
        // A bundled override always applies in the original lookup direction.
        lookupOptions.item(at: 1)?.isEnabled = item?.original?.language != .german
        lookupOptions.item(at: 2)?.isEnabled = item?.original?.language != .english
        removeButton.title = item?.original == nil ? "Delete" : "Restore original"
        removeButton.isHidden = !saved
        message.textColor = .secondaryLabelColor
        message.stringValue = miss.map { "Choose the language of “\($0.spelling)”." } ?? ""
        setBusy(false)
        syncSelection()
    }

    @objc private func chooseLanguage() {
        guard let miss, var item = entry, !busy, wordLanguage.selectedSegment >= 0 else { return }
        let language: DictionaryLanguage = wordLanguage.selectedSegment == 0 ? .english : .german
        if item.headword.isEmpty {
            message.stringValue = ""
            item.headword = miss.spelling
            (language == .english ? english : german).stringValue = miss.spelling
        } else if item.language != language {
            // Keep any corrections and translation when the user changes sides.
            let previousEnglish = english.stringValue
            english.stringValue = german.stringValue
            german.stringValue = previousEnglish
        }
        item.language = language
        entry = item
        setBusy(false)
        window.makeFirstResponder(language == .english ? german : english)
    }

    private func reloadList() {
        let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        visible = saved.filter { item in
            query.isEmpty || [item.headword, item.translation, item.note ?? ""].contains {
                $0.localizedStandardContains(query)
            }
        }
        syncingSelection = true
        table.reloadData()
        syncingSelection = false
        syncSelection()
        listStatus.stringValue = visible.isEmpty ? (saved.isEmpty ? "No saved entries" : "No matching entries") : ""
    }

    private func syncSelection() {
        syncingSelection = true
        defer { syncingSelection = false }
        if let index = visible.firstIndex(where: { $0.id == entry?.id }) {
            table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            table.scrollRowToVisible(index)
        } else { table.deselectAll(nil) }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard notification.object as? NSSearchField === search else { return }
        reloadList()
        if !dirty && !busy && (entry == nil || isSaved) && !visible.contains(where: { $0.id == entry?.id }) {
            display(visible.first, saved: !visible.isEmpty)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { visible.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = visible[row]
        let label = NSTextField(labelWithString: item.headword + " → " + item.translation)
        label.lineBreakMode = .byTruncatingTail
        let language = item.language == .german ? "German → English" : "English → German"
        label.toolTip = language
        label.setAccessibilityLabel(label.stringValue + ", " + language)
        let cell = NSTableCellView()
        cell.textField = label
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor)
        ])
        return cell
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        syncingSelection || canNavigate()
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !syncingSelection, visible.indices.contains(table.selectedRow) else { return }
        display(visible[table.selectedRow], saved: true)
    }

    private var dirty: Bool {
        guard let entry else { return false }
        let englishFirst = entry.language == .english
        return english.stringValue != (englishFirst ? entry.headword : entry.translation)
            || german.stringValue != (englishFirst ? entry.translation : entry.headword)
            || note.stringValue != (entry.note ?? "") || lookupOptions.indexOfSelectedItem != optionIndex(entry)
    }

    private func optionIndex(_ entry: PersonalDictionaryEntry) -> Int {
        entry.showInReverse ? 0 : (entry.language == .english ? 1 : 2)
    }

    private func canNavigate() -> Bool {
        guard !busy else { return false }
        if let miss, wordLanguage.selectedSegment == -1 {
            showError("Choose the language of “\(miss.spelling)” or cancel first.")
            return false
        }
        guard miss == nil, !dirty else {
            showError("Save or cancel your changes first.")
            return false
        }
        return true
    }

    @objc private func addEntry() {
        guard canNavigate() else { return }
        search.stringValue = ""
        reloadList()
        display(.init(language: .english, headword: "", translation: "", showInReverse: true), saved: false)
        window.makeFirstResponder(english)
    }

    private func makeWindow() -> EntryEditorWindow {
        let window = EntryEditorWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 390),
                                      styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Personal Dictionary"
        window.contentMinSize = NSSize(width: 710, height: 300)
        window.returnToLookup = { [weak self] in
            guard let self, !self.busy else { return }
            self.window.orderOut(nil)
            self.completion?()
        }
        window.saveEntry = { [weak self] in self?.save() }
        saveButton.toolTip = "Save entry (Command-S)"
        window.delegate = self
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        lookupOptions.addItems(withTitles: ["Both languages", "English → German only", "German → English only"])
        lookupOptions.menu?.autoenablesItems = false
        lookupOptions.controlSize = .small
        let fields: [(String, NSControl)] = [("Word language", wordLanguage),
                                             ("English", english), ("German", german),
                                             ("Note (optional)", note), ("Lookup options", lookupOptions)]
        let grid = NSGridView(views: fields.map { title, field in
            field.setAccessibilityLabel(title)
            return [NSTextField(labelWithString: title), field]
        })
        languageRow = grid.row(at: 0)
        languageRow?.isHidden = true
        wordLanguage.nextKeyView = english
        grid.column(at: 0).width = 104
        english.nextKeyView = german
        german.nextKeyView = note
        note.nextKeyView = lookupOptions
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 10
        grid.columnSpacing = 12

        message.maximumNumberOfLines = 2
        message.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        saveButton.keyEquivalent = "\r"
        cancelButton.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [removeButton, NSView(), cancelButton, saveButton])
        let content = detail
        let split = NSSplitView()
        split.isVertical = true
        split.dividerStyle = .thin
        window.contentView = split
        let sidebar = NSView()
        split.addArrangedSubview(sidebar)
        split.addArrangedSubview(content)
        sidebar.widthAnchor.constraint(greaterThanOrEqualToConstant: 205).isActive = true
        content.widthAnchor.constraint(greaterThanOrEqualToConstant: 415).isActive = true
        split.setHoldingPriority(.defaultHigh, forSubviewAt: 0)
        split.setPosition(280, ofDividerAt: 0)
        search.placeholderString = "Search entries"
        search.setAccessibilityLabel("Search personal entries")
        search.delegate = self
        let column = NSTableColumn(identifier: .init("pair"))
        table.addTableColumn(column)
        table.headerView = nil
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.usesAlternatingRowBackgroundColors = false
        table.rowHeight = 28
        table.delegate = self
        table.dataSource = self
        table.setAccessibilityLabel("Saved entries")
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = table
        let add = NSButton(title: "Add Entry…", target: self, action: #selector(addEntry))
        add.keyEquivalent = "n"
        add.keyEquivalentModifierMask = .command
        for view in [search, scroll, listStatus, add] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            sidebar.addSubview(view)
        }
        listStatus.textColor = .secondaryLabelColor
        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 14),
            search.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 12),
            search.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: add.topAnchor, constant: -8),
            listStatus.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            listStatus.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
            add.leadingAnchor.constraint(equalTo: search.leadingAnchor),
            add.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -12)
        ])
        for view in [grid, message, buttons] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            message.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            message.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            message.topAnchor.constraint(equalTo: grid.bottomAnchor, constant: 8),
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
        wordLanguage.isEnabled = !value && miss != nil
        cancelButton.isEnabled = !value && entry != nil
        for control in [english, german, note, lookupOptions, saveButton, removeButton] as [NSControl] {
            control.isEnabled = !value && entry != nil && (miss == nil || wordLanguage.selectedSegment >= 0)
        }
        if entry?.original?.language == .english { english.isEnabled = false }
        if entry?.original?.language == .german { german.isEnabled = false }
        window.standardWindowButton(.closeButton)?.isEnabled = !value
    }

    @objc private func save() {
        guard let entry, saveButton.isEnabled, !busy else { return }
        let englishWord = english.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let germanWord = german.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !englishWord.isEmpty, !germanWord.isEmpty else {
            showError(englishWord.isEmpty ? "Enter the English word or phrase." : "Enter the German word or phrase.")
            window.makeFirstResponder(englishWord.isEmpty ? english : german)
            return
        }
        let source: DictionaryLanguage
        switch lookupOptions.indexOfSelectedItem {
        case 1: source = .english
        case 2: source = .german
        default: source = entry.language
        }
        let noteText = note.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let draft = PersonalDictionaryEntry(id: entry.id, language: source,
                                            headword: source == .english ? englishWord : germanWord,
                                            translation: source == .english ? germanWord : englishWord,
                                            note: noteText.isEmpty ? nil : noteText,
                                            showInReverse: lookupOptions.indexOfSelectedItem == 0, original: entry.original)
        persist { try await self.store.save(draft) }
    }

    @objc private func remove() {
        guard let entry, !busy, !removeButton.isHidden else { return }
        persist { try await self.store.delete(id: entry.id); return nil }
    }

    private func persist(_ operation: @escaping @MainActor () async throws -> PersonalDictionaryEntry?) {
        setBusy(true)
        writeTask = Task {
            do {
                let updated = try await operation()
                if let miss, let updated {
                    onMissSaved?(miss, updated)
                    finishMiss()
                    return
                }
                onChange?()
                saved.removeAll { $0.id == entry?.id || $0.id == updated?.id }
                if let updated { saved.insert(updated, at: 0); search.stringValue = "" }
                reloadList()
                let next = updated ?? visible.first
                display(next, saved: next != nil)
            } catch {
                Logger(subsystem: "com.lucesumbrarum.SmallDictionary", category: "PersonalDictionary")
                    .error("Editor operation failed: \(error.localizedDescription, privacy: .private)")
                setBusy(false)
                showError(error.localizedDescription)
            }
        }
    }

    private func showError(_ text: String) {
        message.textColor = .systemRed
        message.stringValue = text
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    @objc private func cancel() {
        guard !busy else { return }
        if miss != nil {
            finishMiss()
            return
        }
        let previous = saved.first { $0.id == entry?.id } ?? visible.first
        display(previous, saved: previous != nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if miss != nil && !dirty { return !busy }
        return canNavigate()
    }

    // A reused, already hidden window may not emit another will-close notification.
    private func finishMiss() {
        window.orderOut(nil)
        finishSession()
    }

    func windowWillClose(_ notification: Notification) {
        finishSession()
    }

    private func finishSession() {
        loading?.cancel()
        saved = []
        visible = []
        let callback = completion
        entry = nil
        miss = nil
        completion = nil
        busy = false
        callback?()
    }
}
