import XCTest
import Darwin
@testable import SmallDictionaryTestSupport

/// DictionaryStoreTests — exercises the lookup engine against the committed
/// fixture (fixture.sqlite3, 46 rows), covering the three query tiers, both
/// lookup directions, the 50-row cap, trans_list parsing and the missing /
/// corrupt database error states. All temp files live in per-test unique paths
/// under NSTemporaryDirectory — production and shared state is never touched.
final class DictionaryStoreTests: XCTestCase {

    // MARK: - Expected fixture results
    //
    // The fixture is committed and stable, so exact expected sequences are the
    // strongest assertions. Tier order first (exact → prefix → substring),
    // max_score DESC within a tier, written_rep as deterministic tiebreak.

    /// "haus": exact (Haus), prefix (häuslich), then substring fallback
    /// (Bauernhaus 110, zu Hause 14, nach Hause 12).
    private let hausHeadwords = ["Haus", "häuslich", "Bauernhaus", "zu Hause", "nach Hause"]

    // MARK: - Fixtures

    private var fixtureURL: URL {
        get throws {
            try XCTUnwrap(
                Bundle(for: DictionaryStoreTests.self).url(forResource: "fixture", withExtension: "sqlite3"),
                "fixture.sqlite3 is missing from the test bundle resources."
            )
        }
    }

