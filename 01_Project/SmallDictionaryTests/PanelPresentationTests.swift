import XCTest
@testable import SmallDictionaryTestSupport

/// Wave-6 tests for the panel's pure geometry math (`PanelPresentation`).
/// The rendered views must match these metrics exactly (fixed line frames),
/// so the controller can resize the panel from the numbers alone.
@MainActor
final class PanelPresentationTests: XCTestCase {

    // MARK: - Fixtures

    private func result(_ headword: String, translations: [String]) -> LookupResult {
        LookupResult(
            lang: .german, headword: headword, translations: translations,
            maxScore: nil, relImportance: nil
        )
    }

    /// Row height for a synthetic page, used to build expected totals.
    private func rowsHeight(_ results: [LookupResult]) -> CGFloat {
        results
            .map { PanelPresentation.rowHeight(for: $0) }
            .reduce(0) { $0 + $1 + PanelPresentation.rowSpacing }
            - PanelPresentation.rowSpacing
    }

    private func expectedResultsHeight(_ results: [LookupResult]) -> CGFloat {
        PanelPresentation.searchBarHeight + PanelPresentation.dividerHeight
            + PanelPresentation.listVerticalPadding + rowsHeight(results)
            + PanelPresentation.listVerticalPadding
    }

    // MARK: - Idle / empty states

    func testIdleCollapsesToBareSearchBar() {
        let height = PanelPresentation.contentHeight(phase: .idle, results: [])
        XCTAssertEqual(height, PanelPresentation.searchBarHeight, accuracy: 0.001)
    }

    func testNoMatchIsSearchBarPlusCompactRow() {
        let height = PanelPresentation.contentHeight(phase: .noMatch, results: [])
        XCTAssertEqual(height, 109, accuracy: 0.001)
    }

    func testDatabaseUnavailableIsSearchBarPlusMessageBlock() {
        let height = PanelPresentation.contentHeight(
            phase: .databaseUnavailable(reason: "test"), results: []
        )
        XCTAssertEqual(height, 165, accuracy: 0.001)
    }

    // MARK: - Results

    func testSingleRowWithOneTranslation() {
        let results = [result("Haus", translations: ["house"])]
        XCTAssertEqual(
            PanelPresentation.contentHeight(phase: .results, results: results),
            expectedResultsHeight(results),
            accuracy: 0.001
        )
        // Sanity of the row formula itself: 7+7 padding around the taller
        // column — left 17 (one word line) + 13 (tag) beats right 20.
        XCTAssertEqual(PanelPresentation.rowHeight(for: results[0]), 44, accuracy: 0.001)
    }

    func testTranslationColumnDrivesHeightWhenTaller() {
        // Three 20pt translation lines (60) beat the 30pt left column.
        XCTAssertEqual(
            PanelPresentation.rowHeight(headwordLines: 1, translationCount: 3), 74, accuracy: 0.001
        )
    }

    func testShortHeadwordTakesOneLine() {
        XCTAssertEqual(PanelPresentation.headwordLineCount("maintenance"), 1)
    }

    func testLongHeadwordWrapsToTwoLinesAndNoMore() {
        XCTAssertEqual(PanelPresentation.headwordLineCount("health maintenance organization"), 2)
        let veryLong = String(repeating: "Donaudampfschifffahrt ", count: 8)
        XCTAssertEqual(PanelPresentation.headwordLineCount(veryLong), 2)
        // Two word lines (34) + tag (13) beat one translation (20).
        XCTAssertEqual(
            PanelPresentation.rowHeight(for: result("health maintenance organization",
                                                    translations: ["Krankenkasse"])),
            61, accuracy: 0.001
        )
    }

    func testGrowsWithRowCountAndTranslationCount() {
        let few = [result("a", translations: ["x"]), result("b", translations: ["y", "z"])]
        let more = few + [result("c", translations: ["w"])]
        XCTAssertEqual(
            PanelPresentation.contentHeight(phase: .results, results: few),
            expectedResultsHeight(few),
            accuracy: 0.001
        )
        XCTAssertGreaterThan(
            PanelPresentation.contentHeight(phase: .results, results: more),
            PanelPresentation.contentHeight(phase: .results, results: few)
        )
    }

    func testHeightCapsAtMaximum() {
        // Far more rows than fit: the cap, not the raw total, wins.
        let many = (0..<40).map { result("headword\($0)", translations: ["t1", "t2", "t3"]) }
        XCTAssertEqual(
            PanelPresentation.contentHeight(phase: .results, results: many),
            PanelPresentation.maxPanelHeight,
            accuracy: 0.001
        )
    }

    func testEmptyResultsPageCollapsesToSearchBar() {
        // Defensive: the store publishes .noMatch for empty pages, but the
        // math must stay total if that ever changes.
        let height = PanelPresentation.contentHeight(phase: .results, results: [])
        XCTAssertEqual(height, PanelPresentation.searchBarHeight, accuracy: 0.001)
    }
}
