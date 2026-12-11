import XCTest
import SQLite3
@testable import SmallDictionaryTestSupport

/// Every database here is a uniquely named disposable fixture. No app, profile,
/// production database, clipboard or network access is involved.
final class SpellingSuggestionsTests: XCTestCase {
    func testAllFourEditsAndUnchangedExclusion() throws {
        let work = LookupWork(configuration: .init(now: { 0 }))
        work.beginSuggestions()
        for query in ["maintenancee", "maintenace", "maintenxnce", "maintenacne"] {
            let keys = try SpellingSuggestions.candidates(variants: [query], work: work)
            XCTAssertEqual(keys["maintenance"], 0, query)
            XCTAssertNil(keys[query])
        }
    }

    func testEligibilityBoundariesAndFoldVariants() throws {
        for query in ["abc", String(repeating: "a", count: 33), "two words", "abc1", "abc!", "abcd😀", "абвг"] {
            XCTAssertFalse(SpellingSuggestions.eligible(query), query)
        }
        XCTAssertTrue(SpellingSuggestions.eligible("abcd"))
        XCTAssertTrue(SpellingSuggestions.eligible(String(repeating: "a", count: 32)))
        for query in ["Schlüsel", "Straßf"] {
            XCTAssertTrue(SpellingSuggestions.eligible(Fold.queryVariants(for: query)[0]))
        }
        let work = LookupWork(configuration: .init(now: { 0 }))
        let keys = try SpellingSuggestions.candidates(variants: ["uebersetzugn", "ubersetzugn"], work: work)
        XCTAssertEqual(keys["uebersetzung"], 0)
        XCTAssertEqual(keys["ubersetzung"], 1)
        let shortCollapsed = try SpellingSuggestions.candidates(variants: ["aebe", "abe"], work: work)
        XCTAssertNil(shortCollapsed["abx"], "A three-letter collapsed input cannot generate edits.")
        let tooLongPlain = try SpellingSuggestions.candidates(
            variants: [String(repeating: "a", count: 33), "abcd"], work: work)
        XCTAssertTrue(tooLongPlain.isEmpty)
    }

    func testCandidateLengthThreeAndThirtyThree() throws {
        let work = LookupWork(configuration: .init(now: { 0 }))
        let four = try SpellingSuggestions.candidates(variants: ["abcd"], work: work)
        XCTAssertNotNil(four["abc"])
        let long = String(repeating: "a", count: 32)
        let keys = try SpellingSuggestions.candidates(variants: [long], work: work)
        XCTAssertNotNil(keys[long + "b"])
        XCTAssertLessThanOrEqual(keys.count, 1_721)
    }

