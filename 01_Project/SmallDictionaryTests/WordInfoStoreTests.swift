import SQLite3
import XCTest
@testable import SmallDictionaryTestSupport

final class WordInfoStoreTests: XCTestCase {
    private let bank = WordInfo.Key(language: .german, headword: "Bank")
    private let english = WordInfo.Key(language: .english, headword: "bank")

    private func temporaryURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("fixture.sqlite3")
    }

    private func fixture(at url: URL, extra: String = "", inspect: (OpaquePointer) throws -> Void = { _ in }) throws {
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &handle), SQLITE_OK)
        let db = try XCTUnwrap(handle)
        defer { sqlite3_close(db) }
        let scripts = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts")
        for path in ["wordinfo/schema.sql", "tests/wordinfo-fixture.sql"] {
            let sql = try String(contentsOf: scripts.appendingPathComponent(path), encoding: .utf8)
            XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        }
        XCTAssertEqual(sqlite3_exec(db, extra, nil, nil, nil), SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        try inspect(db)
    }

    func testOrderedBatchPreservesPositionsRelationsAndExactKeys() async throws {
        let url = try temporaryURL()
        try fixture(at: url, extra: """
            INSERT INTO entry(id, lang, headword) VALUES (4, 'en', 'Bank'), (5, 'de', 'Häuser');
            INSERT INTO origin VALUES (4, 1, 'Different language', 'Bank'), (5, 1, 'History', 'Haus');
            """)
        let store = WordInfoStore(databaseURL: url)
        let miss = WordInfo.Key(language: .german, headword: "bank")
        let capital = WordInfo.Key(language: .english, headword: "Bank")
        let seat = WordInfo.Key(language: .german, headword: "Sitzbank")
        let houses = WordInfo.Key(language: .german, headword: "Ha\u{308}user")
        let keys = [english, miss, bank, seat, capital, houses]
        let batch = try await store.wordInfo(for: [english, miss, english, bank, bank, seat, capital, houses])
        XCTAssertEqual(batch.map(\.key), keys)
        guard batch.count == keys.count else { return }
        XCTAssertEqual(batch[0].groups.map(\.gloss), ["money"])
        let terms = try XCTUnwrap(batch[0].groups.first).terms
        XCTAssertEqual(terms.map(\.id), [1, 2, 3])
        XCTAssertEqual(terms.map(\.relation), [.synonym, .similar, .opposite])
        XCTAssertEqual(batch[1], WordInfo(key: miss, groups: [], origins: []))
        XCTAssertEqual(batch[2].groups.map(\.id), [1, 2])
        XCTAssertEqual(batch[2].groups.first?.terms, [.init(id: 2, text: "Sitzbank", tag: "ugs.", relation: .synonym)])
        XCTAssertEqual(batch[2].origins.map(\.text), ["Possibly first", "Second"])
        XCTAssertTrue(batch[3].hasSynonyms && !batch[3].hasOrigins)
        XCTAssertEqual(batch[3].groups.first?.terms.first?.text, "Bank")
        XCTAssertTrue(batch[4].hasOrigins && !batch[4].hasSynonyms)
        XCTAssertEqual(batch[4].origins.first?.text, "Different language")
        XCTAssertEqual(batch[5].origins.first?.sourceTitle, "Haus")
    }

    func testAllQueriesSearchCompositeIndexWithoutTableScans() throws {
        try fixture(at: temporaryURL()) { db in
            for sql in [WordInfoStore.termsSQL, WordInfoStore.originsSQL, WordInfoStore.grammarSQL] {
                var statement: OpaquePointer?
                XCTAssertEqual(sqlite3_prepare_v2(db, "EXPLAIN QUERY PLAN " + sql, -1, &statement, nil), SQLITE_OK)
                let stmt = try XCTUnwrap(statement)
                defer { sqlite3_finalize(stmt) }
                var steps: [String] = []
                var code = sqlite3_step(stmt)
                while code == SQLITE_ROW {
                    steps.append(String(cString: sqlite3_column_text(stmt, 3)))
                    code = sqlite3_step(stmt)
                }
                XCTAssertEqual(code, SQLITE_DONE)
                XCTAssertTrue(steps.contains { $0.contains("SEARCH") && $0.contains("lang=? AND headword=?") },
                              steps.description)
                XCTAssertFalse(steps.contains { $0.contains("SCAN ") }, steps.description)
            }
        }
    }

    func testGrammarUsesExactKeysWithoutLoadingOtherTables() async throws {
        let url = try temporaryURL()
        try fixture(at: url, extra: """
            DROP VIEW word_terms;
            DROP VIEW word_origins;
            INSERT INTO entry(lang, headword, pos) VALUES ('de','Übersetzen','noun'), ('de','übersetzen','verb');
            """)
        let noun = WordInfo.Key(language: .german, headword: "U\u{308}bersetzen")
        let verb = WordInfo.Key(language: .german, headword: "übersetzen")
        let store = WordInfoStore(databaseURL: url)
        let result = try await store.grammar(for: [english, bank, bank, verb, noun,
            .init(language: .english, headword: "Bank"), .init(language: .german, headword: "uber")])
        XCTAssertEqual(result, [bank: .init(partOfSpeech: .noun, article: .die),
                                verb: .init(partOfSpeech: .verb, article: nil),
                                noun: .init(partOfSpeech: .noun, article: nil)])
    }

    func testLegacySnapshotDoesNotRequireGrammarColumns() async throws {
        let url = try temporaryURL()
        try fixture(at: url, extra: """
            PRAGMA user_version=1;
            ALTER TABLE entry RENAME TO original_entry;
            CREATE TABLE entry AS SELECT id,lang,headword FROM original_entry;
            """)
        let store = WordInfoStore(databaseURL: url)
        let grammar = try await store.grammar(for: [bank])
        XCTAssertTrue(grammar.isEmpty)
        let original = try await store.wordInfo(for: [bank])
        XCTAssertEqual(original.first?.origins.count, 2)
        XCTAssertEqual(original.first?.groups.count, 2)
    }

    func testGrammarRejectsMalformedFieldsIndependently() async throws {
        let url = try temporaryURL()
        try fixture(at: url, extra: """
            PRAGMA ignore_check_constraints=ON;
            UPDATE entry SET article='die'||char(0)||'x' WHERE id=1;
            UPDATE entry SET article='der', pos='noun' WHERE id=2;
            UPDATE entry SET pos='invalid', article='die' WHERE id=3;
            INSERT INTO entry(lang,headword,pos,article) VALUES ('de','gehen','verb','das');
            """)
        let verb = WordInfo.Key(language: .german, headword: "gehen")
        let result = try await WordInfoStore(databaseURL: url).grammar(for: [
            bank, english, verb, .init(language: .german, headword: "Sitzbank")])
        XCTAssertEqual(result, [bank: .init(partOfSpeech: .noun, article: nil),
                                english: .init(partOfSpeech: .noun, article: nil),
                                verb: .init(partOfSpeech: .verb, article: nil)])
    }

    func testGrammarRejectsUnsupportedSchemaAndCancelsDuringBatch() async throws {
        let url = try temporaryURL()
        try fixture(at: url, extra: "PRAGMA user_version=999")
        let store = WordInfoStore(databaseURL: url)
        do {
            _ = try await store.grammar(for: [bank])
            XCTFail("Unsupported schema accepted")
        } catch let failure as WordInfoStore.Failure {
            XCTAssertEqual(failure, .wrongVersion(999))
        }
        let valid = try temporaryURL()
        try fixture(at: valid)
        let cancelling = WordInfoStore(databaseURL: valid) { withUnsafeCurrentTask { $0?.cancel() } }
        let request = Task { [bank, english] in try await cancelling.grammar(for: [bank, english]) }
        do {
            _ = try await request.value
            XCTFail("Returned partial grammar")
        } catch is CancellationError {}
    }

    func testCancellationLeavesNextRequestUsable() async throws {
        let url = try temporaryURL()
        try fixture(at: url)
        let store = WordInfoStore(databaseURL: url)
        let request = Task { [bank] in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.wordInfo(for: [bank])
        }
        do {
            _ = try await request.value
            XCTFail("Cancelled batch returned data")
        } catch is CancellationError {}
        let retry = try await store.wordInfo(for: [bank])
        XCTAssertEqual(retry.first?.origins.count, 2)
    }

    func testCancellationWithLiveCursorDoesNotReturnPartialBatch() async throws {
        let url = try temporaryURL()
        try fixture(at: url)
        let store = WordInfoStore(databaseURL: url) {
            withUnsafeCurrentTask { $0?.cancel() }
        }
        let request = Task { [bank, english] in
            try await store.wordInfo(for: [bank, english])
        }
        do {
            _ = try await request.value
            XCTFail("Cancelled cursor returned a batch")
        } catch is CancellationError {}
        // A new connection can write immediately, proving the reader released its lock.
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &handle), SQLITE_OK)
        let db = try XCTUnwrap(handle)
        defer { sqlite3_close(db) }
        XCTAssertEqual(sqlite3_exec(db, "BEGIN EXCLUSIVE; ROLLBACK", nil, nil, nil), SQLITE_OK)
    }

    func testMissingCorruptAndIncompatibleDataRecoverIndependentlyOfTranslations() async throws {
        let url = try temporaryURL()
        let store = WordInfoStore(databaseURL: url)
        let translations = DictionaryStore(databaseURL: try XCTUnwrap(
            Bundle(for: DictionaryStoreTests.self).url(forResource: "fixture", withExtension: "sqlite3")))
        let before = await translations.lookup("haus")
        XCTAssertEqual(before.state, .results)
        let empty = try await store.wordInfo(for: [])
        XCTAssertTrue(empty.isEmpty)

        func expectFailure(_ expected: WordInfoStore.Failure) async throws {
            do {
                _ = try await store.wordInfo(for: [bank])
                XCTFail("Invalid database returned data")
            } catch let failure as WordInfoStore.Failure {
                XCTAssertEqual(failure, expected)
            }
            let page = await translations.lookup("haus")
            XCTAssertEqual(page.results, before.results)
        }

        try await expectFailure(.sqlite(SQLITE_CANTOPEN))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        try Data(repeating: 0x41, count: 512).write(to: url)
        try await expectFailure(.sqlite(SQLITE_NOTADB))
        try FileManager.default.removeItem(at: url)
        try fixture(at: url, extra: "PRAGMA user_version = 999")
        try await expectFailure(.wrongVersion(999))
        try FileManager.default.removeItem(at: url)
        try fixture(at: url)
        let recovered = try await store.wordInfo(for: [bank])
        XCTAssertEqual(recovered.first?.groups.count, 2)
    }
}
