import Foundation

/// Local supplemental data for one exact dictionary entry. Positions are stable
/// within a snapshot and scoped to their parent, never global selection IDs.
struct WordInfo: Equatable, Sendable {
    static let schemaVersion = 2

    struct Key: Hashable, Sendable {
        let language: DictionaryLanguage
        let headword: String

        init(language: DictionaryLanguage, headword: String) {
            self.language = language
            self.headword = headword.precomposedStringWithCanonicalMapping
        }
    }

    enum Relation: String, Sendable {
        case synonym, similar, opposite
    }

    struct Term: Identifiable, Equatable, Sendable {
        let id: Int
        let text: String
        let tag: String?
        let relation: Relation
    }

    struct Group: Identifiable, Equatable, Sendable {
        let id: Int
        let gloss: String?
        let terms: [Term]
    }

    struct Origin: Identifiable, Equatable, Sendable {
        let id: Int
        let text: String
        /// Original English Wiktionary page, including for lemma fallbacks.
        let sourceTitle: String
    }

    let key: Key
    let groups: [Group]
    let origins: [Origin]

    /// The Synonyms mode also contains similar terms and explicit opposites.
    var hasSynonyms: Bool { groups.contains { !$0.terms.isEmpty } }
    var hasOrigins: Bool { !origins.isEmpty }
}

protocol WordInfoProviding: Sendable {
    /// Return one result per distinct key in first-request order. Misses have
    /// empty groups and origins. Throw for cancellation or storage failures.
    func wordInfo(for keys: [WordInfo.Key]) async throws -> [WordInfo]
}

extension WordInfo {
    enum PartOfSpeech: String, Sendable {
        case noun, verb, adjective = "adj", adverb = "adv"
    }

    enum Article: String, Sendable {
        case der, die, das
    }

    struct Grammar: Equatable, Sendable {
        let partOfSpeech: PartOfSpeech
        let article: Article?
    }
}

protocol GrammarProviding: Sendable {
    /// Omit missing or unsupported labels. Version 1 has no grammar.
    func grammar(for keys: [WordInfo.Key]) async throws -> [WordInfo.Key: WordInfo.Grammar]
}
