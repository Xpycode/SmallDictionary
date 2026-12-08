import Foundation

// MARK: - Fold
//
// The runtime twin of the SQL fold in scripts/build-dictionary.sql. The `fold`
// column of the `lookup` table is the search key: every query the user types is
// folded the same way before it is compared against it. The two MUST stay
// byte-identical — FoldTests asserts the equivalence against every fixture row,
// and any drift silently turns exact matches into misses.

/// Fold utilities shared by `DictionaryStore`, the tests and (later) the view model.
enum Fold {

    // MARK: - Canonical fold (identical to the SQL fold)

    /// Folds a headword or query the way `scripts/build-dictionary.sql` folds
    /// `written_rep` into the `fold` column:
    ///
    /// 1. Unicode-aware lowercase (`Ä → ä`, `ẞ → ß`).
    /// 2. Diacritics stripped to the BASE letter (`ä → a`, `č → c`, `ệ → e`) —
    ///    deliberately NOT German transliteration (`ä` stays `a`, never `ae`;
    ///    `uber` must find `über`).
    /// 3. `ß → ss` (the only expansion to a digraph, e.g. `Straße → strasse`).
    /// 4. Characters Foundation's diacritic folding leaves untouched because they
    ///    have no combining-mark decomposition — mapped explicitly, mirroring the
    ///    SQL replace chain: `æ → ae`, `œ → oe`, `đ/ð → d`, `ı → i`, `ł → l`,
    ///    `ø → o`, `ſ → s`.
    /// 5. Invisible characters that occur in the WikDict data, exactly as in the
    ///    SQL fold: soft hyphen (U+00AD), BOM (U+FEFF) and LRM (U+200E) removed;
    ///    no-break space (U+00A0) → space.
    ///
    /// - Note: The folding locale is pinned (not `nil`) so the result never
    ///   depends on the host system locale.
    static func fold(_ text: String) -> String {
        let stripped = text
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: foldLocale)

        var out = ""
        out.reserveCapacity(stripped.count)
        for scalar in stripped.unicodeScalars {
            switch scalar.value {
            // ß is folded after the diacritic pass; the replacements below only
            // consume non-ASCII scalars, so the produced "ss" can never re-map.
            case 0x00DF: out += "ss"                   // ß
            case 0x00E6: out += "ae"                   // æ
            case 0x0153: out += "oe"                   // œ
            case 0x0111, 0x00F0: out += "d"            // đ ð
            case 0x0131: out += "i"                    // ı (dotless i)
            case 0x0142: out += "l"                    // ł
            case 0x00F8: out += "o"                    // ø
            case 0x017F: out += "s"                    // ſ (long s)
            case 0x00AD, 0xFEFF, 0x200E: break         // soft hyphen, BOM, LRM
            case 0x00A0: out += " "                    // no-break space
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// Pinned locale for diacritic folding. Root-style folding never
    /// transliterates (`ü → u`, not German `ü → ue`).
    private static let foldLocale = Locale(identifier: "en_US_POSIX")

    // MARK: - Query-side digraph collapse (user input ONLY — never DB rows)

    /// Collapses the transliteration digraphs `ae → a`, `oe → o`, `ue → u`.
    ///
    /// This is a SECOND pass applied to the folded *query* only. Users who
    /// cannot type `ü` on their keyboard often write `ue` (`ueber` for
    /// `über`); the DB fold can't contain that mapping (folding `ü → ue` in
    /// the DB would break `uber → über`), so the query side compensates.
    static func collapseTransliterationDigraphs(_ foldedQuery: String) -> String {
        foldedQuery
            .replacingOccurrences(of: "ae", with: "a")
            .replacingOccurrences(of: "oe", with: "o")
            .replacingOccurrences(of: "ue", with: "u")
    }

    /// The folded variants a query is looked up against, in priority order:
    /// the plain fold first, then — only when the collapse actually changes
    /// it — the digraph-collapsed variant.
    ///
    /// EDGE CASE (why this returns a list instead of one string): the collapse
    /// can mangle words that legitimately contain those digraphs — `queue`
    /// collapses to `quu`, `Bauernhaus` to `Baurnhaus`. Running the tiers
    /// against BOTH variants (plain first, collapsed merged in afterwards,
    /// deduplicated) keeps both behaviours intact: `queue` still exact-matches
    /// the fold `queue`, while `ueber` finds `über` through the collapsed
    /// variant. `DictionaryStore.lookup` performs that union.
    ///
    /// Returns an empty array for queries that fold to nothing (empty or
    /// whitespace-only input); callers must not run prefix/substring tiers
    /// with an empty key.
    static func queryVariants(for query: String) -> [String] {
        let plain = fold(query)
        if plain.isEmpty { return [] }

        var variants = [plain]
        let collapsed = collapseTransliterationDigraphs(plain)
        if !collapsed.isEmpty && collapsed != plain {
            variants.append(collapsed)
        }
        return variants
    }
}
