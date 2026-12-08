import XCTest
import SQLite3
@testable import SmallDictionaryTestSupport

/// FoldTests — proves the Swift runtime fold is byte-identical to the SQL fold
/// in scripts/build-dictionary.sql, row by row against the committed fixture
/// (fixture.sqlite3 ships in the test bundle), plus the explicit edge cases
/// from the plan and the query-side digraph-collapse behaviour.
final class FoldTests: XCTestCase {

    // MARK: - SQL-fold equivalence (fixture-wide)

    /// THE core invariant: for every row of the fixture,
    /// `Fold.fold(written_rep)` equals the `fold` column computed by SQL.
    /// Any drift here means the app's query folding no longer matches the
    /// database's search keys.
    func testSwiftFoldMatchesSQLFoldForEveryFixtureRow() throws {
        let rows = try fixtureRows()
        XCTAssertGreaterThanOrEqual(rows.count, 46, "Fixture must carry its full 46 rows.")

        for row in rows {
            XCTAssertEqual(
                Fold.fold(row.writtenRep),
                row.fold,
                "Fold.fold(\(row.writtenRep.debugDescription)) diverged from the SQL fold column."
            )
        }
    }

    // MARK: - Explicit fold cases (plan)

    func testExplicitFoldCases() {
        XCTAssertEqual(Fold.fold("Straße"), "strasse")
        XCTAssertEqual(Fold.fold("STRASSE"), "strasse")
        XCTAssertEqual(Fold.fold("STRAẞE"), "strasse")   // capital sharp s → ß → ss
        XCTAssertEqual(Fold.fold("Häuser"), "hauser")      // ä → a, never ae
        XCTAssertEqual(Fold.fold("über"), "uber")
        XCTAssertEqual(Fold.fold("ÜBER"), "uber")
        XCTAssertEqual(Fold.fold("nach Hause"), "nach hause")
        XCTAssertEqual(Fold.fold("übermütig"), "ubermutig")
    }

    // MARK: - Explicit replacements the diacritic fold cannot derive

    /// These characters have no combining-mark decomposition, so Foundation's
    /// diacritic folding leaves them alone; the fold maps them explicitly,
    /// mirroring the SQL replace chain (needed for full-DB parity, exercised
    /// here because the fixture does not contain them).
    func testNonDecomposableReplacements() {
        XCTAssertEqual(Fold.fold("Ærø"), "aero")       // Æ → ae, ø → o
        XCTAssertEqual(Fold.fold("Œuvre"), "oeuvre")  // Œ → oe
        XCTAssertEqual(Fold.fold("Łódź"), "lodz")     // Ł → l
        XCTAssertEqual(Fold.fold("Istanbul"), "istanbul")  // dotless ı → i
        XCTAssertEqual(Fold.fold("Đờ"), "do")        // Đ → d
        XCTAssertEqual(Fold.fold("ſtraſe"), "strase")  // long s → s (no ß involved)
    }

    /// Invisible characters are cleaned exactly like the SQL fold:
    /// soft hyphen / BOM / LRM removed, no-break space → space.
    func testInvisibleCharacterCleanup() {
        XCTAssertEqual(Fold.fold("Zu\u{00AD}hause"), "zuhause")
        XCTAssertEqual(Fold.fold("nach\u{00A0}Hause"), "nach hause")
        XCTAssertEqual(Fold.fold("\u{FEFF}haus\u{200E}"), "haus")
    }

    // MARK: - Query-side digraph collapse

    func testCollapseAddsVariantOnlyWhenItChangesSomething() {
        XCTAssertEqual(Fold.queryVariants(for: "uber"), ["uber"])
        XCTAssertEqual(Fold.queryVariants(for: "über"), ["uber"])
        // ue → u lets keyboard-less users find über:
        XCTAssertEqual(Fold.collapseTransliterationDigraphs("ueber"), "uber")
        XCTAssertEqual(Fold.queryVariants(for: "ueber"), ["ueber", "uber"])
        XCTAssertEqual(Fold.queryVariants(for: "Ueber"), ["ueber", "uber"])
    }

    /// THE edge case: words that legitimately contain the digraphs must keep
    /// their plain fold as the FIRST variant, so exact matching still works —
    /// `DictionaryStore.lookup` runs its tiers against both variants.
    func testDigraphWordsKeepPlainFoldVariant() {
        // "queue" collapses to "quu" — the plain variant must survive.
        XCTAssertEqual(Fold.queryVariants(for: "queue"), ["queue", "quu"])
        // Bauernhaus contains a real "ue" (fold "bauernhaus"); collapsing alone
        // would produce "baurnhaus" and miss the row entirely.
        XCTAssertEqual(Fold.queryVariants(for: "Bauernhaus"), ["bauernhaus", "baurnhaus"])
    }

    func testCollapseIsQuerySideOnly() {
        // The DB fold must never gain the digraph mapping: folding ü → ue in
        // the DB would break "uber" → über.
        XCTAssertEqual(Fold.fold("über"), "uber")
        XCTAssertEqual(Fold.fold("Bauernhaus"), "bauernhaus")
    }

    func testQueryVariantsEmptyInputYieldsNoVariants() {
        XCTAssertEqual(Fold.queryVariants(for: ""), [])
        // Input consisting purely of removable characters folds to nothing.
        XCTAssertEqual(Fold.queryVariants(for: "\u{00AD}\u{FEFF}\u{200E}"), [])
        // Raw whitespace survives the fold (trimming is the store's input
        // hygiene — see DictionaryStoreTests); only truly empty folds stop here.
        XCTAssertEqual(Fold.queryVariants(for: "  \t "), ["  \t "])
    }

    // MARK: - Fixture access

    /// Reads `(written_rep, fold)` from the committed fixture with the same
    /// read-only SQLite API the production store uses.
    private func fixtureRows() throws -> [(writtenRep: String, fold: String)] {
        let url = try XCTUnwrap(
            Bundle(for: FoldTests.self).url(forResource: "fixture", withExtension: "sqlite3"),
            "fixture.sqlite3 is missing from the test bundle resources."
        )

        var handle: OpaquePointer?
        XCTAssertEqual(
            sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil),
            SQLITE_OK,
            "Fixture must open read-only."
        )
        let db = try XCTUnwrap(handle, "sqlite3_open_v2 returned no handle.")
        defer { sqlite3_close_v2(db) }

        var statement: OpaquePointer?
        XCTAssertEqual(
            sqlite3_prepare_v2(db, "SELECT written_rep, fold FROM lookup", -1, &statement, nil),
            SQLITE_OK,
            "Fixture SELECT must prepare."
        )
        let query = try XCTUnwrap(statement, "sqlite3_prepare_v2 returned no statement.")
        defer { sqlite3_finalize(query) }

        var rows: [(writtenRep: String, fold: String)] = []
        while sqlite3_step(query) == SQLITE_ROW {
            let writtenRep = String(cString: sqlite3_column_text(query, 0))
            let fold = String(cString: sqlite3_column_text(query, 1))
            rows.append((writtenRep, fold))
        }
        return rows
    }
}
