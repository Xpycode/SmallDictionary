import XCTest
@testable import SmallDictionaryTestSupport

final class LookupPresentationTests: XCTestCase {
    private func result(_ word: String, _ language: DictionaryLanguage = .german, _ translations: [String] = ["translation"]) -> LookupResult {
        LookupResult(lang: language, headword: word, translations: translations, maxScore: nil, relImportance: nil)
    }

    func testExactGroupingKeepsBothDirectionsAndStoreOrderingWithinSections() {
        let german = result("Gift", .german, ["poison", "venom"])
        let english = result("gift", .english, ["Geschenk"])
        let related = result("gift shop", .english)
        let presentation = LookupPresentation(query: "GIFT", results: [german, english, related])
        XCTAssertEqual(presentation.exactEntries.map(\.result), [german, english])
        XCTAssertEqual(presentation.relatedEntries.map(\.result), [related])
        XCTAssertEqual(presentation.selectableTargets.map(\.text), ["poison", "venom", "Geschenk", "translation"])
        XCTAssertEqual(presentation.relatedHeading, "Related phrases")
        XCTAssertEqual(presentation.relatedLanguage, .english)
    }

    func testFoldedExactMatchingIncludesPlainAndTransliteratedVariants() {
        for (query, headword) in [(" STRASSE ", "Straße"), ("UEBER", "über"), ("queue", "queue")] {
            let entry = result(headword)
            let presentation = LookupPresentation(query: query, results: [entry])
            XCTAssertEqual(presentation.exactEntries.map(\.result), [entry])
            XCTAssertTrue(presentation.relatedEntries.isEmpty)
            XCTAssertNil(presentation.relatedHeading)
        }
    }

    func testNoExactHitStartsWithMatchesAndMixedDirectionsNeedEntryLabels() {
        let entries = [result("Haus"), result("house", .english)]
        let presentation = LookupPresentation(query: "h", results: entries)
        XCTAssertTrue(presentation.exactEntries.isEmpty)
        XCTAssertEqual(presentation.relatedEntries.map(\.result), entries)
        XCTAssertEqual(presentation.relatedHeading, "Matches")
        XCTAssertNil(presentation.relatedLanguage)
        XCTAssertEqual(LookupPresentation(query: "Haus", results: entries).relatedHeading, "Related matches")
    }

    func testRepeatedTextHasDistinctStableTranslationIdentitiesAndFallbackRemainsSelectable() {
        let first = result("Gift", .german, ["same", "same"])
        let second = result("Gift", .english, ["same"])
        let fallback = result("Gift shop", .english, [])
        let presentation = LookupPresentation(query: "gift", results: [first, second, fallback])
        let targets = presentation.selectableTargets
        XCTAssertEqual(Set(targets.map(\.id)).count, 4)
        XCTAssertEqual(targets.map(\.text), ["same", "same", "same", "Gift shop"])
        XCTAssertTrue(targets[3].isHeadwordFallback)
        XCTAssertNil(targets[3].id.translationIndex)
        XCTAssertEqual(targets[3].id.resultID, fallback.id)
        XCTAssertEqual(LookupPresentation(query: "GIFT", results: [first, second, fallback]).selectableTargets.map(\.id), targets.map(\.id))
    }

    func testEmptyPageHasNoHeadingsOrTargets() {
        let presentation = LookupPresentation(query: "missing", results: [])
        XCTAssertTrue(presentation.exactEntries.isEmpty)
        XCTAssertTrue(presentation.relatedEntries.isEmpty)
        XCTAssertTrue(presentation.selectableTargets.isEmpty)
        XCTAssertNil(presentation.relatedHeading)
        XCTAssertNil(presentation.relatedLanguage)
    }
}
