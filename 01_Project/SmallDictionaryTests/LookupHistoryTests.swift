import XCTest
@testable import SmallDictionaryTestSupport

final class LookupHistoryTests: XCTestCase {
    private typealias Location = LookupHistory.Location

    private func source(_ query: String) -> LookupHistory.Page {
        .init(query: query, mode: .translations, selection: nil, anchor: nil)
    }

    func testRecentsNormalizeWithoutFoldingAndEvictLeastRecent() {
        var history = LookupHistory()
        history.record("  über\n")
        history.record("Über")
        history.record("uber")
        history.record("u\u{308}ber")
        history.record("  \n")
        XCTAssertEqual(history.recents, ["über", "uber", "Über"])
        XCTAssertEqual(history.recents.first?.unicodeScalars.first?.value, 0xFC)
        for i in 1...8 { history.record("q\(i)") }
        XCTAssertEqual(history.recents, (1...8).reversed().map { "q\($0)" } + ["über", "uber"])
        XCTAssertNil(history.backDestination)
    }

    func testPushAndPopCommitOnceForMatchingSuccessfulLookup() {
        var history = LookupHistory()
        let start = source(" A ")
        history.record(start.query)
        XCTAssertFalse(history.stage(.back, query: "A", generation: 1))
        XCTAssertTrue(history.stage(.follow(start), query: "B", generation: 2))
        XCTAssertFalse(history.stage(.follow(start), query: "B", generation: 3))
        XCTAssertFalse(history.finish(query: "B", generation: 1, success: true))
        XCTAssertFalse(history.finish(query: "C", generation: 2, success: true))
        XCTAssertTrue(history.isNavigating)
        XCTAssertNil(history.backDestination)
        XCTAssertEqual(history.recents, ["A"])
        XCTAssertTrue(history.finish(query: "B", generation: 2, success: true))
        XCTAssertFalse(history.finish(query: "B", generation: 2, success: true))
        XCTAssertFalse(history.stage(.follow(start), query: "B", generation: 2))
        XCTAssertEqual(history.recents, ["B", "A"])
        XCTAssertFalse(history.stage(.back, query: "C", generation: 3))
        XCTAssertTrue(history.stage(.back, query: "A", generation: 4))
        XCTAssertEqual(history.backDestination, start)
        XCTAssertFalse(history.finish(query: "A", generation: 4, success: false))
        XCTAssertFalse(history.finish(query: "A", generation: 4, success: true))
        XCTAssertEqual(history.backDestination, start)
        XCTAssertEqual(history.recents, ["B", "A"])
        XCTAssertTrue(history.stage(.back, query: "A", generation: 5))
        XCTAssertTrue(history.finish(query: " A ", generation: 5, success: true))
        XCTAssertNil(history.backDestination)
        XCTAssertEqual(history.recents, ["A", "B"])
    }

    func testRetryDuringBackCommitsOnlyReplacementGeneration() {
        var history = LookupHistory()
        history.stage(.follow(source("A")), query: "B", generation: 1)
        XCTAssertTrue(history.finish(query: "B", generation: 1, success: true))
        XCTAssertTrue(history.stage(.back, query: "A", generation: 2))
        history.retryPending(generation: 3)
        XCTAssertFalse(history.finish(query: "A", generation: 2, success: true))
        XCTAssertEqual(history.backDestination, source("A"))
        XCTAssertTrue(history.finish(query: "A", generation: 3, success: true))
        XCTAssertNil(history.backDestination)
        XCTAssertEqual(history.recents, ["A", "B"])
    }

    func testCancellationClearingAndNewSession() {
        var history = LookupHistory()
        history.stage(.follow(source("A")), query: "B", generation: 1)
        history.cancel()
        history.stage(.follow(source("C")), query: "B", generation: 2)
        XCTAssertFalse(history.finish(query: "B", generation: 1, success: true))
        XCTAssertTrue(history.finish(query: "B", generation: 2, success: true))
        XCTAssertEqual(history.backDestination, source("C"))
        XCTAssertNil(LookupHistory().backDestination)
        XCTAssertTrue(LookupHistory().recents.isEmpty)
        history.stage(.back, query: "C", generation: 3)
        history.clear()
        XCTAssertFalse(history.finish(query: "C", generation: 3, success: true))
        XCTAssertNil(history.backDestination)
        XCTAssertTrue(history.recents.isEmpty)
        XCTAssertFalse(history.isNavigating)
    }

