import Foundation
import SQLite3

struct PersonalDictionaryOriginal: Hashable, Sendable {
    let language: DictionaryLanguage
    let headword: String
    let translation: String
}

struct PersonalDictionaryEntry: Identifiable, Equatable, Sendable {
    var id = UUID()
    var language: DictionaryLanguage
    var headword: String
    var translation: String
    var note: String? = nil
    var showInReverse = false
    var original: PersonalDictionaryOriginal? = nil
}

private struct PersonalDictionaryError: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

actor PersonalDictionaryStore {
    private let databaseURL: URL
    private static let columns = "id, language, headword, translation, note, reverse, base_language, base_headword, base_translation"

    init(databaseURL: URL? = nil) {
        self.databaseURL = databaseURL ?? URL.applicationSupportDirectory
            .appending(path: "com.lucesumbrarum.SmallDictionary/PersonalDictionary.sqlite3")
    }

    private func withDatabase<T>(_ operation: (OpaquePointer) throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(databaseURL.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        defer { sqlite3_close(handle) }
        guard status == SQLITE_OK, let db = handle else {
            throw PersonalDictionaryError("Could not open the personal dictionary: " + String(cString: sqlite3_errmsg(handle)))
        }
        sqlite3_busy_timeout(db, 5000)
        let version = try rows(db, "PRAGMA user_version") { sqlite3_column_int($0, 0) }.first
        switch version {
        case 0:
            try execute(db, """
                BEGIN IMMEDIATE;
                CREATE TABLE IF NOT EXISTS entries (
                    id TEXT PRIMARY KEY NOT NULL, language TEXT NOT NULL, headword TEXT NOT NULL,
                    translation TEXT NOT NULL, note TEXT, reverse INTEGER NOT NULL,
                    base_language TEXT, base_headword TEXT, base_translation TEXT
                );
                CREATE UNIQUE INDEX IF NOT EXISTS personal_pair ON entries(language, headword, translation)
                    WHERE base_language IS NULL;
                CREATE UNIQUE INDEX IF NOT EXISTS replaced_pair ON entries(base_language, base_headword, base_translation)
                    WHERE base_language IS NOT NULL;
                PRAGMA user_version = 1;
                COMMIT;
                """)
        case 1: break
        default: throw PersonalDictionaryError("Unsupported personal dictionary format.")
        }
        return try operation(db)
    }

    func entries() throws -> [PersonalDictionaryEntry] {
        try withDatabase { db in
            try rows(db, "SELECT " + Self.columns + " FROM entries ORDER BY rowid DESC", map: decode)
        }
    }

    @discardableResult
    func save(_ entry: PersonalDictionaryEntry) throws -> PersonalDictionaryEntry {
        var entry = entry
        entry.headword = entry.headword.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.translation = entry.translation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entry.headword.isEmpty, !entry.translation.isEmpty else {
            throw PersonalDictionaryError("Enter both a headword and a translation.")
        }
        return try withDatabase { db in
            // Serialize identity resolution with the write, including writers in other processes.
            // Closing the connection rolls back an unfinished transaction on any thrown error.
            try execute(db, "BEGIN IMMEDIATE")
            let existing = try rows(db, "SELECT id FROM entries WHERE id = ?", [entry.id.uuidString], map: identifier)
            if existing.isEmpty {
                let duplicate: [UUID]
                if let original = entry.original {
                    duplicate = try rows(db, "SELECT id FROM entries WHERE base_language=? AND base_headword=? AND base_translation=?",
                                         [original.language.rawValue, original.headword, original.translation], map: identifier)
                } else {
                    duplicate = try rows(db, "SELECT id FROM entries WHERE base_language IS NULL AND language=? AND headword=? AND translation=?",
                                         [entry.language.rawValue, entry.headword, entry.translation], map: identifier)
                }
                if let id = duplicate.first { entry.id = id }
            }
            let others = try rows(db, "SELECT " + Self.columns + " FROM entries WHERE id <> ?",
                                  [entry.id.uuidString], map: decode)
            guard !others.contains(where: { sharesDisplayedPair(entry, $0) }) else {
                throw PersonalDictionaryError("This translation already exists in your personal dictionary.")
            }
            let values: [String?] = [entry.id.uuidString, entry.language.rawValue, entry.headword, entry.translation,
                                     entry.note, entry.showInReverse ? "1" : "0", entry.original?.language.rawValue,
                                     entry.original?.headword, entry.original?.translation]
            // Reinsertion gives this edit the newest rowid. The transaction preserves
            // the old row and its precedence if the insert or commit fails.
            try rows(db, "DELETE FROM entries WHERE id=?", [entry.id.uuidString]) { _ in () }
            try rows(db, "INSERT INTO entries (\(Self.columns)) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", values) { _ in () }
            try execute(db, "COMMIT")
            return entry
        }
    }

    // Compare using the same String equality as the lookup metadata keys, including
    // canonical Unicode equivalence. Folded spellings are distinct saved pairs.
    private func sharesDisplayedPair(_ entry: PersonalDictionaryEntry, _ other: PersonalDictionaryEntry) -> Bool {
        if entry.language == other.language {
            return entry.headword == other.headword && entry.translation == other.translation
        }
        return (entry.showInReverse || other.showInReverse)
            && entry.headword == other.translation && entry.translation == other.headword
    }

    func delete(id: UUID) throws {
        try withDatabase { db in
            _ = try rows(db, "DELETE FROM entries WHERE id=?", [id.uuidString]) { _ in () }
        }
    }

    private func identifier(_ statement: OpaquePointer) throws -> UUID {
        guard let value = column(statement, 0), let id = UUID(uuidString: value) else {
            throw PersonalDictionaryError("The personal dictionary contains an invalid entry ID.")
        }
        return id
    }

    private func decode(_ statement: OpaquePointer) throws -> PersonalDictionaryEntry {
        guard let raw = column(statement, 1), let language = DictionaryLanguage(rawValue: raw),
              let headword = column(statement, 2), let translation = column(statement, 3) else {
            throw PersonalDictionaryError("Could not read the personal dictionary entry.")
        }
        var original: PersonalDictionaryOriginal?
        if let base = column(statement, 6) {
            guard let language = DictionaryLanguage(rawValue: base), let headword = column(statement, 7),
                  let translation = column(statement, 8) else {
                throw PersonalDictionaryError("Could not read the original dictionary pair.")
            }
            original = .init(language: language, headword: headword, translation: translation)
        }
        return try .init(id: identifier(statement), language: language, headword: headword, translation: translation,
                         note: column(statement, 4), showInReverse: sqlite3_column_int(statement, 5) != 0, original: original)
    }

    private func column(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(decoding: UnsafeBufferPointer(start: pointer, count: Int(sqlite3_column_bytes(statement, index))), as: UTF8.self)
    }

    private func execute(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure(db) }
    }

    private func failure(_ db: OpaquePointer) -> PersonalDictionaryError {
        PersonalDictionaryError("Personal dictionary: " + String(cString: sqlite3_errmsg(db)))
    }

    @discardableResult
    private func rows<T>(_ db: OpaquePointer, _ sql: String, _ arguments: [String?] = [],
                         map: (OpaquePointer) throws -> T) throws -> [T] {
        var handle: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &handle, nil) == SQLITE_OK, let statement = handle else { throw failure(db) }
        defer { sqlite3_finalize(statement) }
        for (offset, value) in arguments.enumerated() {
            let index = Int32(offset + 1)
            let status: Int32
            if let value {
                status = sqlite3_bind_text(statement, index, value, Int32(value.utf8.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else {
                status = sqlite3_bind_null(statement, index)
            }
            guard status == SQLITE_OK else { throw failure(db) }
        }
        var results: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: results.append(try map(statement))
            case SQLITE_DONE: return results
            default: throw failure(db)
            }
        }
    }
}