    /// Unique, never-existing path (missing-DB error state).
    private var missingDatabaseURL: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("sd-store-tests-missing-\(UUID().uuidString).sqlite3")
    }

    /// Unique writable temp path (corrupt / unreadable DB tests).
    private var temporaryDatabaseURL: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("sd-store-tests-temp-\(UUID().uuidString).sqlite3")
    }

    // MARK: - Tier 1: exact

    func testExactMatchGermanHeadword() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        let page = await store.lookup("haus")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), hausHeadwords)

        let haus = try XCTUnwrap(page.results.first)
        XCTAssertEqual(haus.lang, .german)
        XCTAssertEqual(haus.headword, "Haus")
        XCTAssertEqual(haus.translations, ["house", "home", "household", "family", "shell", "bod"])
        XCTAssertEqual(haus.maxScore, 267.5)
        XCTAssertEqual(haus.relImportance ?? 0, 3.2896123111492099, accuracy: 1e-12)
    }

    func testExactMatchEnglishHeadword() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        let page = await store.lookup("house")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), ["house"])
        let house = try XCTUnwrap(page.results.first)
        XCTAssertEqual(house.lang, .english)
        XCTAssertEqual(house.translations, ["Haus", "beherbergen", "Kammer", "unterbringen", "Mutter, Vater, Kind"])
        XCTAssertEqual(house.maxScore, 266.1)
    }

    func testExactMatchIgnoresSurroundingWhitespaceAndCase() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        let page = await store.lookup("  Haus  ")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), hausHeadwords)
    }

    // MARK: - Tier 2: prefix

    func testPrefixRangeRanksByMaxScore() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        // Exact: none. Prefix "ho": house (266.1) before home (184.6);
        // substring fallback then adds "(Daten) holen" (12.0).
        let page = await store.lookup("ho")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), ["house", "home", "(Daten) holen"])
        XCTAssertEqual(page.results.first?.lang, .english)
    }

    func testPrefixTierOrdersBeforeSubstringEvenWithLowerScores() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        // Prefix hit "über" (171.0) must lead the page although the substring
        // tier then surfaces higher-scoring rows like Haus (267.5):
        // results are ordered by tier first, max_score second.
        let page = await store.lookup("u")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(
            page.results.prefix(6).map(\.headword),
            ["über", "Haus", "house", "häuslich", "Bauernhaus", "zu Hause"]
        )
        // Mixed directions in one page: both German and English headwords.
        XCTAssertTrue(page.results.contains { $0.lang == .german })
        XCTAssertTrue(page.results.contains { $0.lang == .english })
        // Deduplicated across tiers.
        XCTAssertEqual(Set(page.results.map(\.headword)).count, page.results.count)
    }

    // MARK: - Tier 3: substring fallback

    func testSubstringRunsWhenDirectTiersFindNothing() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        // "aus" matches no fold exactly or as a prefix; the substring tier
        // finds it inside Haus, häuslich, Bauernhaus, zu Hause, …
        let page = await store.lookup("aus")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(
            page.results.map(\.headword),
            ["Haus", "häuslich", "Bauernhaus", "zu Hause", "(Beruf) ausüben", "(Charaker) ausloten", "nach Hause"]
        )
    }

    func testSubstringIsSkippedWhenDirectTiersFoundEnough() async throws {
        // Threshold 2: "haus" already yields two direct hits, so the substring
        // tier must NOT run — no Bauernhaus / nach Hause in the page.
        let store = DictionaryStore(
            databaseURL: try fixtureURL,
            substringFallbackThreshold: 2
        )

        let page = await store.lookup("haus")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), ["Haus", "häuslich"])
    }

    // MARK: - Result cap

    func testResultLimitCapsTotalRows() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL, resultLimit: 3)

        let page = await store.lookup("haus")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), ["Haus", "häuslich", "Bauernhaus"])
    }

    func testDefaultResultLimitIsFifty() {
        XCTAssertEqual(DictionaryStore.defaultResultLimit, 50, "Plan: cap at 50 rows per lookup.")
    }

    // MARK: - Query-side digraph collapse (edge case)

    func testUeberFindsUeberViaCollapsedVariant() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        // "ueber" never appears as a fold — the hit comes from the collapsed
        // query variant "uber".
        let page = await store.lookup("ueber")
        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), ["über"])

        // The plain spelling works directly.
        let plain = await store.lookup("uber")
        XCTAssertEqual(plain.results.map(\.headword), ["über"])
    }

    func testDigraphWordStillExactMatchesItsPlainFold() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        // "bauernhaus" contains a legitimate "ue": collapsing it would give
        // "baurnhaus" (no such fold). The plain variant must still find the
        // row — this is the "queue"-class edge case on real fixture data.
        let page = await store.lookup("bauernhaus")

        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), ["Bauernhaus"])
        XCTAssertEqual(page.results.first?.translations, ["farmhouse"])
    }

    // MARK: - No match / empty queries

    func testGibberishYieldsNoMatch() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        let page = await store.lookup("qqqqzzzz")

        XCTAssertEqual(page.state, .noMatch)
        XCTAssertTrue(page.results.isEmpty, "noMatch must never smuggle results along.")
    }

    func testEmptyAndWhitespaceQueriesYieldNoMatch() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        for query in ["", "   ", "\t"] {
            let page = await store.lookup(query)
            XCTAssertEqual(page.state, .noMatch, "Query \(query.debugDescription) must not range-scan the table.")
            XCTAssertTrue(page.results.isEmpty)
        }
    }

    // MARK: - NULL score columns

    func testNullRelImportanceIsPreservedAsNil() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        let page = await store.lookup("himmel")

        XCTAssertEqual(page.state, .results)
        let row = try XCTUnwrap(page.results.first)
        // The fixture's written_rep literally contains the double quotes.
        XCTAssertEqual(row.headword, "\"Himmel, Herrgott, Sakrament\"")
        XCTAssertEqual(row.maxScore, 12.0)
        XCTAssertNil(row.relImportance, "A NULL rel_importance must surface as nil, not as 0.")
    }

    // MARK: - trans_list parsing

    func testTransListParserDropsBlanksAndTrims() {
        XCTAssertEqual(TransListParser.parse(" house | home ||  | bod "), ["house", "home", "bod"])
        XCTAssertEqual(TransListParser.parse("Haus"), ["Haus"])
        XCTAssertEqual(TransListParser.parse(" | | "), [])
        XCTAssertEqual(TransListParser.parse(""), [])
    }

    // MARK: - Database error states

    func testMissingDatabaseSurfacesUnavailableState() async {
        let store = DictionaryStore(databaseURL: missingDatabaseURL)

        let page = await store.lookup("haus")

        guard case .databaseUnavailable = page.state else {
            return XCTFail("A missing DB must surface as .databaseUnavailable, got \(page.state).")
        }
        XCTAssertTrue(page.results.isEmpty)
        XCTAssertEqual(page, .databaseUnavailable)
    }

    func testCorruptDatabaseSurfacesUnavailableState() async throws {
        let url = temporaryDatabaseURL
        try "This is definitely not a SQLite database.".write(to: url, atomically: true, encoding: .utf8)
        defer { remove(url.path) }  // best-effort cleanup of this test's own file

        let store = DictionaryStore(databaseURL: url)

        let page = await store.lookup("haus")

        guard case .databaseUnavailable = page.state else {
            return XCTFail("A corrupt DB must surface as .databaseUnavailable, got \(page.state).")
        }
        XCTAssertTrue(page.results.isEmpty)
        XCTAssertEqual(page, .databaseUnavailable)
    }

    func testUnreadableDatabaseSurfacesUnavailableState() async throws {
        let url = temporaryDatabaseURL
        try "byte soup".write(to: url, atomically: true, encoding: .utf8)
        defer {
            chmod(url.path, 0o644)  // restore mode so removal always succeeds
            remove(url.path)
        }
        XCTAssertEqual(chmod(url.path, 0o000), 0, "Test precondition: make the file unreadable.")

        let store = DictionaryStore(databaseURL: url)

        let page = await store.lookup("haus")

        guard case .databaseUnavailable = page.state else {
            return XCTFail("An unreadable DB must surface as .databaseUnavailable, got \(page.state).")
        }
        XCTAssertTrue(page.results.isEmpty)
    }

    func testBundledConvenienceInitIsUnavailableInTestHost() async {
        // The test host's Bundle.main has no Dictionary.sqlite3 — the
        // convenience initializer must degrade to the unavailable state,
        // not crash.
        let store = DictionaryStore()

        let page = await store.lookup("haus")

        guard case .databaseUnavailable = page.state else {
            return XCTFail("Expected .databaseUnavailable without a bundled DB, got \(page.state).")
        }
    }

    func testSuggestionPayloadDefaultsEmptyForExistingCallers() {
        let page = LookupPage(results: [], state: .noMatch)
        XCTAssertTrue(page.suggestions.isEmpty)
        XCTAssertFalse(page.isCancelled)
    }

    func testAlreadyCancelledLookupIsExplicitAndNeverSuggests() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)
        let resume = DispatchSemaphore(value: 0)
        let waitForResume: @Sendable () -> Void = { _ = resume.wait(timeout: .now() + 5) }
        let task = Task.detached {
            waitForResume()
            return await store.lookup("hause")
        }
        task.cancel()
        resume.signal()
        let page = await task.value
        XCTAssertTrue(page.isCancelled)
        XCTAssertTrue(page.results.isEmpty)
        XCTAssertTrue(page.suggestions.isEmpty)
        let next = await store.lookup("haus")
        XCTAssertEqual(next.state, .results)
    }

    // MARK: - Cancellation & concurrency safety

    func testConcurrentLookupsReturnConsistentResults() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)
        // Local copy: the @Sendable group closures must not capture the
        // non-Sendable test self.
        let expected = hausHeadwords

        await withTaskGroup(of: LookupPage.self) { group in
            for _ in 0..<20 {
                group.addTask { await store.lookup("haus") }
            }
            var pages = 0
            for await page in group {
                pages += 1
                XCTAssertEqual(page.state, .results)
                XCTAssertEqual(page.results.map(\.headword), expected)
            }
            XCTAssertEqual(pages, 20)
        }
    }

    func testCancelledLookupLeavesStoreUsable() async throws {
        let store = DictionaryStore(databaseURL: try fixtureURL)

        let cancelled = Task { await store.lookup("haus") }
        cancelled.cancel()
        _ = await cancelled.value  // must not trap, whatever it managed to compute

        // The store has no shared mutable state to corrupt: the next lookup
        // still returns the full, correctly ordered page.
        let page = await store.lookup("haus")
        XCTAssertEqual(page.state, .results)
        XCTAssertEqual(page.results.map(\.headword), hausHeadwords)
    }
}