    func testRealLookupEditsDiacriticsAndBothDirections() async throws {
        let fixture = try SuggestionFixture(rows: [
            .init("maintenance", "en", 10, 1), .init("Schlüssel", "de", 9, 1),
            .init("Übersetzung", "de", 8, 1), .init("Straße", "de", 7, 1)
        ])
        defer { fixture.remove() }
        let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: .init(now: { 0 }))
        for query in ["maintenancee", "maintenace", "maintenxnce", "maintenacne"] {
            let page = await store.lookup(query)
            XCTAssertEqual(page.state, .noMatch)
            XCTAssertEqual(page.suggestions.map(\.headword), ["maintenance"])
            XCTAssertEqual(page.suggestions.first?.lang, .english)
        }
        for (query, expected) in [("Schlüsel", "Schlüssel"), ("uebersetzugn", "Übersetzung"),
                                   ("übersetzugn", "Übersetzung"), ("Straßf", "Straße")] {
            let page = await store.lookup(query)
            XCTAssertEqual(page.suggestions.map(\.headword), [expected])
            XCTAssertEqual(page.suggestions.first?.lang, .german)
        }
        let before = try Data(contentsOf: fixture.url)
        _ = await store.lookup("maintenancee")
        XCTAssertEqual(try Data(contentsOf: fixture.url), before)
    }

    func testRankingPlainFirstNullLastBinaryTiesAndFoldDeduplication() async throws {
        let fixture = try SuggestionFixture(rows: [
            .init("uebersetzung", "en", nil, nil),
            .init("Übersetzung", "de", 999, 999),
            .init("Book", "en", 10, 2), .init("Book", "de", 10, 2),
            .init("book", "en", 10, 2), .init("boot", "de", 10, 2),
            .init("boon", "en", 10, nil), .init("box", "en", nil, 100)
        ])
        defer { fixture.remove() }
        let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: .init(now: { 0 }))
        let variants = await store.lookup("uebersetzugn")
        XCTAssertEqual(variants.suggestions.map(\.headword), ["uebersetzung", "Übersetzung"])
        let tied = await store.lookup("boox")
        XCTAssertEqual(tied.suggestions.map(\.headword), ["Book", "boot", "boon"])
        XCTAssertEqual(tied.suggestions.first?.lang, .german)
        for _ in 0..<3 {
            let again = await store.lookup("boox")
            XCTAssertEqual(again, tied)
        }
    }

    func testCanonicalEquivalentHeadwordsUseBinaryOrderBeforeLanguage() async throws {
        let decomposed = "Bo\u{0308}ok"
        let composed = "Böok"
        let fixture = try SuggestionFixture(rows: [
            .init(composed, "de", 10, 2), .init(decomposed, "en", 10, 2)
        ])
        defer { fixture.remove() }
        let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: .init(now: { 0 }))
        let page = await store.lookup("boox")
        XCTAssertEqual(page.suggestions.count, 1)
        XCTAssertEqual(Array(page.suggestions.first!.headword.utf8), Array(decomposed.utf8))
        XCTAssertEqual(page.suggestions.first?.lang, .english)
    }

    func testEveryOrdinaryTierSuppressesSuggestionGeneration() async throws {
        let fixture = try SuggestionFixture(rows: [
            .init("maintenance", "en", 1, nil), .init("Computerraum", "de", 1, nil),
            .init("Nebelschlussleuchte", "de", 1, nil)
        ])
        defer { fixture.remove() }
        let recorder = WorkRecorder()
        let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: .init(observe: { recorder.record($0) }))
        for query in ["maintenance", "mainten", "computerr", "Schlüssle"] {
            let page = await store.lookup(query)
            XCTAssertEqual(page.state, .results)
            XCTAssertTrue(page.suggestions.isEmpty)
        }
        XCTAssertEqual(recorder.count(.generation), 0)
    }

    func testExpiredBudgetDiscardsCompleteAndPartialWorkAtEachStage() async throws {
        let fixture = try SuggestionFixture(rows: [.init("maintenance", "en", 1, nil)])
        defer { fixture.remove() }
        for phase in [SuggestionWorkConfiguration.Phase.generation, .batch, .sqliteProgress, .ranking, .publication] {
            let recorder = WorkRecorder()
            let config = SuggestionWorkConfiguration(now: { recorder.time }, observe: {
                recorder.record($0)
                if $0 == phase { recorder.expire() }
            })
            let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: config)
            let page = await store.lookup("maintenancee")
            XCTAssertEqual(page.state, .noMatch)
            XCTAssertTrue(page.suggestions.isEmpty, "Expired at \(phase)")
            XCTAssertFalse(page.isCancelled)
            XCTAssertGreaterThan(recorder.count(phase), 0)
            let next = await store.lookup("maintenance")
            XCTAssertEqual(next.state, .results, "Handler must be removed after \(phase)")
        }
    }

    func testInFlightSQLiteCancellationDoesNotInterruptNextRequest() async throws {
        let fixture = try SuggestionFixture(rows: [.init("maintenance", "en", 1, nil)])
        defer { fixture.remove() }
        let entered = DispatchSemaphore(value: 0)
        let resume = DispatchSemaphore(value: 0)
        let recorder = WorkRecorder()
        let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: .init(
            now: { 0 }, observe: { phase in
                recorder.record(phase)
                if phase == .sqliteProgress && recorder.count(phase) == 1 {
                    entered.signal()
                    _ = resume.wait(timeout: .now() + 5)
                }
            }))
        let old = Task.detached { await store.lookup("maintenancee") }
        // Waiting happens off the actor and MainActor; this handshake proves the
        // task is cancelled while SQLite's own callback is in flight.
        let waitForEntry: @Sendable () -> Bool = { entered.wait(timeout: .now() + 5) == .success }
        let reached = await Task.detached { waitForEntry() }.value
        XCTAssertTrue(reached)
        old.cancel()
        let newer = Task.detached { await store.lookup("maintenancee") }
        resume.signal()
        let cancelled = await old.value
        XCTAssertTrue(cancelled.isCancelled)
        XCTAssertTrue(cancelled.suggestions.isEmpty)
        let fresh = await newer.value
        XCTAssertFalse(fresh.isCancelled)
        XCTAssertEqual(fresh.suggestions.map(\.headword), ["maintenance"])
    }

    func testSuggestionSQLFailureIsUnavailableAndNotPartialSuggestions() async throws {
        // Normal SQL is healthy but the required existing fold index is absent.
        let fixture = try SuggestionFixture(rows: [.init("maintenance", "en", 1, nil)], index: false)
        defer { fixture.remove() }
        let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: .init(now: { 0 }))
        let page = await store.lookup("maintenancee")
        guard case .databaseUnavailable = page.state else { return XCTFail("Expected database failure") }
        XCTAssertTrue(page.suggestions.isEmpty)
        let exact = await store.lookup("maintenance")
        XCTAssertEqual(exact.state, .results)
    }

    func testFailedOrdinaryTierCannotInitiateSuggestions() async throws {
        let fixture = try SuggestionFixture(rows: [])
        defer { fixture.remove() }
        let recorder = WorkRecorder()
        let store = DictionaryStore(databaseURL: fixture.url, suggestionConfiguration: .init(observe: { recorder.record($0) }))
        // Open succeeds, then this isolated fixture loses a required column. The
        // schema probe alone therefore cannot mask a later query-tier failure.
        try fixture.execute("ALTER TABLE lookup DROP COLUMN trans_list")
        let page = await store.lookup("maintenancee")
        guard case .databaseUnavailable = page.state else { return XCTFail("Failed tier became no-match") }
        XCTAssertTrue(page.suggestions.isEmpty)
        XCTAssertEqual(recorder.count(.generation), 0)
    }
}

