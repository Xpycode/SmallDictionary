import Foundation

enum MatchRanges {
    /// A range in the displayed spelling, suitable for NSAttributedString.
    static func utf16Range(in headword: String, query: String) -> NSRange? {
        let variants = Fold.queryVariants(for: query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !variants.isEmpty else { return nil }
        let folded = Fold.fold(headword)
        guard let match = bestMatch(in: folded as NSString, variants: variants) else { return nil }

        // Only accept boundaries between complete source characters. Removed
        // characters inside a span stay inside it, but never extend its edges.
        var rebuilt = ""
        var offset = 0
        var start: String.Index?
        var end: String.Index?
        for index in headword.indices {
            let piece = Fold.fold(String(headword[index]))
            guard !piece.isEmpty else { continue }
            if offset == match.location { start = index }
            rebuilt += piece
            offset += piece.utf16.count
            if offset == NSMaxRange(match) { end = headword.index(after: index) }
        }

        // Context-sensitive case conversion can differ when done one
        // character at a time. In that case the offsets aren't reliable.
        guard let start, let end, rebuilt.utf8.elementsEqual(folded.utf8) else { return nil }
        return NSRange(start..<end, in: headword)
    }

    private static func bestMatch(in word: NSString, variants: [String]) -> NSRange? {
        // DictionaryStore tries both variants in each tier, plain first.
        for variant in variants where word.isEqual(to: variant) {
            return NSRange(location: 0, length: word.length)
        }
        for variant in variants {
            let prefix = word.range(of: variant, options: [.literal, .anchored])
            if prefix.location != NSNotFound { return prefix }
        }
        for variant in variants {
            let first = word.range(of: variant, options: .literal)
            guard first.location != NSNotFound else { continue }
            let last = word.range(of: variant, options: [.literal, .backwards])
            return first == last ? first : nil
        }
        return nil
    }
}