    func testBackIsBoundedAndScopedToChain() {
        var history = LookupHistory()
        for i in 1...11 {
            history.stage(.follow(source(String(i))), query: String(i + 1), generation: UInt64(i))
            history.finish(query: String(i + 1), generation: UInt64(i), success: true)
        }
        for i in (2...11).reversed() {
            XCTAssertEqual(history.backDestination, source(String(i)))
            history.stage(.back, query: String(i), generation: UInt64(25 - i))
            history.finish(query: String(i), generation: UInt64(25 - i), success: true)
        }
        XCTAssertNil(history.backDestination)
        history.stage(.follow(source("A")), query: "B", generation: 30)
        history.finish(query: "B", generation: 30, success: true)
        history.stage(.fresh, query: "C", generation: 31)
        history.finish(query: "C", generation: 31, success: true)
        XCTAssertNil(history.backDestination)
        history.stage(.follow(source("C")), query: "D", generation: 32)
        history.finish(query: "D", generation: 32, success: true)
        history.resetChain()
        XCTAssertNil(history.backDestination)
        XCTAssertEqual(history.recents.first, "D")
    }

    private func bank(_ translations: [String], generation: UInt64) -> LookupPresentation {
        let entries = [DictionaryLanguage.english, .german].map {
            LookupResult(lang: $0, headword: "Bank", translations: translations,
                         maxScore: nil, relImportance: nil)
        }
        return LookupPresentation(query: "Bank", results: entries, generation: generation)
    }

    func testLocationsFollowLanguageColumnAndDuplicateAfterReordering() throws {
        let old = bank(["bench", "bench"], generation: 1)
        let selected = try XCTUnwrap(Location.capture(old.selectableTargets.last?.id, in: old))
        let top = try XCTUnwrap(Location.capture(old.headwords.last?.id, in: old))
        let fresh = bank(["bench", "bank", "bench", "seat"], generation: 2)
        XCTAssertEqual(selected.resolve(in: fresh), fresh.selectableTargets[6].id)
        XCTAssertEqual(top.resolve(in: fresh), fresh.headwords.last?.id)
        XCTAssertNil(Location.capture(old.headwords.last?.id, in: fresh))
        XCTAssertNil(selected.resolve(in: bank(["bench"], generation: 3)))
    }

    func testSynonymSenseSelectionAndIndependentScrollAnchorSurviveNewIDs() throws {
        func synonyms(_ senses: [String], generation: UInt64) -> LookupPresentation {
            var page = bank(["bench"], generation: generation)
            let groups = senses.enumerated().map { index, gloss in
                WordInfo.Group(id: index, gloss: gloss, terms: [
                    .init(id: index, text: "Sitzbank", tag: nil, relation: .synonym)
                ])
            }
            page.setWordInfo([WordInfo(key: .init(language: .german, headword: "Bank"),
                                       groups: groups, origins: [])])
            page.selectMode(.synonyms)
            return page
        }
        let old = synonyms(["a", "b"], generation: 1)
        let anchor = try XCTUnwrap(Location.capture(old.selectableTargets.first?.id, in: old))
        let selected = try XCTUnwrap(Location.capture(old.selectableTargets.last?.id, in: old))
        let page = LookupHistory.Page(query: old.query, mode: old.mode, selection: selected,
                                      anchor: .init(location: anchor, offset: 7.5))
        var history = LookupHistory()
        history.stage(.follow(page), query: "Sitzbank", generation: 2)
        history.finish(query: "Sitzbank", generation: 2, success: true)
        let saved = try XCTUnwrap(history.backDestination)
        let fresh = synonyms(["b", "a"], generation: 3)
        XCTAssertEqual(saved.mode, .synonyms)
        XCTAssertEqual(saved.selection?.resolve(in: fresh), fresh.selectableTargets.first?.id)
        XCTAssertEqual(saved.anchor?.location.resolve(in: fresh), fresh.selectableTargets.last?.id)
        XCTAssertEqual(saved.anchor?.offset, 7.5)
    }
}
