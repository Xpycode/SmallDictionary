import Foundation

/// Session-only value owned by LookupViewModel. Never retain pages or generation-bound IDs.
struct LookupHistory: Sendable {
    struct Location: Equatable, Sendable {
        enum Kind: Hashable, Sendable {
            case headword, translation, fallback
            case term(gloss: String?, relation: WordInfo.Relation, tag: String?)
        }

        let key: WordInfo.Key
        let kind: Kind
        let text: String
        /// Counts only identical targets in this entry and sense.
        let occurrence: Int

        static func capture(_ id: LookupPresentation.TargetID?, in page: LookupPresentation) -> Self? {
            guard let id else { return nil }
            return locations(in: page).first { $0.id == id }?.location
        }

        func resolve(in page: LookupPresentation) -> LookupPresentation.TargetID? {
            Self.locations(in: page).first { $0.location == self }?.id
        }

        private static func locations(in page: LookupPresentation)
            -> [(id: LookupPresentation.TargetID, location: Self)] {
            var result: [(LookupPresentation.TargetID, Self)] = []
            switch page.mode {
            case .translations:
                for entry in page.exactEntries + page.relatedEntries {
                    let key = WordInfo.Key(language: entry.result.lang, headword: entry.result.headword)
                    result.append((entry.headword.id, Self(key: key, kind: .headword,
                                                          text: entry.headword.text, occurrence: 0)))
                    var counts: [String: Int] = [:]
                    for target in entry.targets {
                        let kind: Kind = target.isHeadwordFallback ? .fallback : .translation
                        let index = counts[target.text, default: 0]
                        counts[target.text] = index + 1
                        result.append((target.id, Self(key: key, kind: kind, text: target.text, occurrence: index)))
                    }
                }
            case .synonyms:
                for section in page.synonymSections {
                    var counts: [Kind: [String: Int]] = [:]
                    for group in section.groups {
                        for row in group.rows {
                            let kind = Kind.term(gloss: group.gloss, relation: row.relation, tag: row.tag)
                            let text = row.target.text
                            let index = counts[kind]?[text] ?? 0
                            counts[kind, default: [:]][text] = index + 1
                            result.append((row.target.id, Self(key: section.key, kind: kind,
                                                               text: text, occurrence: index)))
                        }
                    }
                }
            case .origins:
                break // No selectable targets to follow.
            }
            return result
        }
    }

    struct Anchor: Equatable, Sendable {
        let location: Location
        /// Viewport top minus the row's top, in points.
        let offset: CGFloat
    }

    struct Page: Equatable, Sendable {
        let query: String
        let mode: LookupPresentation.Mode
        let selection: Location?
        let anchor: Anchor?
    }

    enum Action: Sendable {
        case follow(Page)
        case back
        case fresh // Suggestion or recall
    }

    private(set) var recents: [String] = []
    private var chain: [Page] = []
    private var pending: (action: Action, query: String, generation: UInt64)?
    private var lastStagedGeneration: UInt64?

    var backDestination: Page? { chain.last }
    var isNavigating: Bool { pending != nil }

    /// Called only for an accepted, current result on action or dismissal.
    mutating func record(_ query: String) {
        let spelling = Self.normalized(query)
        guard !spelling.isEmpty else { return }
        recents.removeAll { $0 == spelling }
        recents.insert(spelling, at: 0)
        if recents.count > 10 { recents.removeLast() }
    }

    /// Allocate a new lookup generation for each attempt, including retries.
    @discardableResult
    mutating func stage(_ action: Action, query: String, generation: UInt64) -> Bool {
        let spelling = Self.normalized(query)
        guard !spelling.isEmpty, pending == nil,
              lastStagedGeneration.map({ generation > $0 }) ?? true else { return false }
        if case .back = action {
            guard let destination = backDestination, Self.normalized(destination.query) == spelling else {
                return false
            }
        }
        pending = (action, spelling, generation)
        lastStagedGeneration = generation
        return true
    }

    /// Requery the same destination after a save without losing the staged
    /// Back or follow action. Only the replacement page may commit it.
    mutating func retryPending(generation: UInt64) {
        guard let attempt = pending, generation > attempt.generation else { return }
        pending = (attempt.action, attempt.query, generation)
        lastStagedGeneration = generation
    }

    /// Call once results have settled, including any required mode restoration.
    /// A matching miss or failure consumes the attempt without changing either list.
    @discardableResult
    mutating func finish(query: String, generation: UInt64, success: Bool) -> Bool {
        guard let attempt = pending, attempt.generation == generation,
              attempt.query == Self.normalized(query) else { return false }
        pending = nil
        guard success else { return false }
        switch attempt.action {
        case .follow(let source):
            chain.append(source)
            if chain.count > 10 { chain.removeFirst() }
        case .back:
            chain.removeLast()
        case .fresh:
            chain.removeAll()
        }
        record(attempt.query)
        return true
    }

    mutating func cancel() {
        pending = nil
    }

    mutating func resetChain() {
        cancel()
        chain.removeAll()
    }

    mutating func clear() {
        resetChain()
        recents.removeAll()
    }

    private static func normalized(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
    }
}
