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
            INSERT INTO entry VALUES (4, 'en', 'Bank'), (5, 'de', 'Häuser');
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

    func testBothQueriesSearchCompositeIndexWithoutTableScans() throws {
        try fixture(at: temporaryURL()) { db in
            for sql in [WordInfoStore.termsSQL, WordInfoStore.originsSQL] {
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
