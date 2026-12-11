import Foundation
import Synchronization

/// Test seams observe real work; production uses a monotonic clock and no observer.
struct SuggestionWorkConfiguration: Sendable {
    enum Phase: Sendable { case generation, batch, sqliteProgress, ranking, publication }
    var now: @Sendable () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }
    var observe: @Sendable (Phase) -> Void = { _ in }
    var budgetNanoseconds: UInt64 = 50_000_000
}

/// Lives only on the owning actor's synchronous request stack, including SQLite's
/// synchronous callback. Never calls sqlite3_interrupt, so late cancellation cannot
/// touch a subsequent request. No connection or task escapes through this object.
/// The deadline's one transition is mutex protected, making the callback context
/// checked-Sendable even where Swift treats synchronous nested closures as nonisolated.
final class LookupWork: Sendable {
    enum Stop: Error { case cancelled, deadline }
    let configuration: SuggestionWorkConfiguration
    private let start = Mutex<UInt64?>(nil)

    init(configuration: SuggestionWorkConfiguration) { self.configuration = configuration }

    func beginSuggestions() { start.withLock { $0 = configuration.now() } }

    func check(_ phase: SuggestionWorkConfiguration.Phase? = nil) throws {
        let startedAt = start.withLock { $0 }
        if let phase, startedAt != nil { configuration.observe(phase) }
        if Task<Never, Never>.isCancelled { throw Stop.cancelled }
        if let startedAt, configuration.now() &- startedAt >= configuration.budgetNanoseconds {
            throw Stop.deadline
        }
    }
}

enum SpellingSuggestions {
    static func eligible(_ value: String) -> Bool {
        (4...32).contains(value.utf8.count) && value.utf8.allSatisfy { (97...122).contains($0) }
    }

    /// Values are the preferred originating variant (plain = 0).
    static func candidates(variants: [String], work: LookupWork) throws -> [String: Int] {
        try work.check(.generation)
        guard let plain = variants.first, eligible(plain) else { return [:] }
        var keys: [String: Int] = [:]
        for (priority, variant) in variants.enumerated() where eligible(variant) {
            let letters = Array(variant.utf8)
            func add(_ bytes: [UInt8]) {
                let key = String(decoding: bytes, as: UTF8.self)
                guard key != variant else { return }
                keys[key] = min(keys[key] ?? priority, priority)
            }
            for i in 0...letters.count {
                try work.check(.generation)
                for letter in UInt8(97)...UInt8(122) {
                    var inserted = letters
                    inserted.insert(letter, at: i)
                    add(inserted)
                    if i < letters.count {
                        var substituted = letters
                        substituted[i] = letter
                        add(substituted)
                    }
                }
                if i < letters.count {
                    var deleted = letters
                    deleted.remove(at: i)
                    add(deleted)
                }
                if i + 1 < letters.count {
                    var swapped = letters
                    swapped.swapAt(i, i + 1)
                    add(swapped)
                }
            }
        }
        try work.check()
        return keys
    }

    struct Match {
        let suggestion: SpellingSuggestion
        let priority: Int
        let maxScore: Double?
        let relImportance: Double?
    }

    static func ranked(_ matches: [Match], work: LookupWork) throws -> [SpellingSuggestion] {
        try work.check(.ranking)
        // Throwing comparator checks the deadline throughout sorting, not just
        // at its boundaries; a large duplicate-fold set cannot bypass the budget.
        let sorted = try matches.sorted { a, b in
            try work.check()
            if a.priority != b.priority { return a.priority < b.priority }
            if a.maxScore != b.maxScore { return descending(a.maxScore, b.maxScore) }
            if a.relImportance != b.relImportance { return descending(a.relImportance, b.relImportance) }
            if a.suggestion.fold != b.suggestion.fold {
                return binaryLess(a.suggestion.fold, b.suggestion.fold)
            }
            if !a.suggestion.headword.utf8.elementsEqual(b.suggestion.headword.utf8) {
                return binaryLess(a.suggestion.headword, b.suggestion.headword)
            }
            return binaryLess(a.suggestion.lang.rawValue, b.suggestion.lang.rawValue)
        }
        var seen = Set<String>()
        var result: [SpellingSuggestion] = []
        for match in sorted {
            try work.check()
            if seen.insert(match.suggestion.fold).inserted { result.append(match.suggestion) }
            if result.count == 3 { break }
        }
        try work.check(.publication)
        return result
    }

    private static func descending(_ a: Double?, _ b: Double?) -> Bool {
        guard let a else { return false }
        guard let b else { return true }
        return a > b
    }

    private static func binaryLess(_ a: String, _ b: String) -> Bool {
        a.utf8.lexicographicallyPrecedes(b.utf8)
    }
}
