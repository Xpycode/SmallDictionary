import Foundation
import os
import SQLite3

// MARK: - SQLiteDatabase (private)

/// Wrapper around a read-only SQLite connection plus the low-level query
/// plumbing. `@unchecked Sendable` is safe because the handle is only ever used
/// from the `DictionaryStore` actor (one caller at a time); SQLite is opened in
/// serialized mode on top of that.
///
/// Lives in a plain final class, not the actor, because an actor's `deinit` is
/// nonisolated under Swift 6 and may not touch the non-Sendable
/// `OpaquePointer` — the class's own `deinit` closes the connection instead.
private final class SQLiteDatabase: @unchecked Sendable {

    struct Row: Sendable {
        let fold: String
        let lang: String
        let headword: String
        let transList: String
        let maxScore: Double?
        let relImportance: Double?
    }

    struct QueryError: Error, CustomStringConvertible {
        let operation: String
        let sqliteMessage: String
        var description: String { "\(operation) failed: \(sqliteMessage)" }
    }

    /// Makes SQLite copy bound strings that may outlive the statement step
    /// (the SQLite3 module does not export the SQLITE_TRANSIENT macro).
    private static let transientDestructor = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let handle: OpaquePointer

    // MARK: Lifecycle

    struct OpenFailure: Error {
        let reason: String
    }

    /// Opens `url` read-only (SQLITE_OPEN_READONLY — this app never writes a
    /// dictionary database) and validates that the expected `lookup` schema is
    /// queryable. A missing file, permission problem or non-SQLite file all
    /// surface as a `.failure` reason — never as a crash.
    static func openReadOnly(at url: URL) -> Result<SQLiteDatabase, OpenFailure> {
        var handle: OpaquePointer?
        let rc = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        if rc != SQLITE_OK {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "sqlite error \(rc)"
            if let handle { sqlite3_close_v2(handle) }
            return .failure(OpenFailure(reason: "SQLite could not open \(url.path) read-only: \(message)."))
        }
        guard let handle else {
            return .failure(OpenFailure(reason: "SQLite opened \(url.path) but returned no connection."))
        }

        let database = SQLiteDatabase(handle: handle)
        do {
            // Probe query: proves the file really is the dictionary database
            // (garbage files open lazily and only fail here) and that the
            // schema matches the queries this store runs.
            _ = try database.rows(
                sql: "SELECT lang, written_rep, trans_list, max_score, rel_importance FROM lookup LIMIT 0",
                bind: { _ in }
            )
            return .success(database)
        } catch let error as QueryError {
            return .failure(OpenFailure(reason: "Dictionary database at \(url.path) is unusable: \(error)."))
        } catch {
            return .failure(OpenFailure(reason: "Dictionary database at \(url.path) is unusable: \(error)."))
        }
    }

    private init(handle: OpaquePointer) {
        self.handle = handle
    }

    deinit {
        sqlite3_close_v2(handle)
    }

    // MARK: Queries

    /// Runs a SELECT and collects all rows. The caller binds text parameters
    /// via `bind`; every statement is prepared fresh and finalized here.
    func rows(sql: String, work: LookupWork? = nil, bind: (OpaquePointer) -> Void) throws -> [Row] {
        try work?.check()
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw QueryError(
                operation: "preparing \(sql.prefix(60))…",
                sqliteMessage: String(cString: sqlite3_errmsg(handle))
            )
        }
        defer { sqlite3_finalize(statement) }

        bind(statement)

        var collected: [Row] = []
        while true {
            try work?.check()
            let rc = sqlite3_step(statement)
            if rc == SQLITE_ROW {
                collected.append(Self.row(from: statement))
            } else if rc == SQLITE_DONE {
                break
            } else {
                throw QueryError(
                    operation: "stepping \(sql.prefix(60))…",
                    sqliteMessage: String(cString: sqlite3_errmsg(handle))
                )
            }
        }
        return collected
    }

    /// The handler is installed and removed on the same actor turn. SQLite
    /// invokes it synchronously; its unretained context outlives every statement.
    func withProgress<T>(
        _ work: LookupWork,
        isolation: isolated (any Actor)? = #isolation,
        body: () throws -> T
    ) rethrows -> T {
        let context = Unmanaged.passUnretained(work).toOpaque()
        sqlite3_progress_handler(handle, 100, { context in
            guard let context else { return 0 }
            let work = Unmanaged<LookupWork>.fromOpaque(context).takeUnretainedValue()
            do { try work.check(.sqliteProgress); return 0 }
            catch { return 1 }
        }, context)
        defer { sqlite3_progress_handler(handle, 0, nil, nil) }
        return try body()
    }

    /// Binds `text` to parameter `index` (1-based) as a transient SQLite TEXT value.
    static func bindText(_ text: String, at index: Int32, to statement: OpaquePointer) {
        sqlite3_bind_text(statement, index, text, -1, transientDestructor)
    }

    private static func row(from statement: OpaquePointer) -> Row {
        func text(_ index: Int32) -> String {
            guard let cString = sqlite3_column_text(statement, index) else { return "" }
            return String(cString: cString)
        }
        func optionalDouble(_ index: Int32) -> Double? {
            sqlite3_column_type(statement, index) == SQLITE_NULL ? nil : sqlite3_column_double(statement, index)
        }
        return Row(
            fold: sqlite3_column_count(statement) > 5 ? text(5) : "",
            lang: text(0),
            headword: text(1),
            transList: text(2),
            maxScore: optionalDouble(3),
            relImportance: optionalDouble(4)
        )
    }
}

