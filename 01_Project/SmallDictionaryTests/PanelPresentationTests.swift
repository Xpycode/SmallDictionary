import XCTest
@testable import SmallDictionaryTestSupport

/// Pure geometry; no windows, application launch, or system pasteboard.
@MainActor
final class PanelPresentationTests: XCTestCase {
    private func result(_ word: String, _ translations: [String], lang: DictionaryLanguage = .english) -> LookupResult {
        LookupResult(lang: lang, headword: word, translations: translations, maxScore: nil, relImportance: nil)
    }

    func testIdleAndEmptyPagesCollapse() {
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .idle, presentation: .empty), 56)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: .empty), 56)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty), 109)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .databaseUnavailable(reason: "test"), presentation: .empty), 165)
    }

    func testSuggestionsAddOnlyTheirRowsAndFooterToNoMatch() {
        let base = PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty)
        for count in 1...3 {
            let height = PanelPresentation.contentHeight(phase: .noMatch, presentation: .empty,
                width: 240, suggestionCount: count)
            XCTAssertEqual(height, base + PanelPresentation.suggestionHeight(count: count)
                + PanelPresentation.dividerHeight + PanelPresentation.footerHeight)
            XCTAssertLessThan(height, PanelPresentation.maxPanelHeight)
        }
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .idle, presentation: .empty, suggestionCount: 3), 56)
    }

    func testEveryTranslationHasNonoverlappingFullWidthMeasuredAnchor() {
        let page = LookupPresentation(query: "maintenance", results: [
            result("maintenance", ["Instandhaltung", "Wartung", "Unterhalt"]),
            result("maintenance costs", ["Wartungskosten", "Unterhaltskosten"])
        ])
        let layout = PanelPresentation.layout(page, width: 640)
        XCTAssertEqual(layout.targets.map(\.target.id), page.selectableTargets.map(\.id))
        for (index, item) in layout.targets.enumerated() {
            XCTAssertTrue(item.frame.contains(item.textFrame))
            XCTAssertEqual(item.textFrame.width, item.frame.width - 24)
            XCTAssertLessThanOrEqual(item.frame.maxY, layout.height)
            if index > 0 { XCTAssertGreaterThanOrEqual(item.frame.minY, layout.targets[index - 1].frame.maxY) }
        }
        XCTAssertEqual(layout.targets.first?.size, 21)
        XCTAssertEqual(layout.targets.last?.size, 15)
    }

    func testLongTranslationsAndHeadwordsGrowWithoutLineLimit() throws {
        let long = String(repeating: "Donaudampfschifffahrt ", count: 40)
        let page = LookupPresentation(query: "word", results: [result("word", [long]), result(long, [long])])
        let wide = PanelPresentation.layout(page, width: 640)
        let narrow = PanelPresentation.layout(page, width: 400)
        XCTAssertGreaterThan(wide.targets[0].textFrame.height, 100)
        XCTAssertGreaterThan(narrow.height, wide.height)
        XCTAssertGreaterThan(narrow.targets[0].textFrame.height, wide.targets[0].textFrame.height)
        let longSource = wide.labels.first { $0.text == long }
        XCTAssertGreaterThan(try XCTUnwrap(longSource).frame.height, 100)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page), PanelPresentation.maxPanelHeight)
    }

    func testRelatedColumnsAlignAndMixedDirectionsAreLabeled() {
        let page = LookupPresentation(query: "no exact", results: [
            result("short", ["kurz"]), result("a considerably longer phrase", ["eine Phrase"], lang: .german)
        ])
        let layout = PanelPresentation.layout(page, width: 640)
        XCTAssertEqual(layout.targets[0].frame.minX, layout.targets[1].frame.minX)
        XCTAssertTrue(layout.labels.contains { $0.text == "Matches" })
        XCTAssertFalse(layout.labels.contains { $0.text == "EXACT MATCH" })
        XCTAssertTrue(layout.labels.contains { $0.text == "English → German" })
        XCTAssertTrue(layout.labels.contains { $0.text == "German → English" })
    }

    func testFallbackRemainsMeasurableAndShortPageHeightIncludesFooter() {
        let page = LookupPresentation(query: "word", results: [result("word", [])])
        let layout = PanelPresentation.layout(page, width: 640)
        XCTAssertEqual(layout.targets.count, 1)
        XCTAssertTrue(layout.targets[0].target.isHeadwordFallback)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page),
                       56 + 1 + layout.height + 1 + PanelPresentation.footerHeight)
    }

    func testManyTargetsCapPanelButRemainInScrollableDocument() {
        let page = LookupPresentation(query: "word", results: (0..<50).map { result("word \($0)", ["one", "two", "three"]) })
        let layout = PanelPresentation.layout(page, width: 640)
        XCTAssertEqual(layout.targets.count, 150)
        XCTAssertGreaterThan(layout.height, PanelPresentation.maxPanelHeight)
        XCTAssertEqual(PanelPresentation.contentHeight(phase: .results, presentation: page), 640)
        XCTAssertLessThan(layout.targets.last!.frame.maxY, layout.height)
    }
}
