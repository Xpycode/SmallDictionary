import AppKit
import XCTest
@testable import SmallDictionaryTestSupport

@MainActor
final class ResultScrollTests: XCTestCase {
    private actor Pages {
        var answers: [LookupPage]
        init(_ answers: [LookupPage]) { self.answers = answers }
        func next() -> LookupPage { answers.isEmpty ? .databaseUnavailable : answers.removeFirst() }
    }

    private let words = ["house", String(repeating: "long translation ", count: 8)]
        + (1...12).map { "word \($0)" }

    /// Follow the first translation while a different row is at the top of the viewport.
    private func roundTrip(returning changed: [String]? = nil, insideLongRow: Bool = false) async throws -> LookupViewModel {
        func hit(_ headword: String, _ words: [String]) -> LookupPage {
            .loaded([LookupResult(lang: .german, headword: headword, translations: words,
                                  maxScore: nil, relImportance: nil)])
        }
        let pages = Pages([hit("Haus", words), hit("house", ["Haus"]), hit("Haus", changed ?? words)])
        let url = try XCTUnwrap(Bundle(for: ResultScrollTests.self).url(forResource: "fixture", withExtension: "sqlite3"))
        let model = LookupViewModel(store: DictionaryStore(databaseURL: url), pasteboard: .withUniqueName(),
                                    sleep: { _ in }, lookup: { _ in await pages.next() })
        model.query = "Haus"
        await model.searchTask?.value
        let scroll = ResultScrollView.make()
        defer { withExtendedLifetime(scroll) {} }
        scroll.frame = CGRect(x: 0, y: 0, width: 400, height: 130)
        scroll.render(model, width: 400)
        scroll.layoutSubtreeIfNeeded()
        let old = model.presentation
        let text = insideLongRow ? words[1] : "word 5"
        let row = try XCTUnwrap(PanelPresentation.layout(old, width: 400).targets.first { $0.target.text == text })
        let offset: CGFloat = insideLongRow ? row.frame.height - 12 : 7
        scroll.contentView.scroll(to: CGPoint(x: 0, y: row.frame.minY + offset))
        let anchor = try XCTUnwrap(model.captureAnchor?(old))
        XCTAssertEqual(anchor.location.text, text)
        XCTAssertEqual(anchor.offset, offset, accuracy: 0.5)
        XCTAssertTrue(model.lookUpSelectedWord())
        await model.searchTask?.value
        XCTAssertTrue(model.goBack())
        await model.searchTask?.value
        XCTAssertNil(model.captureAnchor?(model.presentation))
        XCTAssertEqual(model.selectedTarget?.text, "house")
        return model
    }

    func testBackUsesFreshFramesOnceAndDoesNotRevealOffscreenSelection() async throws {
        let model = try await roundTrip(returning: ["new"] + words)
        let scroll = ResultScrollView.make()
        scroll.frame = CGRect(x: 0, y: 0, width: 608, height: 130)
        scroll.render(model, width: 608)
        scroll.layoutSubtreeIfNeeded()
        let layout = PanelPresentation.layout(model.presentation, width: 608)
        let row = try XCTUnwrap(layout.targets.first { $0.target.text == "word 5" })
        XCTAssertEqual(scroll.contentView.bounds.minY, row.frame.minY + 7, accuracy: 0.5)
        XCTAssertNil(scroll.pendingReveal)
        XCTAssertNil(model.takeRestoration(for: model.presentation))
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 20))
        scroll.render(model, width: 608)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, 20, accuracy: 0.5)
    }

    func testReflowKeepsShortenedAnchorVisible() async throws {
        let model = try await roundTrip(insideLongRow: true)
        let scroll = ResultScrollView.make()
        scroll.frame = CGRect(x: 0, y: 0, width: 608, height: 130)
        scroll.render(model, width: 608)
        scroll.layoutSubtreeIfNeeded()
        let row = PanelPresentation.layout(model.presentation, width: 608).targets[1]
        XCTAssertEqual(scroll.contentView.bounds.minY, row.frame.minY, accuracy: 0.5)
    }

    func testShortenedPageClampsToBottom() async throws {
        let model = try await roundTrip(returning: Array(words.prefix(7)))
        let scroll = ResultScrollView.make()
        scroll.frame = CGRect(x: 0, y: 0, width: 400, height: 130)
        scroll.render(model, width: 400)
        scroll.layoutSubtreeIfNeeded()
        let document = try XCTUnwrap(scroll.documentView)
        XCTAssertEqual(scroll.contentView.bounds.maxY, document.bounds.height, accuracy: 0.5)
    }

    func testDeletedAnchorFallsBackToSelectionReveal() async throws {
        let model = try await roundTrip(returning: words.filter { $0 != "word 5" && $0 != "house" } + ["house"])
        let scroll = ResultScrollView.make()
        scroll.frame = CGRect(x: 0, y: 0, width: 400, height: 130)
        scroll.render(model, width: 400)
        scroll.layoutSubtreeIfNeeded()
        let last = try XCTUnwrap(PanelPresentation.layout(model.presentation, width: 400).targets.last)
        XCTAssertTrue(scroll.contentView.bounds.contains(last.frame))
        XCTAssertNil(model.takeRestoration(for: model.presentation))
    }

    func testNewSelectionBeforeLayoutInvalidatesQueuedBack() async throws {
        let model = try await roundTrip()
        let scroll = ResultScrollView.make()
        scroll.frame = CGRect(x: 0, y: 0, width: 400, height: 130)
        scroll.render(model, width: 400)
        let last = try XCTUnwrap(PanelPresentation.layout(model.presentation, width: 400).targets.last)
        model.selectTarget(last.target.id)
        scroll.render(model, width: 400)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.contentView.bounds.contains(last.frame))
    }
}