// MARK: - DictionaryStore

/// Owner of the dictionary database connection and the lookup engine.
///
/// Query tiers (shape measured on the real 275k-row database — keep it):
/// 1. Exact: `fold = ?` — index-served, ~0.14 ms.
/// 2. Prefix range: `fold >= ? AND fold < ? || X'FF'` — index-served, ~0.04 ms.
///    NEVER a prefix LIKE (unindexable, ~45 ms).
/// 3. Substring: `fold LIKE '%' || ? || '%'` — runs ONLY when tiers 1–2 found
///    too little, costs 3–85 ms.
///
/// Every tier runs against BOTH query fold variants (plain and
/// digraph-collapsed) — see `Fold.queryVariants(for:)` for why the collapse
/// needs the plain variant as a companion.
actor DictionaryStore {

    // MARK: - Constants

    /// Hard cap on results per lookup (plan: 50 rows total).
    public static let defaultResultLimit = 50

    /// Below this many exact+prefix hits, the substring tier is worth its cost.
    public static let defaultSubstringFallbackThreshold = 10

    /// App-bundle resource name of the production database (Resources/Dictionary.sqlite3).
    private static let bundledDatabaseName = "Dictionary"

    private static let logger = Logger(
        subsystem: "com.lucesumbrarum.SmallDictionary",
        category: "DictionaryStore"
    )

    // MARK: - SQL
    //
    // `written_rep` tiebreak keeps ordering deterministic when scores tie
    // (the fixture has many rows at the default score of 12).

    private static let exactSQL = """
        SELECT lang, written_rep, trans_list, max_score, rel_importance
        FROM lookup
        WHERE fold = ?1
        ORDER BY max_score DESC, written_rep
        LIMIT ?2
        """

    private static let prefixSQL = """
        SELECT lang, written_rep, trans_list, max_score, rel_importance
        FROM lookup
        WHERE fold >= ?1 AND fold < CAST(?1 || X'FF' AS TEXT)
        ORDER BY max_score DESC, written_rep
        LIMIT ?2
        """

    // The CAST pins the upper bound to TEXT: X'FF' is a BLOB, and a
    // text || blob result must never compare as BLOB (text < blob is always
    // true in SQLite, which would silently unbound the range). Every valid
    // UTF-8 byte is < 0xFF, so `query || X'FF'` is strictly greater than any
    // string starting with `query` — an exclusive prefix upper bound.
    //
    // NOTE on the ESCAPE literal: in Swift `\'` is an escaped single quote, so
    // the SQL needs '\\' to end up with the single backslash character.
    private static let substringSQL = """
        SELECT lang, written_rep, trans_list, max_score, rel_importance
        FROM lookup
        WHERE fold LIKE ?1 ESCAPE '\\'
        ORDER BY max_score DESC, written_rep
        LIMIT ?2
        """

    // MARK: - State

    private enum Backend {
        case ready(SQLiteDatabase)
        case unavailable
    }

    private let personalStore: PersonalDictionaryStore?
    private let grammarProvider: (any GrammarProviding)?
    private let backend: Backend
    private let suggestionConfiguration: SuggestionWorkConfiguration
    private let resultLimit: Int
    private let substringFallbackThreshold: Int

    // MARK: - Init

    /// Opens the dictionary database at `databaseURL` read-only.
    ///
    /// A missing, unreadable or corrupt file is NOT an error at construction:
    /// the store records the failure and every `lookup` answers with a
    /// `.databaseUnavailable` page — never a crash, never a silent empty
    /// result. Callers that want to fail fast can consult the first lookup's
    /// state.
    ///
    /// - Parameters:
    ///   - databaseURL: SQLite file to open (tests use the bundled fixture).
    ///   - resultLimit: Maximum number of hits per lookup (default 50).
    ///   - substringFallbackThreshold: Run the substring tier only when
    ///     exact+prefix find fewer hits than this.
    public init(
        databaseURL: URL,
        resultLimit: Int = DictionaryStore.defaultResultLimit,
        substringFallbackThreshold: Int = DictionaryStore.defaultSubstringFallbackThreshold,
        suggestionConfiguration: SuggestionWorkConfiguration = .init(),
        personalStore: PersonalDictionaryStore? = nil,
        grammarProvider: (any GrammarProviding)? = nil
    ) {
        self.backend = Self.makeBackend(at: databaseURL)
        self.personalStore = personalStore
        self.grammarProvider = grammarProvider
        self.suggestionConfiguration = suggestionConfiguration
        self.resultLimit = max(1, resultLimit)
        self.substringFallbackThreshold = max(0, substringFallbackThreshold)
    }

    /// Opens the app's bundled database (Resources/Dictionary.sqlite3 in
    /// Bundle.main). When the resource is absent (e.g. inside the unit-test
    /// host) the store is created in the `.databaseUnavailable` state.
    ///
    /// Missing supplemental data simply leaves grammar labels absent.
    ///
    /// - Note: Deliberately a designated (not convenience) initializer —
    ///   actors do not support convenience initializers.
    public init(
        resultLimit: Int = DictionaryStore.defaultResultLimit,
        substringFallbackThreshold: Int = DictionaryStore.defaultSubstringFallbackThreshold,
        suggestionConfiguration: SuggestionWorkConfiguration = .init(),
        personalStore: PersonalDictionaryStore? = nil
    ) {
        if let url = Bundle.main.url(
            forResource: Self.bundledDatabaseName, withExtension: "sqlite3"
        ) {
            self.backend = Self.makeBackend(at: url)
        } else {
            Self.logger.error("Dictionary.sqlite3 was not found in the main bundle.")
            self.backend = .unavailable
        }
        self.grammarProvider = Bundle.main.url(forResource: "WordInfo", withExtension: "sqlite3")
            .map { WordInfoStore(databaseURL: $0) }
        self.personalStore = personalStore
        self.suggestionConfiguration = suggestionConfiguration
        self.resultLimit = max(1, resultLimit)
        self.substringFallbackThreshold = max(0, substringFallbackThreshold)
    }

    private static func makeBackend(at url: URL) -> Backend {
        switch SQLiteDatabase.openReadOnly(at: url) {
        case .success(let database):
            return .ready(database)
        case .failure(let failure):
            Self.logger.error("Could not load dictionary: \(failure.reason, privacy: .private)")
            return .unavailable
        }
    }

    // MARK: - Lookup

    /// Looks up `query` and returns a page of tier-ordered, deduplicated,
    /// capped results (exact hits first, then prefix, then substring), or a
    /// no-match / database-unavailable state.
    ///
    /// Trims surrounding whitespace so stray spaces cannot turn an exact match
    /// into a miss; a query that folds to nothing answers `.noMatch` (running
    /// the tiers with an empty key would range-scan the whole table).
    ///
    /// Cancellation-safe: all mutable state lives inside this actor, the SQLite
    /// connection is used only from it, and cooperative cancellation is
    /// checked between tiers and inside SQLite — cancellation returns a transport-only page.
    func lookup(_ query: String) async -> LookupPage {
        guard !Task.isCancelled else { return .cancelled }
        let database: SQLiteDatabase
        switch backend {
        case .ready(let db):
            database = db
        case .unavailable:
            return .databaseUnavailable
        }

        let variants = Fold.queryVariants(for: query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !variants.isEmpty else { return .noMatch }

        var entries: [PersonalDictionaryEntry] = []
        var warning: String?
        do {
            entries = try await personalStore?.entries() ?? []
        } catch {
            warning = "Could not read the personal dictionary."
            Self.logger.error("Personal dictionary read failed: \(error.localizedDescription, privacy: .private)")
        }
        guard !Task.isCancelled else { return .cancelled }
        let overlay = PersonalOverlay(entries: entries, variants: variants)
        let work = LookupWork(configuration: suggestionConfiguration)
        var page: LookupPage = database.withProgress(work) {
            var tierFailed = false
            var results: [LookupResult] = []
            var seen: Set<SeenKey> = []
            // A moved override can remove one bundled row. Fetch enough to refill its slot.
            let tierLimit = Int32(clamping: resultLimit + overlay.originals.count)

            func append(_ rows: [SQLiteDatabase.Row]) {
                for row in rows {
                    let key = SeenKey(lang: row.lang, headword: row.headword)
                    guard let lang = DictionaryLanguage(rawValue: row.lang),
                          seen.insert(key).inserted else { continue }
                    if let result = overlay.result(key, language: lang, row: row) { results.append(result) }
                }
            }

            func appendPersonal(_ keys: [SeenKey]) {
                for key in keys {
                    guard results.count < resultLimit, !Task.isCancelled else { break }
                    guard !seen.contains(key) else { continue }
                    guard let language = DictionaryLanguage(rawValue: key.lang) else { continue }
                    // Fetch the underlying row even when its bundled score falls below the tier limit.
                    do {
                        let rows = try database.rows(sql: """
                            SELECT lang, written_rep, trans_list, max_score, rel_importance FROM lookup
                            WHERE fold = ?1 AND lang = ?2 AND written_rep = ?3 ORDER BY max_score DESC LIMIT 1
                            """, work: work) {
                            SQLiteDatabase.bindText(Fold.fold(key.headword), at: 1, to: $0)
                            SQLiteDatabase.bindText(key.lang, at: 2, to: $0)
                            SQLiteDatabase.bindText(key.headword, at: 3, to: $0)
                        }
                        append(rows)
                    } catch {
                        tierFailed = true
                        Self.logger.error("Bundled personal-pair lookup failed: \(error.localizedDescription, privacy: .private)")
                    }
                    if seen.insert(key).inserted, let result = overlay.result(key, language: language, row: nil) {
                        results.append(result)
                    }
                }
            }

            func run(_ sql: String, _ bind: (OpaquePointer) -> Void) {
                do {
                    append(try database.rows(sql: sql, work: work, bind: bind))
                } catch {
                    tierFailed = true
                    Self.logger.error("Lookup tier failed: \(String(describing: error))")
                }
            }

            // Tier 1 — exact, both variants. Cheap, index-served.
            appendPersonal(overlay.exact)
            for variant in variants where !Task.isCancelled {
                run(Self.exactSQL) { statement in
                    SQLiteDatabase.bindText(variant, at: 1, to: statement)
                    sqlite3_bind_int(statement, 2, tierLimit)
                }
            }

            // Tier 2 — prefix range, both variants.
            appendPersonal(overlay.prefix)
            if results.count < resultLimit && !Task.isCancelled {
                for variant in variants where results.count < resultLimit && !Task.isCancelled {
                    run(Self.prefixSQL) { statement in
                        SQLiteDatabase.bindText(variant, at: 1, to: statement)
                        sqlite3_bind_int(statement, 2, tierLimit)
                    }
                }
            }

            // Tier 3 — substring, only when the cheap tiers found too little.
            if results.count < substringFallbackThreshold && !Task.isCancelled {
                for variant in variants where results.count < resultLimit && !Task.isCancelled {
                    run(Self.substringSQL) { statement in
                        SQLiteDatabase.bindText(Self.likePattern(variant), at: 1, to: statement)
                        sqlite3_bind_int(statement, 2, tierLimit)
                    }
                }
            }

            guard !Task.isCancelled else { return .cancelled }
            if !results.isEmpty { return .loaded(Array(results.prefix(resultLimit))) }
            if tierFailed { return .databaseUnavailable }
            do {
                work.beginSuggestions()
                let keys = try SpellingSuggestions.candidates(variants: variants, work: work)
                let orderedKeys = keys.keys.sorted()
                var matches: [SpellingSuggestions.Match] = []
                for offset in stride(from: 0, to: orderedKeys.count, by: 400) {
                    try work.check(.batch)
                    let batch = Array(orderedKeys[offset..<min(offset + 400, orderedKeys.count)])
                    let placeholders = Array(repeating: "?", count: batch.count).joined(separator: ",")
                    let rows = try database.rows(sql: """
                        SELECT lang, written_rep, trans_list, max_score, rel_importance, fold
                        FROM lookup INDEXED BY idx_lookup_fold WHERE fold IN (\(placeholders))
                        """, work: work) { statement in
                        for (index, key) in batch.enumerated() {
                            SQLiteDatabase.bindText(key, at: Int32(index + 1), to: statement)
                        }
                    }
                    for row in rows {
                        try work.check()
                        guard let priority = keys[row.fold],
                              let language = DictionaryLanguage(rawValue: row.lang),
                              (3...33).contains(row.fold.utf8.count),
                              row.fold.utf8.allSatisfy({ (97...122).contains($0) }) else { continue }
                        matches.append(.init(suggestion: .init(fold: row.fold, headword: row.headword, lang: language),
                                             priority: priority, maxScore: row.maxScore, relImportance: row.relImportance))
                    }
                }
                let suggestions = try SpellingSuggestions.ranked(matches, work: work)
                try work.check()
                return LookupPage(results: [], state: .noMatch, suggestions: suggestions)
            } catch {
                // SQLITE_INTERRUPT must be interpreted using this request's own
                // cancellation/deadline state, never mistaken for a database failure.
                do { try work.check() }
                catch LookupWork.Stop.cancelled { return .cancelled }
                catch { Self.logger.debug("Spelling suggestion deadline expired."); return .noMatch }
                Self.logger.error("Spelling suggestion lookup failed: \(String(describing: error))")
                return .databaseUnavailable
            }
        }
        // The overlay and tiers already deduplicated by language and spelling.
        // Read only the capped page, after releasing the SQLite progress handler.
        guard !Task.isCancelled, !page.isCancelled else { return .cancelled }
        if let grammarProvider, !page.results.isEmpty {
            let keys = page.results.map { WordInfo.Key(language: $0.lang, headword: $0.headword) }
            do {
                let labels = try await grammarProvider.grammar(for: keys)
                try Task.checkCancellation()
                var results = page.results
                for index in results.indices {
                    results[index].grammar = labels[keys[index]]
                }
                page = .loaded(results)
            } catch is CancellationError {
                return .cancelled
            } catch {
                guard !Task.isCancelled else { return .cancelled }
                Self.logger.error("Grammar unavailable. Returning dictionary results without labels.")
            }
        }
        page.personalDictionaryWarning = warning
        return page
    }

    private struct PersonalOverlay {
        var originals: Set<PersonalDictionaryOriginal> = []
        var exact: [SeenKey] = []
        var prefix: [SeenKey] = []
        var words: [SeenKey: [String]] = [:]
        var metadata: [SeenKey: [String: PersonalDictionaryEntry]] = [:]

        init(entries: [PersonalDictionaryEntry], variants: [String]) {
            for entry in entries {
                if let original = entry.original { originals.insert(original) }
                add(entry, language: entry.language, word: entry.headword, translation: entry.translation, variants: variants)
                if entry.showInReverse {
                    add(entry, language: entry.language == .english ? .german : .english,
                        word: entry.translation, translation: entry.headword, variants: variants)
                }
            }
        }

        private mutating func add(_ entry: PersonalDictionaryEntry, language: DictionaryLanguage,
                                  word: String, translation: String, variants: [String]) {
            let folded = Fold.fold(word)
            let key = SeenKey(lang: language.rawValue, headword: word)
            if words[key] == nil {
                if variants.contains(folded) {
                    exact.append(key)
                } else if variants.contains(where: { folded.hasPrefix($0) }) {
                    prefix.append(key)
                }
            }
            guard metadata[key]?[translation] == nil else { return }
            words[key, default: []].append(translation)
            metadata[key, default: [:]][translation] = entry
        }

        func result(_ key: SeenKey, language: DictionaryLanguage, row: SQLiteDatabase.Row?) -> LookupResult? {
            var translations = words[key] ?? []
            var unique = Set(translations)
            let bundled = row.map { TransListParser.parse($0.transList) } ?? []
            func isVisible(_ word: String) -> Bool {
                !originals.contains(.init(language: language, headword: key.headword, translation: word))
            }
            let remaining = bundled.filter(isVisible)
            let ordered = language == .english ? GermanUsage.ordered(remaining) : remaining
            translations.append(contentsOf: ordered.filter { isVisible($0) && unique.insert($0).inserted })
            guard bundled.isEmpty || !translations.isEmpty else { return nil }
            return LookupResult(lang: language, headword: key.headword, translations: translations,
                                maxScore: row?.maxScore, relImportance: row?.relImportance,
                                personalEntries: metadata[key] ?? [:])
        }
    }

    // MARK: - Helpers

    /// Escapes SQL LIKE wildcards in the folded query so `50%` or `an_underscore`
    /// cannot match half the dictionary. The statements above pair this with
    /// `ESCAPE '\'`.
    private static func likePattern(_ variant: String) -> String {
        var pattern = "%"
        for character in variant {
            switch character {
            case "\\", "%", "_": pattern.append("\\")
            default: break
            }
            pattern.append(character)
        }
        return pattern + "%"
    }

    /// Identity key for deduplicating rows across fold variants (the plain and
    /// collapsed variants can hit the same row).
    private struct SeenKey: Hashable {
        let lang: String
        let headword: String
    }
}
