import Foundation

// MARK: - DictionaryLanguage

/// Direction of a dictionary row: the language of the headword. Raw values are
/// the `lang` column values of the `lookup` table.
enum DictionaryLanguage: String, Sendable, Equatable, Hashable, CaseIterable {
    /// German headword, German → English entry.
    case german = "de"
    /// English headword, English → German entry.
    case english = "en"
}

// MARK: - LookupResult

/// One dictionary hit.
struct LookupResult: Sendable, Equatable {
    /// Language of the headword (lookup direction).
    let lang: DictionaryLanguage
    /// Headword as shown in the UI (`written_rep`).
    let headword: String
    /// Translations parsed from `trans_list`: pipe-separated, trimmed, empties
    /// dropped, order preserved.
    let translations: [String]
    /// WikDict ranking score, highest first. `nil` when the column is NULL.
    let maxScore: Double?
    /// Relative importance (frequency-derived). `nil` when NULL.
    let relImportance: Double?
    var personalEntries: [String: PersonalDictionaryEntry] = [:]
    /// Optional display metadata for this exact language and spelling.
    var grammar: WordInfo.Grammar? = nil
}

/// WikDict's compact translation lists omit usage regions. Match whole German
/// words only, never substrings or spelling patterns. See German Wiktionary
/// entries for Krankenkassa, Marille, Paradeiser and Velo.
enum GermanUsage {
    private static let variants = [
        "Krankenkassa": (preferred: "Krankenkasse", region: "Austria"),
        "Marille": (preferred: "Aprikose", region: "Austria"),
        "Paradeiser": (preferred: "Tomate", region: "Austria"),
        "Velo": (preferred: "Fahrrad", region: "Switzerland")
    ]

    static func region(for word: String) -> String? { variants[word]?.region }

    static func ordered(_ words: [String]) -> [String] {
        var result = words
        for word in words {
            guard let preferred = variants[word]?.preferred,
                  let index = result.firstIndex(of: word) else { continue }
            if let existing = result.firstIndex(of: preferred) {
                guard existing > index else { continue }
                result.remove(at: existing)
            }
            result.insert(preferred, at: index)
        }
        return result
    }
}

// MARK: - TransListParser

/// Splits the `trans_list` column ("house | home | household", with stray
/// blanks and empty segments) into clean translation strings.
enum TransListParser {
    static func parse(_ rawList: String) -> [String] {
        rawList
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - LookupState

/// Outcome of a lookup.
enum LookupState: Sendable, Equatable {
    /// The lookup ran and produced at least one result (`results` is non-empty).
    case results
    /// The lookup ran against a healthy database but matched nothing.
    case noMatch
    /// The database is missing, unreadable or corrupt — `results` is empty and
    /// the page must NOT be presented as "no matches found". Keep diagnostics in the store.
    case databaseUnavailable
}

/// An explicit lookup action, never a translation/copy target.
struct SpellingSuggestion: Sendable, Equatable, Identifiable {
    let fold: String
    let headword: String
    let lang: DictionaryLanguage
    var id: String { fold }
}

// MARK: - LookupPage

/// The full answer to one lookup: the result list (already tier-ordered, score-
/// ranked, deduplicated and capped) plus the state the UI should present.
struct LookupPage: Sendable, Equatable {
    /// Tier-ordered hits: exact matches, then prefix matches, then (only when
    /// the cheaper tiers found too little) substring matches; within a tier
    /// ordered by `maxScore` descending. Empty unless `state == .results`.
    let results: [LookupResult]
    let state: LookupState
    let suggestions: [SpellingSuggestion]
    /// Cancelled pages are transport outcomes only; consumers must not publish them.
    var personalDictionaryWarning: String? = nil
    let isCancelled: Bool

    init(results: [LookupResult], state: LookupState,
         suggestions: [SpellingSuggestion] = [], isCancelled: Bool = false) {
        self.results = results
        self.state = state
        self.suggestions = suggestions
        self.isCancelled = isCancelled
    }

    static let cancelled = LookupPage(results: [], state: .noMatch, isCancelled: true)

    /// A successful, non-empty page.
    static func loaded(_ results: [LookupResult]) -> LookupPage {
        LookupPage(results: results, state: .results)
    }

    /// A healthy database that simply had nothing to say about the query.
    static let noMatch = LookupPage(results: [], state: .noMatch)

    /// A database that could not be opened or read. Never render this as
    /// "no results" — it is an infrastructure error the user cannot fix by
    /// retyping the query.
    static let databaseUnavailable = LookupPage(results: [], state: .databaseUnavailable)
}
