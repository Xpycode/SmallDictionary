# Trial runbook — offline synonyms and origins data

Prepared 2026-12-11 for [TASKS → Next pickup](../TASKS.md#next-pickup--offline-synonyms-and-etymology-data-trial).
Status: **completed 2026-12-11** — see [findings](synonyms-origins-findings.md). Trial only — no app or
translation-database changes. Kaikki was fetched as compressed `.jsonl.gz` (≈0.96 GB total, not 4.9 GB).

## Sources and measured download sizes (HTTP headers, 2026-12-11)

| Role | Source | File | Size | Snapshot |
|---|---|---|---|---|
| German synonyms | OpenThesaurus | `openthesaurus.de/export/OpenThesaurus-Textversion.zip` | 1.6 MB | 2026-12-10 |
| German synonyms (alt, has categories/levels) | OpenThesaurus | `openthesaurus.de/export/openthesaurus_dump.tar.bz2` (MySQL dump) | 6.4 MB | 2026-12-10 |
| English synonyms/antonyms | Open English WordNet 2024 | `en-word.net/static/english-wordnet-2024.xml.gz` | 12.9 MB | 2024 edition |
| English etymology | Kaikki (en.wiktionary), English words | `kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl` | 3.43 GB | 2026-10-30 |
| German etymology, English explanation | Kaikki (en.wiktionary), German words | `kaikki.org/dictionary/German/kaikki.org-dictionary-German.jsonl` | 1.10 GB | 2026-10-30 |
| German etymology, German explanation | Kaikki (de.wiktionary) raw | `kaikki.org/dewiktionary/raw-wiktextract-data.jsonl.gz` | 314 MB gz | 2026-12-11 |

Total ≈ 4.9 GB transferred.

## Disk constraint and workspace

This Mac's data volume is 98% full (26 GB free). Therefore:

- **Stream-filter the Kaikki files** (`curl | python3 -I filter.py`) straight into a trial SQLite;
  never store the uncompressed JSONL. Keep only `word`, `pos`, `lang_code`, `etymology_text`,
  `etymology_number`, and sense glosses needed for meaning context.
- Workspace: `04_Exports/DataTrial/` (already gitignored). Small source files (OpenThesaurus, WordNet)
  are kept there; Kaikki raw files are not.
- Trial scripts live in `scripts/trial/` (committed); they read only from the workspace.

## Named sample

Covers ambiguity, compounds, inflected forms, loanwords, uncertain origins and expected misses.

**English (20):** bank, run, light, set, spring, house, maintenance, beautiful, quickly, ran (inflected),
children (inflected), better (irregular), toothbrush (compound), firefighter (compound),
kindergarten (German loan), angst (German loan), dog (uncertain origin), OK (disputed origin),
quiz (uncertain origin), maintenancee (typo — expected miss).

**German (20):** Bank, Schloss, Kiefer, Gift, Haus, schön, schnell, ging (inflected),
Häuser (inflected), besser (irregular), Handschuh (compound), Krankenkasse (compound),
Kühlschrank (compound), Donaudampfschiff (rare compound — expected sparse), Kindergarten,
Fernweh, Zeitgeist, Maulwurf (folk etymology), Schmetterling (uncertain origin), Computer (loan).

## Questions each source must answer

1. **Coverage:** hit / miss per sample word; for inflected forms, whether the source lemmatizes or
   we must map via the existing WikDict lemma.
2. **Meaning groups:** are synonyms grouped per sense (WordNet synsets, OpenThesaurus synsets)?
   Are opposites explicit (WordNet antonym relation; OpenThesaurus has none expected)?
3. **Etymology quality:** readable `etymology_text`; multiple numbered etymologies kept separate
   (Bank, Kiefer, spring); uncertainty wording preserved; template junk or truncation noted.
4. **Explanation language:** English-edition explanations of German words vs de.wiktionary
   German-language "Herkunft" text — coverage and readability compared on the German sample.
5. **Size:** measured size of a filtered offline SQLite per source, restricted to headwords
   present in the bundled dictionary (compare: current bundle 24 MB).
6. **Licence/attribution:** exact notices per snapshot — OpenThesaurus (CC BY-SA 4.0 / LGPL),
   OEWN (CC BY 4.0), Wiktionary/Kaikki (CC BY-SA 4.0 + GFDL inheritance — verify).

## Deliverable

A findings report (sample table per source, defects, sizes, licences) plus one recommended source
per role. UI (Translations / Synonyms / Origins) is designed only after the report is accepted.

## Run order

1. OpenThesaurus + WordNet (small, minutes) → synonym findings.
2. Kaikki German words, English edition (1.1 GB stream).
3. de.wiktionary raw (314 MB gz stream).
4. Kaikki English words (3.4 GB stream) — longest; can run in background.