extension DictionaryStoreTests {
    private actor GrammarFixture: GrammarProviding {
        var requests: [[WordInfo.Key]] = []

        func grammar(for keys: [WordInfo.Key]) async throws -> [WordInfo.Key: WordInfo.Grammar] {
            requests.append(keys)
            return [
                .init(language: .german, headword: "übersetzen"): .init(partOfSpeech: .verb, article: nil),
                .init(language: .german, headword: "Übersetzen"): .init(partOfSpeech: .noun, article: nil),
                .init(language: .german, headword: "Haus"): .init(partOfSpeech: .noun, article: .das),
                .init(language: .german, headword: "häuslich"): .init(partOfSpeech: .adjective, article: nil)
            ]
        }
    }

    func testGrammarBatchesOnlyFinalRowsAndPreservesRankingAcrossQueries() async throws {
        let reader = GrammarFixture()
        let store = DictionaryStore(databaseURL: try fixtureURL, resultLimit: 3, grammarProvider: reader)
        let baseline = DictionaryStore(databaseURL: try fixtureURL, resultLimit: 3)
        var requests: [[WordInfo.Key]] = []
        for query in ["Haus", "Hau"] {
            var expected = await baseline.lookup(query).results
            let page = await store.lookup(query)
            requests.append(expected.map { WordInfo.Key(language: $0.lang, headword: $0.headword) })
            for index in expected.indices {
                switch expected[index].headword {
                case "Haus": expected[index].grammar = .init(partOfSpeech: .noun, article: .das)
                case "häuslich": expected[index].grammar = .init(partOfSpeech: .adjective, article: nil)
                default: break
                }
            }
            XCTAssertEqual(page.results, expected)
        }
        _ = await store.lookup("qqqqzzzz")
        let recorded = await reader.requests
        XCTAssertEqual(recorded, requests)
    }

