import SQLite3
import XCTest
@testable import SmallDictionaryTestSupport

final class WordInfoContractTests: XCTestCase {
    func testSharedFixture() throws {
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(":memory:", &handle), SQLITE_OK)
        let db = try XCTUnwrap(handle)
        defer { sqlite3_close(db) }
        let scripts = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("scripts")
        for path in ["wordinfo/schema.sql", "tests/wordinfo-fixture.sql"] {
            let sql = try String(contentsOf: scripts.appendingPathComponent(path), encoding: .utf8)
            XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        }

        func rows<T>(_ sql: String, read: (OpaquePointer) throws -> T) throws -> [T] {
            var statement: OpaquePointer?
            XCTAssertEqual(sqlite3_prepare_v2(db, sql, -1, &statement, nil), SQLITE_OK,
                           String(cString: sqlite3_errmsg(db)))
            let stmt = try XCTUnwrap(statement)
            defer { sqlite3_finalize(stmt) }
            var result: [T] = []
            var status = sqlite3_step(stmt)
            while status == SQLITE_ROW {
                result.append(try read(stmt))
                status = sqlite3_step(stmt)
            }
            XCTAssertEqual(status, SQLITE_DONE)
            return result
        }

        XCTAssertEqual(try rows("PRAGMA user_version") { Int(sqlite3_column_int64($0, 0)) },
                       [WordInfo.schemaVersion])
        let grammar = try rows("SELECT pos, article FROM entry WHERE lang='de' AND headword='Bank'") { row in
            WordInfo.Grammar(
                partOfSpeech: try XCTUnwrap(WordInfo.PartOfSpeech(rawValue: String(cString: XCTUnwrap(sqlite3_column_text(row, 0))))),
                article: try XCTUnwrap(WordInfo.Article(rawValue: String(cString: XCTUnwrap(sqlite3_column_text(row, 1)))))
            )
        }
        XCTAssertEqual(grammar, [.init(partOfSpeech: .noun, article: .die)])
        let terms = try rows("""
            SELECT lang, headword, group_position, term_position, text, tag, relation, gloss
            FROM word_terms ORDER BY lang, headword, group_position, term_position
            """) { stmt in
            func text(_ i: Int32) -> String? { sqlite3_column_text(stmt, i).map { String(cString: $0) } }
            let key = WordInfo.Key(language: try XCTUnwrap(DictionaryLanguage(rawValue: try XCTUnwrap(text(0)))),
                                   headword: try XCTUnwrap(text(1)))
            let term = WordInfo.Term(id: Int(sqlite3_column_int64(stmt, 3)), text: try XCTUnwrap(text(4)),
                                     tag: text(5), relation: try XCTUnwrap(WordInfo.Relation(rawValue: try XCTUnwrap(text(6)))))
            return (key, Int(sqlite3_column_int64(stmt, 2)), term, text(7))
        }
        let bank = WordInfo.Key(language: .german, headword: "Bank")
        XCTAssertEqual(terms.map { $0.0 }, [bank, bank, .init(language: .german, headword: "Sitzbank")]
            + Array(repeating: WordInfo.Key(language: .english, headword: "bank"), count: 3))
        XCTAssertEqual(terms.map { $0.1 }, [1, 2, 1, 1, 1, 1])
        XCTAssertEqual(terms.map { $0.2.id }, [2, 1, 1, 1, 2, 3])
        XCTAssertEqual(terms.map { $0.2.relation }, [.synonym, .synonym, .synonym, .synonym, .similar, .opposite])
        XCTAssertEqual(terms.first?.2.tag, "ugs.")
        XCTAssertEqual(terms.last?.3, "money")
        let origins = try rows("""
            SELECT position, text, source_title FROM word_origins
            WHERE lang='de' AND headword='Bank' ORDER BY position
            """) { stmt in
            WordInfo.Origin(id: Int(sqlite3_column_int64(stmt, 0)),
                            text: String(cString: sqlite3_column_text(stmt, 1)),
                            sourceTitle: String(cString: sqlite3_column_text(stmt, 2)))
        }
        XCTAssertEqual(origins, [.init(id: 1, text: "Possibly first", sourceTitle: "Bank"),
                                 .init(id: 2, text: "Second", sourceTitle: "Bank")])
        let groups = terms.filter { $0.0 == bank }.map { WordInfo.Group(id: $0.1, gloss: $0.3, terms: [$0.2]) }
        let info = WordInfo(key: bank, groups: groups, origins: origins)
        XCTAssertTrue(info.hasSynonyms && info.hasOrigins)
        XCTAssertEqual(info.groups.first?.terms.first?.text, "Sitzbank")
    }

    func testAvailability() {
        let key = WordInfo.Key(language: .english, headword: "missing")
        let empty = WordInfo(key: key, groups: [], origins: [])
        XCTAssertFalse(empty.hasSynonyms || empty.hasOrigins)
        let history = WordInfo(key: key, groups: [], origins: [.init(id: 1, text: "Unknown", sourceTitle: "missing")])
        XCTAssertTrue(history.hasOrigins)
        XCTAssertFalse(history.hasSynonyms)
    }
}
