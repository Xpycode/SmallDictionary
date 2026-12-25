# Grammar feasibility · December 25, 2026

**D-source passes separately for POS and German articles.** Both fields can be built from the same raw source. No candidate has been built or accepted. The fixed sample deliberately includes ambiguous spellings. Its coverage cannot predict dictionary-wide coverage.

## Observations

Ten requested keys (eight German and two English) yielded 23 raw records and 83 senses. Five keys have a supported POS and five omit it. Two German keys have an article and six omit it. Both English keys are outside article scope. A blank field below means unknown or inapplicable.

| Language and spelling | Records | Senses | POS | Article | Evidence |
|---|---:|---:|---|---|---|
| de übersetzen | 2 | 6 | verb | | Both entries agree |
| de Übersetzen | 2 | 5 | noun | | Both entries also contain form-of senses |
| de Haus | 2 | 4 | | | Neuter common noun and proper name |
| de Band | 4 | 12 | | | Common nouns with three genders plus a proper name |
| de Bank | 2 | 6 | noun | die | Both noun entries agree on feminine despite different plurals |
| en bank | 7 | 42 | | | Four noun records and three verb records |
| de Eltern | 1 | 1 | noun | | Plural-only |
| de zzAuditUnknown | 0 | 0 | | | Synthetic absence control |
| en beautiful | 2 | 6 | | | Adjective and noun |
| de Fernweh | 1 | 1 | noun | das | Neuter with explicit nominative singular |

The single disposable in-memory SQLite prototype used 8,192 bytes including schema and primary key. The POS values themselves took 20 UTF-8 bytes and the articles took six. Page allocation dominates at this scale. See the separate storage projections below.

## Source and reuse

Both fields come from the [pinned raw extract](../../scripts/wordinfo/sources.json) of English Wiktionary, dump October 1, 2026, extracted October 30 by Kaikki.org using Wiktextract (Tatu Ylonen). The offline audit verifies the compressed SHA-256 before opening the gzip stream.

```
5ff2c072f8099f2d2ce484bd6957bf179f046d2ad37bc36555edf8bb84cb5291
```

For both POS and article data, follow the [existing credits](../../01_Project/SmallDictionary/Resources/WordInfoCredits.txt) and manifest. Credit English Wiktionary contributors, Kaikki.org and Wiktextract, retain the dump date, extraction date, source URL and original page titles for author histories. Describe the new filtering, normalization, POS selection and gender-to-article mapping. Release adapted data under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The existing origin notice alone misses those changes. Prepare matching notices with the isolated candidate.

## Conflict rules

Group all records by language and exact NFC spelling, including records with no origin or form link. Ignore redirects. A missing record, empty sense inventory, incomplete scan or truncated sample leaves both fields unknown. The filtered origins cache loses whole records and omits gender. Never use it to establish agreement.

- **POS** requires one supported record-level `pos` across all entries for the key. The probe recognizes `noun`, `verb`, `adj` and `adv`. Other or mixed values suppress the label.
- **Articles** require German common nouns throughout, a matching explicit nominative singular form in every record, and one consistent gender in every sense. Map masculine to der, feminine to die and neuter to das. Omit the article for missing or mixed gender, plural evidence in a sense, or form-of senses. These omissions can preserve a valid POS. Any explicit gender on a matching nominative singular form must also agree. Contradictory singular and plural tags suppress the article. A separate plural form in a declension table is normal. No spelling, translation, folded-key or lemma fallback.

## Size and candidate limits

The [earlier measurements](../trials/wordinfo-wave2.md) give 275,549 exact keys, including 147,113 German. As a planning estimate, two nullable text columns on existing entry rows cost roughly one serial-type byte each per row plus the value bytes. At full coverage on that historical key count, POS adds up to about 1,377,745 bytes (four-byte codes plus one header byte). Articles add about 716,888 bytes (three bytes per German key plus one header byte on every row). These estimates cover the fields alone.

The v1 importer skips keys lacking both lists and origins. Historically 122,793 keys lacked both. Adding all of them at an illustrative 20 bytes per key in the table and another 20 in its unique index would cost 4,911,720 additional bytes before page fill, credits and original titles. That assumption is sensitive to key length and coverage. No gzip estimate from a tiny sample is reliable.

The earlier database left 8,532,096 indexed and 3,216,845 gzip bytes of headroom. **D-candidate stays open** until a full isolated rebuild against the amended dictionary passes coverage and metadata checks within 50,000,000 indexed and 20,000,000 gzip bytes. Keep development resources unchanged.

## Reproduction

Run from `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary` with local inputs. Both checks are headless. Only synthetic tests write temporary fixtures. The scan reads through EOF and refuses to report partial results past the record cap.

```sh
python3 -B -m unittest -v scripts.tests.test_wordinfo_grammar
python3 -B -m scripts.wordinfo.audit_grammar --limit 50
```

The six focused tests and audit exited 0. Logs with timestamps, PIDs and code digests are in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishAudit` as `focused-forms.log` and `sample-forms.log`. The latter repeats the sample after tightening contradictory form checks.
