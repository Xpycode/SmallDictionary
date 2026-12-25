import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

@MainActor
final class PersonalDictionaryActionTests: XCTestCase {
    private func missRequest(_ spelling: String) -> PersonalEditorRequest {
        .init(entry: .init(language: .german, headword: spelling, translation: "", showInReverse: true),
              isSaved: false, miss: .init(spelling: spelling, generation: 42))
    }

    private func controls(in view: NSView) -> [NSControl] {
        [view].compactMap { $0 as? NSControl } + view.subviews.flatMap { controls(in: $0) }
    }

    func testMissRequiresExplicitLanguageAndReturnsOnceAfterSave() async throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = PersonalDictionaryStore(databaseURL: folder.appending(path: "entries.sqlite3"))
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        let editor = PersonalDictionaryEditor(store: store)
        var returns = 0
        var saves: [PersonalDictionaryEntry] = []
        editor.onChange = { XCTFail("Miss should only refresh once") }
        editor.onMissSaved = { miss, entry in
            XCTAssertEqual(miss.generation, 42)
            saves.append(entry)
        }
        await editor.prepare(request: missRequest("garden"), onClose: { returns += 1 })?.value
        let views = controls(in: try XCTUnwrap(editor.window.contentView))
        let language = try XCTUnwrap(views.compactMap { $0 as? NSSegmentedControl }.first)
        let english = try XCTUnwrap(views.first { $0.accessibilityLabel() == "English" } as? NSTextField)
        let german = try XCTUnwrap(views.first { $0.accessibilityLabel() == "German" } as? NSTextField)
        let options = try XCTUnwrap(views.compactMap { $0 as? NSPopUpButton }.first)
        let save = try XCTUnwrap(views.compactMap { $0 as? NSButton }.first { $0.title == "Save" })
        XCTAssertEqual(language.selectedSegment, -1)
        XCTAssertFalse(save.isEnabled)
        XCTAssertEqual(english.stringValue, "")
        XCTAssertEqual(german.stringValue, "")
        XCTAssertEqual(options.indexOfSelectedItem, 0)
        language.selectedSegment = 0
        XCTAssertTrue(language.sendAction(language.action, to: language.target))
        XCTAssertEqual(english.stringValue, "garden")
        XCTAssertEqual(german.stringValue, "")
        german.stringValue = "Garten"
        language.selectedSegment = 1
        XCTAssertTrue(language.sendAction(language.action, to: language.target))
        XCTAssertEqual(german.stringValue, "garden")
        XCTAssertEqual(english.stringValue, "Garten")
        language.selectedSegment = 0
        XCTAssertTrue(language.sendAction(language.action, to: language.target))
        save.performClick(nil)
        await editor.writeTask?.value
        XCTAssertEqual(returns, 1)
        XCTAssertEqual(saves.count, 1)
        XCTAssertEqual(saves.first?.language, .english)
        XCTAssertEqual(saves.first?.showInReverse, true)