private final class WorkRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var phases: [SuggestionWorkConfiguration.Phase] = []
    private var elapsed: UInt64 = 0
    var time: UInt64 { lock.withLock { elapsed } }
    func expire() { lock.withLock { elapsed = 50_000_000 } }
    func record(_ phase: SuggestionWorkConfiguration.Phase) { lock.withLock { phases.append(phase) } }
    func count(_ phase: SuggestionWorkConfiguration.Phase) -> Int { lock.withLock { phases.filter { $0 == phase }.count } }
}

private struct SuggestionFixture {
    struct Row {
        let headword: String
        let lang: String
        let score: Double?
        let importance: Double?
        init(_ headword: String, _ lang: String, _ score: Double?, _ importance: Double?) {
            self.headword = headword; self.lang = lang; self.score = score; self.importance = importance
        }
    }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("sd-suggestions-\(UUID().uuidString).sqlite3")
    init(rows: [Row], index: Bool = true) throws {
        try execute("CREATE TABLE lookup (lang TEXT, written_rep TEXT, fold TEXT, trans_list TEXT, max_score REAL, rel_importance REAL)")
        if index { try execute("CREATE INDEX idx_lookup_fold ON lookup(fold, lang, max_score DESC)") }
        for row in rows {
            func quoted(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "''") + "'" }
            let score = row.score.map(String.init(describing:)) ?? "NULL"
            let importance = row.importance.map(String.init(describing:)) ?? "NULL"
            try execute("INSERT INTO lookup VALUES (\(quoted(row.lang)), \(quoted(row.headword)), \(quoted(Fold.fold(row.headword))), 'translation', \(score), \(importance))")
        }
    }
    func execute(_ sql: String) throws {
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else {
            throw NSError(domain: "SuggestionFixture.open", code: 1)
        }
        defer { sqlite3_close(db) }
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw NSError(domain: String(cString: sqlite3_errmsg(db)), code: 2)
        }
    }
    func remove() {
        do { try FileManager.default.removeItem(at: url) }
        catch { XCTFail("Fixture cleanup failed: \(error)") }
    }
}
