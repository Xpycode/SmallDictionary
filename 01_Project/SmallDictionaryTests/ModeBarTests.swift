import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

@MainActor
final class ModeBarTests: XCTestCase {
    private struct Fixture: WordInfoProviding {
        let includeTerms: Bool

        func wordInfo(for keys: [WordInfo.Key]) async throws -> [WordInfo] {
            keys.map { key in
                WordInfo(key: key, groups: includeTerms ? [
                    .init(id: 1, gloss: nil, terms: [
                        .init(id: 1, text: "Sitzbank", tag: nil, relation: .synonym)
                    ])
                ] : [], origins: [.init(id: 1, text: "Uncertain.", sourceTitle: "Bank")])
            }
        }
    }

    private func model(includeTerms: Bool = true) async -> LookupViewModel {
        _ = NSApplication.shared
        let model = LookupViewModel(
            store: DictionaryStore(), wordInfoProvider: Fixture(includeTerms: includeTerms),
            pasteboard: .withUniqueName(), sleep: { _ in },
            lookup: { _ in .loaded([LookupResult(lang: .german, headword: "Bank",
                                                  translations: ["bench"], maxScore: nil, relImportance: nil)]) }
        )
        model.query = "Bank"
        await model.searchTask?.value
        await model.wordInfoTask?.value
        return model
    }

    func testEditorTabsSkipDisabledModeAndPassThroughWithoutBar() async {
        let model = await model(includeTerms: false)
        let delegate = SearchField.Coordinator(viewModel: model)
        let field = PanelSearchField()
        let editor = NSTextView()
        let tab = #selector(NSResponder.insertTab(_:))
        let backtab = #selector(NSResponder.insertBacktab(_:))
        XCTAssertTrue(delegate.control(field, textView: editor, doCommandBy: tab))
        XCTAssertEqual(model.mode, .origins)
        XCTAssertTrue(delegate.control(field, textView: editor, doCommandBy: backtab))
        XCTAssertEqual(model.mode, .translations)
        XCTAssertFalse(delegate.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveLeft(_:))))
        model.reset()
        XCTAssertFalse(delegate.control(field, textView: editor, doCommandBy: tab))
        XCTAssertFalse(delegate.control(field, textView: editor, doCommandBy: backtab))
    }

    func testCommandNumbersRequireAvailableModeAndExactModifiers() async throws {
        let model = await model()
        let field = PanelSearchField()
        field.modeModel = model
        func press(_ digit: String, _ flags: NSEvent.ModifierFlags = .command) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: 0, context: nil, characters: digit, charactersIgnoringModifiers: digit,
                isARepeat: false, keyCode: 18))
            return field.performKeyEquivalent(with: event)
        }
        XCTAssertFalse(try press("2", [.command, .shift]))
        XCTAssertFalse(try press("3", []))
        XCTAssertTrue(try press("2"))
        XCTAssertEqual(model.mode, .synonyms)
        XCTAssertTrue(try press("3"))
        XCTAssertEqual(model.mode, .origins)
        XCTAssertTrue(try press("1"))
        XCTAssertEqual(model.mode, .translations)
        let partial = await self.model(includeTerms: false)
        field.modeModel = partial
        XCTAssertFalse(try press("2"))
        partial.reset()
        XCTAssertFalse(try press("1"))
    }

    func testNativeModeActionPreservesFirstResponderAndSelection() async throws {
        let model = await model()
        // Local responder chain only. Never order the panel on screen or post events.
        let panel = LookupPanel(contentRect: CGRect(x: 0, y: 0, width: 320, height: 100))
        let field = PanelSearchField(frame: CGRect(x: 0, y: 50, width: 320, height: 30))
        field.stringValue = model.query
        panel.contentView?.addSubview(field)
        let button = ModeButton(frame: CGRect(x: 0, y: 0, width: 100, height: PanelPresentation.modeBarHeight))
        let generation = model.presentation.generation
        button.configure(mode: .synonyms, selected: false, enabled: true) {
            model.selectMode(.synonyms, generation: generation)
        }
        panel.contentView?.addSubview(button)
        XCTAssertFalse(button.acceptsFirstResponder)
        XCTAssertTrue(panel.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor())
        let range = NSRange(location: 1, length: 2)
        editor.selectedRange = range
        button.performClick(nil)
        XCTAssertEqual(model.mode, .synonyms)
        XCTAssertTrue(panel.firstResponder === editor)
        XCTAssertEqual(editor.selectedRange, range)
        XCTAssertEqual(editor.string, model.query)
        XCTAssertFalse(panel.isVisible)
        model.reset()
        model.query = "Bank"
        await model.searchTask?.value
        await model.wordInfoTask?.value
        button.performClick(nil)
        XCTAssertEqual(model.mode, .translations)
    }

    func testSelectionAndDisabledStateReachNativeButtons() async {
        _ = NSApplication.shared
        let button = ModeButton(frame: .zero)
        button.configure(mode: .translations, selected: true, enabled: true) {}
        XCTAssertTrue(button.isAccessibilitySelected())
        XCTAssertEqual(button.accessibilityLabel(), "Translations")
        button.configure(mode: .synonyms, selected: false, enabled: false) { XCTFail("Disabled mode activated") }
        XCTAssertFalse(button.isAccessibilitySelected())
        XCTAssertFalse(button.isEnabled)
        XCTAssertFalse(button.isAccessibilityEnabled())
        button.performClick(nil)
    }
}
