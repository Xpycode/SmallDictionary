import XCTest
@testable import SmallDictionaryTestSupport

final class LookupPresentationTests: XCTestCase {
    private func result(_ word: String, _ language: DictionaryLanguage = .german, _ translations: [String] = ["translation"]) -> LookupResult {
        LookupResult(lang: language, headword: word, translations: translations, maxScore: nil, relImportance: nil)
    }

    func testMatchRangesBelongOnlyToAcceptedOriginals() {
        let page = LookupPresentation(query: "  STRASSE  ", results: [
            result("Straße", .german, ["Straße"]), result("eine Straße", .german, []),
            result("Nebenstraße Straße"), result("Straßenbahn")
        ])
        XCTAssertEqual(page.headwords.map(\.matchRange), [
            NSRange(location: 0, length: 6), NSRange(location: 5, length: 6), nil, NSRange(location: 0, length: 6)
        ])
        XCTAssertTrue(page.selectableTargets.allSatisfy { $0.matchRange == nil })
        XCTAssertEqual(page.headwords.first?.text, "Straße")
    }

    func testPersonalPairMembershipIsIndependentOfNoteAndRegion() {
        var row = result("bike", .english, ["Velo", "Fahrrad", "Rad"])
        row.personalEntries = [
            "Velo": PersonalDictionaryEntry(language: .english, headword: "bike", translation: "Velo"),
            "Rad": PersonalDictionaryEntry(language: .english, headword: "bike", translation: "Rad", note: "informal")
        ]
        let page = LookupPresentation(query: "bike", results: [row])
        XCTAssertEqual(page.headwords.first?.isPersonal, false)
        XCTAssertEqual(page.selectableTargets.map(\.isPersonal), [true, false, true])
        XCTAssertEqual(page.selectableTargets.map(\.text), row.translations)
        XCTAssertEqual(page.selectableTargets.map(\.displayText), ["Velo (Switzerland)", "Fahrrad", "Rad — informal"])
    }

    func testOverrideDeduplicatesBothDirectionsAndRestorationClearsMembership() async throws {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fixture", withExtension: "sqlite3"))
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        let personal = PersonalDictionaryStore(databaseURL: folder.appending(path: "personal.sqlite3"))
        let store = DictionaryStore(databaseURL: fixture, personalStore: personal)
        let entry = PersonalDictionaryEntry(language: .german, headword: "Haus", translation: "house",
            showInReverse: true, original: .init(language: .german, headword: "Haus", translation: "home"))
        try await personal.save(entry)
        for saved in [true, false] {
            if !saved { try await personal.delete(id: entry.id) }
            for (query, expected) in [("Haus", "house"), ("house", "Haus")] {
                let page = await store.lookup(query)
                let presentation = LookupPresentation(query: query, results: page.results)
                let targets = try XCTUnwrap(presentation.exactEntries.first { $0.result.headword == query }).targets
                XCTAssertEqual(targets.filter { $0.text == expected }.map(\.isPersonal), [saved])
                XCTAssertEqual(targets.filter(\.isPersonal).map(\.text), saved ? [expected] : [])
                if query == "Haus" { XCTAssertEqual(targets.contains { $0.text == "home" }, !saved) }
            }
        }
    }

    func testRegionalAlternativesKeepOtherSensesAndAvoidDuplicates() {
        XCTAssertEqual(GermanUsage.ordered(["Krankenkassa"]), ["Krankenkasse", "Krankenkassa"])
        XCTAssertEqual(GermanUsage.ordered(["one", "Velo", "Fahrrad", "two"]),
                       ["one", "Fahrrad", "Velo", "two"])
        let words = ["Aprikose", "Marille", "Aprikosenbaum", "Marillenbaum"]
        XCTAssertEqual(GermanUsage.ordered(words), words)
    }

    func testRegionsAreDisplayOnlyOnGermanSide() {
        let english = result("health maintenance organization", .english, ["Krankenkasse", "Krankenkassa"])
        let german = result("Velo", .german, ["bicycle"])
        let page = LookupPresentation(query: "health", results: [english, german])
        XCTAssertEqual(page.selectableTargets.map(\.displayText), ["Krankenkasse", "Krankenkassa (Austria)", "bicycle"])
        XCTAssertEqual(page.selectableTargets[1].text, "Krankenkassa")
        XCTAssertEqual(page.headwords[1].displayText, "Velo (Switzerland)")
        XCTAssertEqual(page.headwords[1].text, "Velo")
        let unrelated = result("Velo", .english, ["Velodrom"])
        XCTAssertEqual(LookupPresentation(query: "Velo", results: [unrelated]).headwords.first?.displayText, "Velo")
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

    func testSupplementalSectionsPreserveExactKeyOrderTagsAndScopedTermIdentities() {
        let german = result("Bank")
        let english = result("bank", .english)
        var page = LookupPresentation(query: "bank", results: [german, english, german, result("Bankhaus")])
        let de = WordInfo.Key(language: .german, headword: "Bank")
        let en = WordInfo.Key(language: .english, headword: "bank")
        XCTAssertEqual(page.exactKeys, [de, en])
        let terms = [
            WordInfo.Term(id: 0, text: "same", tag: "ugs.", relation: .synonym),
            WordInfo.Term(id: 1, text: "same", tag: nil, relation: .similar)
        ]
        let groups = [WordInfo.Group(id: 0, gloss: nil, terms: terms),
                      WordInfo.Group(id: 1, gloss: "another sense", terms: terms)]
        page.setWordInfo([WordInfo(key: en, groups: groups, origins: []),
                          WordInfo(key: .init(language: .german, headword: "Bankhaus"), groups: groups, origins: []),
                          WordInfo(key: de, groups: groups, origins: [])])
        let translation = page.selectableTargets.first
        page.selectMode(.synonyms)
        XCTAssertEqual(page.synonymSections.map(\.key), [de, en])
        XCTAssertNil(page.synonymSections[0].groups[0].gloss)
        XCTAssertEqual(page.synonymSections[1].groups[1].gloss, "another sense")
        XCTAssertEqual(page.synonymSections[0].groups[0].rows.first?.tag, "ugs.")
        XCTAssertEqual(page.synonymSections[1].groups[1].rows.last?.relation, .similar)
        XCTAssertEqual(Set(page.selectableTargets.map(\.id)).count, 8)
        XCTAssertTrue(page.selectableTargets.allSatisfy { !$0.isHeadwordFallback && $0.id != translation?.id })
        XCTAssertFalse(page.isEnabled(.origins))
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