        await editor.prepare(request: missRequest("Baum"), onClose: { returns += 1 })?.value
        XCTAssertEqual(language.selectedSegment, -1)
        language.selectedSegment = 1
        XCTAssertTrue(language.sendAction(language.action, to: language.target))
        XCTAssertEqual(german.stringValue, "Baum")
        XCTAssertEqual(english.stringValue, "")
        english.stringValue = "tree"
        options.selectItem(at: 1)
        save.performClick(nil)
        await editor.writeTask?.value
        XCTAssertEqual(returns, 2)
        XCTAssertEqual(saves.count, 2)
        XCTAssertEqual(saves.last?.headword, "tree")
        XCTAssertEqual(saves.last?.showInReverse, false)
    }

    func testMissSurvivesFailedSaveToggleAndCompetingRequestUntilCancel() async throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = PersonalDictionaryStore(databaseURL: folder.appending(path: "entries.sqlite3"))
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        try await store.save(.init(language: .german, headword: "Garten", translation: "garden", showInReverse: true))
        let editor = PersonalDictionaryEditor(store: store)
        editor.onMissSaved = { _, _ in XCTFail("Duplicate must fail") }
        var returns = 0
        await editor.prepare(request: missRequest("garden"), onClose: { returns += 1 })?.value
        let views = controls(in: try XCTUnwrap(editor.window.contentView))
        let language = try XCTUnwrap(views.compactMap { $0 as? NSSegmentedControl }.first)
        let german = try XCTUnwrap(views.first { $0.accessibilityLabel() == "German" } as? NSTextField)
        language.selectedSegment = 0
        XCTAssertTrue(language.sendAction(language.action, to: language.target))
        german.stringValue = "Garten"
        let buttons = views.compactMap { $0 as? NSButton }
        try XCTUnwrap(buttons.first { $0.title == "Save" }).performClick(nil)
        await editor.writeTask?.value
        XCTAssertEqual(returns, 0)
        XCTAssertTrue(german.isEnabled)
        let toggle = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: .control, timestamp: 0, windowNumber: 0, context: nil,
            characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48))
        editor.window.sendEvent(toggle)
        XCTAssertEqual(returns, 1)
        await editor.prepare(request: missRequest("another"), onClose: {})?.value
        XCTAssertEqual(german.stringValue, "Garten")
        XCTAssertEqual(language.selectedSegment, 0)
        try XCTUnwrap(buttons.first { $0.title == "Cancel" }).performClick(nil)
        XCTAssertEqual(returns, 2)
        await editor.prepare(request: nil, onClose: {})?.value
        XCTAssertEqual(german.stringValue, "Garten")
        let detail = try XCTUnwrap((editor.window.contentView as? NSSplitView)?.arrangedSubviews.last)
        let grid = try XCTUnwrap(detail.subviews.compactMap { $0 as? NSGridView }.first)
        XCTAssertTrue(grid.row(at: 0).isHidden)
    }

    func testLookupOptionsFitsEditor() throws {
        _ = NSApplication.shared
        let store = PersonalDictionaryStore(databaseURL: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let editor = PersonalDictionaryEditor(store: store)
        let content = try XCTUnwrap(editor.window.contentView)
        content.layoutSubtreeIfNeeded()
        let detail = try XCTUnwrap((content as? NSSplitView)?.arrangedSubviews.last)
        let options = try XCTUnwrap(detail.subviews.compactMap { $0 as? NSGridView }.first?.cell(atColumnIndex: 1, rowIndex: 4).contentView as? NSPopUpButton)
        let frame = options.convert(options.bounds, to: detail)
        XCTAssertLessThanOrEqual(frame.maxX, detail.bounds.maxX - 18)
        XCTAssertGreaterThanOrEqual(frame.width, options.intrinsicContentSize.width - 1)
        XCTAssertLessThan(frame.minX, detail.bounds.midX)
    }

    func testBrowseFilterSelectSaveAndDeleteWithoutOpeningWindow() async throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = PersonalDictionaryStore(databaseURL: folder.appending(path: "entries.sqlite3"))
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        let pair = PersonalDictionaryEntry(language: .english, headword: "outage", translation: "Ausfall", note: "network")
        try await store.save(pair)
        try await store.save(.init(language: .german, headword: "Haus", translation: "house"))
        let editor = PersonalDictionaryEditor(store: store)
        var returnsToLookup = 0
        await editor.prepare(request: nil, onClose: { returnsToLookup += 1 })?.value
        func descendants(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(descendants)
        }
        let controls = descendants(try XCTUnwrap(editor.window.contentView))
        let table = try XCTUnwrap(controls.compactMap { $0 as? NSTableView }.first)
        let search = try XCTUnwrap(controls.compactMap { $0 as? NSSearchField }.first)
        let translation = try XCTUnwrap(controls.compactMap { $0 as? NSTextField }.first { $0.accessibilityLabel() == "German" })
        XCTAssertEqual(table.numberOfRows, 2)
        editor.window.contentView?.layoutSubtreeIfNeeded()
        for row in 0..<table.numberOfRows {
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView)
            cell.layoutSubtreeIfNeeded()
            let label = try XCTUnwrap(cell.textField)
            let labelFrame = label.convert(label.bounds, to: table)
            XCTAssertLessThan(labelFrame.height, table.rowHeight)
            XCTAssertEqual(labelFrame.midY, table.rect(ofRow: row).midY, accuracy: 1)
        }
        search.stringValue = "network"
        editor.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertEqual(translation.stringValue, "Ausfall")
        translation.stringValue = "Stromausfall"
        func press(_ title: String) throws {
            let button = try XCTUnwrap(controls.compactMap { $0 as? NSButton }.first { $0.title == title })
            button.performClick(nil)
        }
        let toggle = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: .control, timestamp: 0, windowNumber: 0, context: nil,
            characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48))
        let panel = LookupPanel(contentRect: .zero)
        var opens = 0
        panel.onPersonalDictionary = { opens += 1 }
        panel.sendEvent(toggle)
        XCTAssertEqual(opens, 1)
        editor.window.sendEvent(toggle)
        XCTAssertEqual(returnsToLookup, 1)
        await editor.prepare(request: nil, onClose: {})?.value
        XCTAssertEqual(translation.stringValue, "Stromausfall")
        let save = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
            characters: "s", charactersIgnoringModifiers: "s", isARepeat: false, keyCode: 1))
        XCTAssertTrue(editor.window.performKeyEquivalent(with: save))
        await editor.writeTask?.value
        let saved = try await store.entries()
        XCTAssertEqual(saved.first?.id, pair.id)
        XCTAssertEqual(saved.first?.translation, "Stromausfall")
        XCTAssertEqual(saved.first?.showInReverse, false)
        XCTAssertEqual(table.numberOfRows, 2)
        try press("Delete")
        await editor.writeTask?.value
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertEqual(translation.stringValue, "Haus")
        try press("Add Entry…")
        XCTAssertEqual(translation.stringValue, "")
        let english = try XCTUnwrap(controls.compactMap { $0 as? NSTextField }.first { $0.accessibilityLabel() == "English" })
        let options = try XCTUnwrap(controls.compactMap { $0 as? NSPopUpButton }.first)
        XCTAssertEqual(options.indexOfSelectedItem, 0)
        english.stringValue = "garden"
        translation.stringValue = "Garten"
        try press("Save")
        await editor.writeTask?.value
        let additions = try await store.entries()
        let added = try XCTUnwrap(additions.first)
        XCTAssertTrue(added.showInReverse)
        options.selectItem(at: 2)
        try press("Save")
        await editor.writeTask?.value
        let oneWay = try await store.entries()
        XCTAssertEqual(oneWay.first?.headword, "Garten")
        XCTAssertEqual(oneWay.first?.language, .german)
        XCTAssertEqual(oneWay.first?.showInReverse, false)
        try press("Delete")
        await editor.writeTask?.value
        let override = PersonalDictionaryEntry(language: .english, headword: "outage", translation: "Störung",
            original: .init(language: .english, headword: "outage", translation: "Ausfall"))
        try await store.save(override)
        await editor.prepare(request: .init(entry: override, isSaved: true), onClose: {})?.value
        try press("Restore original")
        await editor.writeTask?.value
        let remaining = try await store.entries()
        XCTAssertFalse(remaining.contains { $0.id == override.id })
        XCTAssertEqual(table.numberOfRows, 1)

    }

    func testMenuUsesCurrentQueryAndOriginalIdentityForReverseResult() async throws {
        let board = NSPasteboard(name: .init(UUID().uuidString))
        defer { board.releaseGlobally() }
        let entry = PersonalDictionaryEntry(language: .english, headword: "outage",
                                            translation: "Ausfall", note: "service", showInReverse: true)
        var reverse = LookupResult(lang: .german, headword: "Ausfall", translations: ["outage", "failure"],
                                   maxScore: nil, relImportance: nil)
        reverse.personalEntries = ["outage": entry]
        let page = LookupPage.loaded([reverse])
        let store = DictionaryStore(databaseURL: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let model = LookupViewModel(store: store, pasteboard: board, debounceInterval: .zero,
                                    lookup: { ["Ausfall", "Aus"].contains($0) ? page : .noMatch })
        model.query = "Ausfall"
        await model.searchTask?.value
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "Ausfall")
        XCTAssertEqual(model.editPersonalRequest?.entry, entry)
        XCTAssertEqual(model.editPersonalRequest?.isSaved, true)

        model.selectTarget(try XCTUnwrap(model.presentation.selectableTargets.last?.id))
        let edit = try XCTUnwrap(model.editPersonalRequest)
        XCTAssertEqual(edit.entry.original, .init(language: .german, headword: "Ausfall", translation: "failure"))
        XCTAssertFalse(edit.isSaved)

        model.query = "Aus"
        await model.searchTask?.value
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "Aus")
        model.selectTarget(try XCTUnwrap(model.presentation.selectableTargets.first?.id))
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "Ausfall")

        model.query = "new word"
        XCTAssertNil(model.editPersonalRequest)
        XCTAssertEqual(model.addPersonalRequest.entry.headword, "new word")
        await model.searchTask?.value
        XCTAssertNil(model.editPersonalRequest)
        XCTAssertTrue(model.addPersonalRequest.entry.showInReverse)
    }
}
