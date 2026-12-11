import Foundation

/// Immutable grouping of one accepted page. Never classify against live field text.
struct LookupPresentation: Equatable, Sendable {
    struct TargetID: Hashable, Sendable {
        let resultID: String
        /// Nil is the explicit headword fallback for an entry without translations.
        let translationIndex: Int?
    }

    struct Target: Identifiable, Equatable, Sendable {
        let id: TargetID
        let text: String
        var isHeadwordFallback: Bool { id.translationIndex == nil }
    }

    struct Entry: Identifiable, Equatable, Sendable {
        let result: LookupResult
        let targets: [Target]
        var id: String { result.id }

        init(result: LookupResult) {
            self.result = result
            if result.translations.isEmpty {
                targets = [Target(id: TargetID(resultID: result.id, translationIndex: nil), text: result.headword)]
            } else {
                targets = result.translations.enumerated().map { index, text in
                    Target(id: TargetID(resultID: result.id, translationIndex: index), text: text)
                }
            }
        }
    }

    let query: String
    let exactEntries: [Entry]
    let relatedEntries: [Entry]
    let selectableTargets: [Target]

    static let empty = LookupPresentation(query: "", results: [])

    init(query: String, results: [LookupResult]) {
        self.query = query
        let variants = Set(Fold.queryVariants(for: query.trimmingCharacters(in: .whitespacesAndNewlines)))
        let entries = results.map { Entry(result: $0) }
        exactEntries = entries.filter { variants.contains(Fold.fold($0.result.headword)) }
        relatedEntries = entries.filter { !variants.contains(Fold.fold($0.result.headword)) }
        selectableTargets = (exactEntries + relatedEntries).flatMap(\.targets)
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
