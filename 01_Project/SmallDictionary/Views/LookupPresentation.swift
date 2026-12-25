import Foundation

/// Grouping of one accepted page. Never classify against live field text.
struct LookupPresentation: Equatable, Sendable {
    enum Mode: Int, CaseIterable, Sendable {
        case translations = 1, synonyms, origins
    }

    enum TargetID: Hashable, Sendable {
        case headword(resultID: String, generation: UInt64)
        case translation(resultID: String, index: Int?, generation: UInt64)
        case term(key: WordInfo.Key, group: Int, occurrence: Int, generation: UInt64)

        var resultID: String {
            switch self {
            case .headword(let id, _), .translation(let id, _, _): id
            case .term(let key, _, _, _): "\(key.language.rawValue)/\(key.headword)"
            }
        }

        var isHeadword: Bool {
            if case .headword = self { return true }
            return false
        }

        var translationIndex: Int? {
            guard case .translation(_, let index, _) = self else { return nil }
            return index
        }
    }

    struct Target: Identifiable, Equatable, Sendable {
        let id: TargetID
        let text: String
        var region: String? = nil
        var note: String? = nil
        var matchRange: NSRange? = nil
        var isPersonal = false

        /// Keep usage labels out of the copy, lookup and identity paths.
        var displayText: String {
            let word = region.map { "\(text) (\($0))" } ?? text
            if let note, !note.isEmpty { return "\(word) — \(note)" }
            return isHeadwordFallback ? "\(word) (headword; no translation)" : word
        }

        var isHeadwordFallback: Bool {
            if case .translation(_, nil, _) = id { return true }
            return false
        }
    }

    struct Entry: Identifiable, Equatable, Sendable {
        let result: LookupResult
        let headword: Target
        let targets: [Target]
        var id: String { result.id }

        // Presentation only. Keep the selectable spelling and match range untouched.
        var article: String? {
            guard result.lang == .german, result.grammar?.partOfSpeech == .noun else { return nil }
            return result.grammar?.article?.rawValue
        }

        var partOfSpeech: String? {
            switch result.grammar?.partOfSpeech {
            case .noun: "noun"
            case .verb: "verb"
            case .adjective: "adjective"
            case .adverb: "adverb"
            case nil: nil
            }
        }

        init(result: LookupResult, generation: UInt64, query: String) {
            self.result = result
            let region = result.lang == .german ? GermanUsage.region(for: result.headword) : nil
            headword = Target(id: .headword(resultID: result.id, generation: generation),
                              text: result.headword, region: region,
                              matchRange: MatchRanges.utf16Range(in: result.headword, query: query))
            if result.translations.isEmpty {
                targets = [Target(id: .translation(resultID: result.id, index: nil, generation: generation), text: result.headword, region: region)]
            } else {
                targets = result.translations.enumerated().map { index, text in
                    let personal = result.personalEntries[text]
                    return Target(id: .translation(resultID: result.id, index: index, generation: generation),
                                  text: text, region: result.lang == .english ? GermanUsage.region(for: text) : nil,
                                  note: personal?.note, isPersonal: personal != nil)
                }
            }
        }
    }

    let query: String
    let exactEntries: [Entry]
    let relatedEntries: [Entry]
    let generation: UInt64
    let headwords: [Target]
    private let translationTargets: [Target]
    private(set) var mode: Mode = .translations

    struct TermRow: Equatable, Sendable {
        let target: Target
        let relation: WordInfo.Relation
        let tag: String?
    }

    struct TermGroup: Equatable, Sendable {
        let gloss: String?
        let rows: [TermRow]
    }

    struct SynonymSection: Equatable, Sendable {
        let key: WordInfo.Key
        let groups: [TermGroup]
    }

    private(set) var synonymSections: [SynonymSection] = []
    private(set) var originSections: [WordInfo] = []

    var exactKeys: [WordInfo.Key] {
        var seen = Set<WordInfo.Key>()
        return exactEntries.map { WordInfo.Key(language: $0.result.lang, headword: $0.result.headword) }
            .filter { seen.insert($0).inserted }
    }

    func column(for id: TargetID?) -> [Target] {
        mode == .translations && id?.isHeadword == true ? headwords : selectableTargets
    }

    var selectableTargets: [Target] {
        switch mode {
        case .translations: translationTargets
        case .synonyms: synonymSections.flatMap(\.groups).flatMap(\.rows).map(\.target)
        case .origins: []
        }
    }

    var canSwitchModes: Bool { !synonymSections.isEmpty || !originSections.isEmpty }

    func isEnabled(_ mode: Mode) -> Bool {
        switch mode {
        case .translations: !translationTargets.isEmpty
        case .synonyms: !synonymSections.isEmpty
        case .origins: !originSections.isEmpty
        }
    }

    mutating func selectMode(_ mode: Mode) {
        if isEnabled(mode) { self.mode = mode }
    }

    /// Keep the dictionary's exact-key ordering even if storage returns a different order.
    mutating func setWordInfo(_ records: [WordInfo]) {
        let ordered = exactKeys.compactMap { key in records.first { $0.key == key } }
        originSections = ordered.filter(\.hasOrigins)
        synonymSections = ordered.filter(\.hasSynonyms).map { record in
            let groups = record.groups.filter { !$0.terms.isEmpty }.map { group in
                let rows = group.terms.map { term in
                    let id = TargetID.term(key: record.key, group: group.id, occurrence: term.id, generation: generation)
                    return TermRow(target: Target(id: id, text: term.text), relation: term.relation, tag: term.tag)
                }
                return TermGroup(gloss: group.gloss, rows: rows)
            }
            return SynonymSection(key: record.key, groups: groups)
        }
        if !isEnabled(mode) { mode = .translations }
    }

    static let empty = LookupPresentation(query: "", results: [])

    init(query: String, results: [LookupResult], generation: UInt64 = 0) {
        self.generation = generation
        self.query = query
        let variants = Set(Fold.queryVariants(for: query.trimmingCharacters(in: .whitespacesAndNewlines)))
        let entries = results.map { Entry(result: $0, generation: generation, query: query) }
        exactEntries = entries.filter { variants.contains(Fold.fold($0.result.headword)) }
        relatedEntries = entries.filter { !variants.contains(Fold.fold($0.result.headword)) }
        let ordered = exactEntries + relatedEntries
        headwords = ordered.map(\.headword)
        translationTargets = ordered.flatMap(\.targets)
    }

    /// Nil suppresses the heading entirely when there are no related entries.
    var relatedHeading: String? {
        guard !relatedEntries.isEmpty else { return nil }
        guard !exactEntries.isEmpty else { return "Matches" }
        return relatedEntries.allSatisfy {
            $0.result.headword.split(whereSeparator: { $0.isWhitespace }).count > 1
        } ? "Related phrases" : "Related matches"
    }

    /// Mixed directions require labels on each entry instead of one section label.
    var relatedLanguage: DictionaryLanguage? {
        guard let first = relatedEntries.first?.result.lang,
              relatedEntries.allSatisfy({ $0.result.lang == first }) else { return nil }
        return first
    }
}
