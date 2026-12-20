import Foundation
import SQLite3
import XCTest
@testable import SmallDictionaryTestSupport

final class PersonalLookupTests: XCTestCase {
    private var fixture: URL {
        get throws { try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fixture", withExtension: "sqlite3")) }
    }

    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    func testReplacementSurvivesBundleChangeAndRestoresCurrentBundle() async throws {
        let folder = try temporaryFolder()
        let personal = PersonalDictionaryStore(databaseURL: folder.appending(path: "personal.sqlite3"))
        let old = DictionaryStore(databaseURL: try fixture, personalStore: personal)
        var entry = PersonalDictionaryEntry(language: .german, headword: "Haus", translation: "dwelling",
                                           note: "residential", showInReverse: true,
                                           original: .init(language: .german, headword: "Haus", translation: "house"))
        try await personal.save(entry)
        let page = await old.lookup("Haus")
        let result = try XCTUnwrap(page.results.first)
        XCTAssertEqual(result.translations.first, "dwelling")
        XCTAssertFalse(result.translations.contains("house"))
        let target = try XCTUnwrap(LookupPresentation(query: "Haus", results: [result]).selectableTargets.first)
        XCTAssertEqual(target.text, "dwelling")
        XCTAssertTrue(target.displayText.contains("residential"))
        let substring = await old.lookup("aus")
        let substringHaus = try XCTUnwrap(substring.results.first { $0.headword == "Haus" })
        XCTAssertEqual(substringHaus.personalEntries["dwelling"], entry)
        XCTAssertFalse(substringHaus.translations.contains("house"))
        let reverse = await old.lookup("dwelling")
        XCTAssertEqual(reverse.results.first?.lang, .english)
        XCTAssertEqual(reverse.results.first?.personalEntries["Haus"], entry)

        entry.headword = "Wohnhaus"
        entry.showInReverse = false
        try await personal.save(entry)
        let moved = await old.lookup("Haus")
        XCTAssertFalse(try XCTUnwrap(moved.results.first).translations.contains("house"))
        let reversed = await old.lookup("dwelling")
        XCTAssertFalse(reversed.results.contains { $0.personalEntries["Haus"] != nil })

        let updated = folder.appending(path: "updated.sqlite3")
        try FileManager.default.copyItem(at: fixture, to: updated)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(updated.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        XCTAssertEqual(sqlite3_exec(db, "UPDATE lookup SET trans_list='new translation' WHERE written_rep='Haus'", nil, nil, nil), SQLITE_OK)
        let new = DictionaryStore(databaseURL: updated, personalStore: personal)
        let retained = await new.lookup("Wohnhaus")
        XCTAssertEqual(retained.results.first?.personalEntries["dwelling"], entry)
        try await personal.delete(id: entry.id)
        let restored = await new.lookup("Haus")
        XCTAssertEqual(restored.results.first?.translations, ["new translation"])
        let deleted = await new.lookup("Wohnhaus")
        XCTAssertFalse(deleted.results.contains { $0.personalEntries["dwelling"] != nil })
    }

    func testExactBeforePrefixLimitDirectionAndDeduplication() async throws {
        let folder = try temporaryFolder()
        let personal = PersonalDictionaryStore(databaseURL: folder.appending(path: "personal.sqlite3"))
        let store = DictionaryStore(databaseURL: try fixture, resultLimit: 3, personalStore: personal)
        for entry in [
            PersonalDictionaryEntry(language: .german, headword: "Hausrat", translation: "contents"),
            PersonalDictionaryEntry(language: .english, headword: "Haus", translation: "Name"),
            PersonalDictionaryEntry(language: .german, headword: "Haus", translation: "home"),
            PersonalDictionaryEntry(language: .german, headword: "houze", translation: "new word")
        ] { try await personal.save(entry) }
        let page = await store.lookup("haus")
        XCTAssertEqual(page.results.map(\.headword), ["Haus", "Haus", "Hausrat"])
        let de = try XCTUnwrap(page.results.first { $0.headword == "Haus" && $0.lang == .german })
        XCTAssertEqual(de.translations.first, "home")
        XCTAssertEqual(de.translations.filter { $0 == "home" }.count, 1)
        let typo = await store.lookup("houze")
        XCTAssertEqual(typo.results.first?.translations, ["new word"])
        XCTAssertTrue(typo.suggestions.isEmpty)
    }

    func testUnavailablePersonalStoreReturnsBundledResultsWithWarning() async throws {
        let personal = PersonalDictionaryStore(databaseURL: try temporaryFolder())
        let store = DictionaryStore(databaseURL: try fixture, personalStore: personal)
        let page = await store.lookup("Haus")
        XCTAssertEqual(page.results.first?.headword, "Haus")
        XCTAssertNotNil(page.personalDictionaryWarning)
    }
}
