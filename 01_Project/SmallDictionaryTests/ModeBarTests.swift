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
                        .init(id: 1, text: "Parkbank", tag: "regional", relation: .synonym),
                        .init(id: 2, text: "Sitzbank", tag: nil, relation: .synonym)
                    ]),
                    .init(id: 2, gloss: "Finance", terms: [
                        .init(id: 1, text: "Bankhaus", tag: nil, relation: .synonym),
                        .init(id: 2, text: "Geldhaus", tag: nil, relation: .similar),
                        .init(id: 3, text: "Sparkasse", tag: nil, relation: .similar)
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

    func testSynonymArrowsFollowRowsAndRememberColumnAcrossShortRows() async {
        let model = await model()
        let delegate = SearchField.Coordinator(viewModel: model)
        delegate.onMoveDown = { model.moveSelectionDown() }
        delegate.onMoveUp = { model.moveSelectionUp() }
        let field = PanelSearchField()
        let editor = NSTextView()
        func press(_ selector: Selector, _ expected: String, line: UInt = #line) {
            XCTAssertTrue(delegate.control(field, textView: editor, doCommandBy: selector), line: line)
            XCTAssertEqual(model.footerAction, .copyAndLookUp(expected), line: line)
        }
        let left = #selector(NSResponder.moveLeft(_:)), right = #selector(NSResponder.moveRight(_:))
        let up = #selector(NSResponder.moveUp(_:)), down = #selector(NSResponder.moveDown(_:))
        XCTAssertTrue(model.selectMode(.synonyms))
        press(left, "Parkbank")
        press(up, "Parkbank")
        press(right, "Sitzbank")
        press(down, "Bankhaus")
        press(down, "Sparkasse")
        press(down, "Sparkasse")
        press(right, "Sparkasse")
        press(up, "Bankhaus")
        press(up, "Sitzbank")
        press(right, "Bankhaus")
        press(left, "Sitzbank")
        press(left, "Parkbank")
        press(down, "Bankhaus")
        press(down, "Geldhaus")
        XCTAssertTrue(model.selectMode(.origins))
        XCTAssertFalse(delegate.control(field, textView: editor, doCommandBy: right))
    }

    func testSynonymsFollowWrappingAndClickResetsPreferredColumn() async throws {
        let model = await model()
        XCTAssertTrue(model.selectMode(.synonyms))
        model.moveSelectionDown(width: 150)
        XCTAssertEqual(model.selectedTarget?.text, "Sitzbank")
        model.moveSelectionUp(width: 150)
        XCTAssertEqual(model.selectedTarget?.text, "Parkbank")
        XCTAssertTrue(model.moveHorizontally(left: false))
        model.moveSelectionDown()
        XCTAssertEqual(model.selectedTarget?.text, "Bankhaus")
        model.selectTarget(try XCTUnwrap(model.selectedTargetID))
        model.moveSelectionDown()
        XCTAssertEqual(model.selectedTarget?.text, "Geldhaus")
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