    func testGrammarUsesExactCaseAndLanguageAfterPersonalMerge() async throws {
        let url = temporaryDatabaseURL
        let personal = PersonalDictionaryStore(databaseURL: url)
        defer { remove(url.path) }
        for word in ["übersetzen", "Übersetzen"] {
            try await personal.save(.init(language: .german, headword: word, translation: "translate"))
        }
        try await personal.save(.init(language: .english, headword: "Übersetzen", translation: "example"))
        let reader = GrammarFixture()
        let store = DictionaryStore(databaseURL: try fixtureURL, personalStore: personal, grammarProvider: reader)
        let page = await store.lookup("uebersetzen")
        XCTAssertEqual(page.results.map(\.grammar), [
            nil, .init(partOfSpeech: .noun, article: nil), .init(partOfSpeech: .verb, article: nil)
        ])
        XCTAssertTrue(page.results.allSatisfy { !$0.personalEntries.isEmpty })
        let recorded = await reader.requests
        XCTAssertEqual(recorded, [[
            .init(language: .english, headword: "Übersetzen"),
            .init(language: .german, headword: "Übersetzen"),
            .init(language: .german, headword: "übersetzen")
        ]])
    }

    func testMissingGrammarPreservesPersonalWarningAndResults() async throws {
        let folder = temporaryDatabaseURL
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { remove(folder.path) }
        let store = DictionaryStore(databaseURL: try fixtureURL,
                                    personalStore: PersonalDictionaryStore(databaseURL: folder),
                                    grammarProvider: WordInfoStore(databaseURL: nil))
        let page = await store.lookup("haus")
        XCTAssertNotNil(page.personalDictionaryWarning)
        XCTAssertEqual(page.results.map(\.headword), hausHeadwords)
        XCTAssertTrue(page.results.allSatisfy { $0.grammar == nil })
    }

    func testCancellationDuringGrammarDiscardsWholePage() async throws {
        struct CancellingReader: GrammarProviding {
            func grammar(for keys: [WordInfo.Key]) async throws -> [WordInfo.Key: WordInfo.Grammar] {
                withUnsafeCurrentTask { $0?.cancel() }
                return [:]
            }
        }
        let store = DictionaryStore(databaseURL: try fixtureURL, grammarProvider: CancellingReader())
        let page = await Task { await store.lookup("haus") }.value
        XCTAssertEqual(page, .cancelled)
    }

    /// Opt in only with the isolated U7 candidate and matching amended dictionary.
    func testStagedGrammarCoverageAndFullPageTiming() async throws {
        guard let path = ProcessInfo.processInfo.environment["SMALL_DICTIONARY_STAGED_RESOURCES"] else {
            throw XCTSkip("No staged grammar candidate configured.")
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        let dictionary = folder.appending(path: "Dictionary.sqlite3")
        let reader = WordInfoStore(databaseURL: folder.appending(path: "WordInfo.sqlite3"))
        let baseline = DictionaryStore(databaseURL: dictionary)
        let store = DictionaryStore(databaseURL: dictionary, grammarProvider: reader)
        let samples: [(DictionaryLanguage, String, WordInfo.PartOfSpeech?, WordInfo.Article?)] = [
            (.german, "übersetzen", .verb, nil), (.german, "Übersetzen", .noun, nil),
            (.german, "Eltern", .noun, nil), (.german, "Bank", .noun, .die),
            (.german, "Fernweh", .noun, .das), (.german, "Haus", nil, nil),
            (.german, "Band", nil, nil), (.english, "bank", nil, nil)
        ]
        for (language, word, pos, article) in samples {
            let page = await store.lookup(word)
            let row = try XCTUnwrap(page.results.first { $0.lang == language && $0.headword == word }, word)
            XCTAssertEqual(row.grammar?.partOfSpeech, pos, word)
            XCTAssertEqual(row.grammar?.article, article, word)
            print("U9 \(language.rawValue) \(word) POS=\(row.grammar?.partOfSpeech.rawValue ?? "-") article=\(row.grammar?.article?.rawValue ?? "-")")
        }

        let query = "aus"
        let plain = await baseline.lookup(query)
        let labeled = await store.lookup(query)
        XCTAssertEqual(plain.results.count, DictionaryStore.defaultResultLimit)
        var rows = labeled.results
        for index in rows.indices { rows[index].grammar = nil }
        XCTAssertEqual(rows, plain.results)
        let labels = labeled.results.compactMap(\.grammar)
        XCTAssertFalse(labels.isEmpty)
        print("U9 \(query) rows=\(rows.count) POS=\(labels.count) articles=\(labels.compactMap(\.article).count)")

        let clock = ContinuousClock()
        var without: [Duration] = []
        var withGrammar: [Duration] = []
        for _ in 0..<51 {
            without.append(await clock.measure { _ = await baseline.lookup(query) })
            withGrammar.append(await clock.measure { _ = await store.lookup(query) })
        }
        print("U9 median of 51 warm full pages without=\(without.sorted()[25]) with=\(withGrammar.sorted()[25])")
    }
}
