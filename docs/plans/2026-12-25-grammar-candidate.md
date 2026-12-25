# WordInfo v2 candidate · December 25, 2026

Both fields passed U7. Keep this database and its credits together in isolation until U11. Development retains v1.

| Language | Exact keys | Part of speech | Article | Synonyms | Origins |
|---|---:|---:|---:|---:|---:|
| German | 147,113 | 58,148 | 34,108 | 55,745 | 52,886 |
| English | 128,436 | 66,734 | 0 | 43,369 | 68,197 |

The [audit rules](2026-12-25-grammar-audit.md) apply across all matching records. The filtered cache still supplies origins. The reader uses the unique language and exact NFC headword index. All 761,171 ordered term rows and all 130,798 ordered origin rows matched v1. The 40-word comparison, direct coverage floors, database integrity, foreign keys, title mapping and [manifest](../../scripts/wordinfo/sources.json) checks passed.

The Swift reader returned verb for übersetzen, noun for Übersetzen and Eltern, die for Bank and das for Fernweh. It omitted both fields for Haus, Band and English bank. These eight keys retained their synonyms and origins on both schema versions. Version 1 returned no grammar.

## Artifact and verification

The [U7 command](2026-12-25-lookup-polish.md#wave-2--independent-features-after-their-own-prerequisites) ran from 14:41:45 to 14:45:16 CET, exit 0. Use a fresh candidate-only path on rebuild. The default CLI promotes its output. The converter, schema and manifest remained unchanged through validation. A subsequent guard also rejects new filenames anywhere inside bundled resources. Alias and collision tests passed.

- Artifacts and conversion logs in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishData`
- WordInfo.sqlite3 SHA-256 `bf311af69ed45b21c13e3d58fde07cddda8dc3d803142b21c32d67cbf41dd549`
- WordInfoCredits.txt SHA-256 `cd24e757880dd182af978e31e127ae25aff0887c7cfa06ac64c5d0d97f1e0af5`
- 43,745,280 indexed bytes and 17,490,890 gzip bytes, within [D-0012](../decisions.md#d-0012--retain-complete-indexed-word-data-2026-12-12).
- The isolated project at `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishWave2/isolated` passed 33 Python tests including metadata and attribution, plus the resource check. The development run passed 32 with the v2 package check skipped. The parent folder contains test logs, original input hashes and a read-only Swift comparison. Four source snapshots, both development databases and original credits retained their hashes.

## Reconstructing the isolated credits

Start with the unmodified v1 credits (SHA-256 `9f6783cc39d984cf96037e4f919421e496f3d684b7614cf2e2bba5c403308fac`). In the isolated copy change “Word origins” to “Word origins and grammar”. Insert these two paragraphs immediately before “For the authors of each passage”, preserving blank lines.

For grammar, we matched exact headwords after Unicode NFC normalization. We kept parts of speech only where all entries agreed. For German common nouns, we mapped masculine, feminine and neuter to the articles der, die and das when the senses agreed on gender and each entry listed the nominative singular.

For the authors of a grammar label, see the English Wiktionary page history for the headword. The database preserves the original page title in entry.grammar_title when normalization changed it.
