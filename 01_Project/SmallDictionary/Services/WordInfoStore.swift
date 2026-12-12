import Foundation
import os
import SQLite3

/// Only accepted exact dictionary keys reach this store. No folding, prefix
/// search or translation lookup occurs on the supplemental connection.
actor WordInfoStore: WordInfoProviding {
    private let databaseURL: URL?
    private let logger = Logger(subsystem: "com.lucesumbrarum.SmallDictionary", category: "WordInfoStore")

    // Injected by tests to cancel deterministically with a live SQLite cursor.
    private let didReadRow: (@Sendable () -> Void)?

    init(databaseURL: URL?, didReadRow: (@Sendable () -> Void)? = nil) {
        self.didReadRow = didReadRow
        self.databaseURL = databaseURL
    }

    enum Failure: Error, Equatable {
        case missingResource
        case sqlite(Int32)
        case wrongVersion(Int)
        case malformedRow
    }

    // Shared with EXPLAIN QUERY PLAN tests.
    static let termsSQL = """
        SELECT group_position, gloss, term_position, text, tag, relation
        FROM word_terms WHERE lang = ?1 AND headword = ?2
        ORDER BY group_position, term_position
        """
    static let originsSQL = """
        SELECT position, text, source_title
        FROM word_origins WHERE lang = ?1 AND headword = ?2
        ORDER BY position
        """

    func wordInfo(for keys: [WordInfo.Key]) async throws -> [WordInfo] {
        try Task.checkCancellation()
        guard !keys.isEmpty else { return [] }
        do {
            guard let databaseURL else { throw Failure.missingResource }
            return try read(keys, at: databaseURL)
        } catch let failure as Failure {
            // SQLite can report SQLITE_INTERRUPT during prepare or step.
            try Task.checkCancellation()
            // Failure carries only categories and numeric codes, never query text.
            logger.error("Supplemental lookup failed: \(String(describing: failure), privacy: .public)")
            throw failure
        }
    }

    /// Keep handles within one synchronous actor turn. Open once per batch so
    /// that a missing or damaged file can be replaced before the next request.
    private func read(_ keys: [WordInfo.Key], at url: URL) throws -> [WordInfo] {
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_PRIVATECACHE, nil)
        defer { sqlite3_close_v2(handle) }
        guard status == SQLITE_OK, let db = handle else { throw Failure.sqlite(status) }
        sqlite3_progress_handler(db, 100, { _ in Task.isCancelled ? 1 : 0 }, nil)

        func prepare(_ sql: String) throws -> OpaquePointer {
            var statement: OpaquePointer?
            let code = sqlite3_prepare_v2(db, sql, -1, &statement, nil)
            guard code == SQLITE_OK, let statement else { throw Failure.sqlite(code) }
            return statement
        }

        let version = try prepare("PRAGMA user_version")
        defer { sqlite3_finalize(version) }
        let result = sqlite3_step(version)
        guard result == SQLITE_ROW else { throw Failure.sqlite(result) }
        let value = Int(sqlite3_column_int(version, 0))
        guard value == WordInfo.schemaVersion else { throw Failure.wrongVersion(value) }

        let terms = try prepare(Self.termsSQL)
        defer { sqlite3_finalize(terms) }
        let origins = try prepare(Self.originsSQL)
        defer { sqlite3_finalize(origins) }

        var seen = Set<WordInfo.Key>()
        var batch: [WordInfo] = []
        for key in keys {
            try Task.checkCancellation()
            guard seen.insert(key).inserted else { continue }
            var groups: [WordInfo.Group] = []
            var groupID: Int?
            var gloss: String?
            var members: [WordInfo.Term] = []
            try rows(terms, key: key) { row in
                let id = Int(sqlite3_column_int64(row, 0))
                if let groupID, groupID != id {
                    groups.append(.init(id: groupID, gloss: gloss, terms: members))
                    members = []
                }
                groupID = id
                gloss = text(row, 1)
                guard let term = text(row, 3), let relation = text(row, 5).flatMap(WordInfo.Relation.init(rawValue:))
                else { throw Failure.malformedRow }
                members.append(.init(id: Int(sqlite3_column_int64(row, 2)), text: term,
                                     tag: text(row, 4), relation: relation))
            }
            if let groupID { groups.append(.init(id: groupID, gloss: gloss, terms: members)) }

            var histories: [WordInfo.Origin] = []
            try rows(origins, key: key) { row in
                guard let prose = text(row, 1), let title = text(row, 2) else { throw Failure.malformedRow }
                histories.append(.init(id: Int(sqlite3_column_int64(row, 0)), text: prose, sourceTitle: title))
            }
            batch.append(WordInfo(key: key, groups: groups, origins: histories))
        }
        try Task.checkCancellation()
        return batch
    }

    private func rows(_ statement: OpaquePointer, key: WordInfo.Key,
                      consume: (OpaquePointer) throws -> Void) throws {
        defer { sqlite3_reset(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in [key.language.rawValue, key.headword].enumerated() {
            let code = sqlite3_bind_text(statement, Int32(index + 1), value, Int32(value.utf8.count), transient)
            guard code == SQLITE_OK else { throw Failure.sqlite(code) }
        }
        while true {
            try Task.checkCancellation()
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                try consume(statement)
                didReadRow?()
            case SQLITE_DONE: return
            case let code: throw Failure.sqlite(code)
            }
        }
    }

    private func text(_ statement: OpaquePointer, _ column: Int32) -> String? {
        sqlite3_column_text(statement, column).map { String(cString: $0) }
    }
}
