import XCTest
import SQLite3
@testable import SmallDictionaryTestSupport

final class PersonalDictionaryStoreTests: XCTestCase {
    private func databaseURL() -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory.appending(path: "dictionary.sqlite3")
    }

    func testReopenEditAndDeleteOverride() async throws {
        let url = databaseURL()
        let store = PersonalDictionaryStore(databaseURL: url)
        var entry = PersonalDictionaryEntry(language: .german, headword: "Ausfall", translation: "service interruption",
                                            note: "network", showInReverse: true,
                                            original: .init(language: .german, headword: "Ausfall", translation: "failure"))
        try await store.save(entry)
        let reopened = PersonalDictionaryStore(databaseURL: url)
        let saved = try await reopened.entries()
        XCTAssertEqual(saved, [entry])
        entry.showInReverse = false
        entry.note = nil
        try await reopened.save(entry)
        let edited = try await store.entries()
        XCTAssertEqual(edited, [entry])
        try await store.delete(id: entry.id)
        let remaining = try await reopened.entries()
        XCTAssertTrue(remaining.isEmpty)
    }

    func testDuplicateSaveKeepsIdentityWithoutConflatingSpellingOrLanguage() async throws {
        let store = PersonalDictionaryStore(databaseURL: databaseURL())
        let entry = PersonalDictionaryEntry(language: .german, headword: "Maße", translation: "measurements")
        try await store.save(entry)
        var duplicate = entry
        duplicate.id = UUID()
        let saved = try await store.save(duplicate)
        XCTAssertEqual(saved.id, entry.id)
        duplicate.headword = "Masse"
        try await store.save(duplicate)
        duplicate.id = UUID()
        duplicate.language = .english
        try await store.save(duplicate)
        let entries = try await store.entries()
        XCTAssertEqual(entries.count, 3)
    }

    func testConcurrentSavesKeepBothEdits() async throws {
        let url = databaseURL()
        let first = PersonalDictionaryStore(databaseURL: url)
        let second = PersonalDictionaryStore(databaseURL: url)
        var a = PersonalDictionaryEntry(language: .english, headword: "a", translation: "one")
        var b = PersonalDictionaryEntry(language: .english, headword: "b", translation: "two")
        try await first.save(a)
        try await second.save(b)
        a.note = "first edit"
        b.note = "second edit"
        let firstEdit = a
        let secondEdit = b
        async let left = first.save(firstEdit)
        async let right = second.save(secondEdit)
        _ = try await (left, right)
        let edited = try await first.entries()
        XCTAssertEqual(edited.count, 2)
        XCTAssertTrue(edited.contains(a))
        XCTAssertTrue(edited.contains(b))
    }

    func testOverrideCannotHideAnotherPersonalEntry() async throws {
        let store = PersonalDictionaryStore(databaseURL: databaseURL())
        let added = PersonalDictionaryEntry(language: .english, headword: "failure", translation: "Ausfall")
        let replacement = PersonalDictionaryEntry(language: .english, headword: "failure", translation: "Ausfall",
                                                   original: .init(language: .english, headword: "failure", translation: "Fehler"))
        try await store.save(added)
        do {
            try await store.save(replacement)
            XCTFail("An override must not hide a different saved pair.")
        } catch {
            let entries = try await store.entries()
            XCTAssertEqual(entries, [added])
        }
    }

    func testReverseCollisionRejectsEitherDirectionAndPreservesSavedState() async throws {
        let store = PersonalDictionaryStore(databaseURL: databaseURL())
        let forward = PersonalDictionaryEntry(language: .german, headword: "Ausfall", translation: "failure",
                                              showInReverse: true)
        let backward = PersonalDictionaryEntry(language: .english, headword: "failure", translation: "Ausfall")
        try await store.save(forward)
        do {
            try await store.save(backward)
            XCTFail("An addition must not hide a saved reverse lookup.")
        } catch {
            let entries = try await store.entries()
            XCTAssertEqual(entries, [forward])
        }
        var oneWay = forward
        oneWay.showInReverse = false
        try await store.save(oneWay)
        try await store.save(backward)
        do {
            try await store.save(forward)
            XCTFail("Enabling reverse lookup must not hide another saved entry.")
        } catch {
            let entries = try await store.entries()
            XCTAssertEqual(entries, [backward, oneWay])
        }
    }

    func testEditPersistsNewestFirstWithSameIdentity() async throws {
        let url = databaseURL()
        let store = PersonalDictionaryStore(databaseURL: url)
        var first = PersonalDictionaryEntry(language: .english, headword: "word", translation: "Wort")
        let second = PersonalDictionaryEntry(language: .english, headword: "word", translation: "Vokabel")
        try await store.save(first)
        try await store.save(second)
        let before = try await store.entries()
        XCTAssertEqual(before, [second, first])
        first.note = "edited"
        try await store.save(first)
        let after = try await PersonalDictionaryStore(databaseURL: url).entries()
        XCTAssertEqual(after, [first, second])
    }

    func testFailedEditPreservesSavedPair() async throws {
        let url = databaseURL()
        let store = PersonalDictionaryStore(databaseURL: url)
        let original = PersonalDictionaryEntry(language: .english, headword: "word", translation: "Wort")
        let other = PersonalDictionaryEntry(language: .english, headword: "word", translation: "Vokabel")
        try await store.save(original)
        try await store.save(other)
        try installFailingInsertTrigger(at: url)
        var conflicting = original
        conflicting.note = "unsaved edit"
        do {
            try await store.save(conflicting)
            XCTFail("The SQLite trigger must abort this write.")
        } catch {
            let entries = try await store.entries()
            XCTAssertEqual(entries, [other, original])
        }
    }

    private func installFailingInsertTrigger(at url: URL) throws {
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE, nil)
        defer { sqlite3_close(handle) }
        XCTAssertEqual(status, SQLITE_OK)
        let db = try XCTUnwrap(handle)
        XCTAssertEqual(sqlite3_exec(db, """
            CREATE TRIGGER fail_write BEFORE INSERT ON entries
            BEGIN SELECT RAISE(ABORT, 'injected failure'); END
            """, nil, nil, nil), SQLITE_OK)
    }

}
