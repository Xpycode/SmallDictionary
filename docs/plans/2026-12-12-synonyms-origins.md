# Implementation Plan — Synonyms and origins

Selected 2026-12-12. Waves 1–4 complete. G1, G2 and G3 passed. **7/7 technical tasks complete**, WI-E1 accepted on 2026-12-12.
Unchecked means pending unless marked blocked or implemented-unverified. Record evidence here.
[Decision D-0010](../decisions.md) · [Approved interaction](../specs/synonyms-origins-ui-proposal.md) ·
[Trial](../trials/synonyms-origins-findings.md) · [Sample and constraints](../trials/synonyms-origins-trial.md).

## Word info acceptance

These checks describe the original mapping. The accepted revision makes Return look up
the selected term and Command-Return copy it and close. Settings can restore the original
mapping. Suggestions and Origins keep their existing Return actions.

- [x] Look up Bank offline. Translations appear immediately. Switch to Synonyms, distinguish
  German meaning groups, then copy one term with Return or start a fresh lookup with Command-Return.
  Operate on the exact source word. Never derive synonyms from the selected translation.
- [x] Switch to Origins, read separate numbered histories in English for either language, scroll
  long prose and close with Return without changing the clipboard. Preserve uncertainty.
- [x] Every new query starts in Translations. Keep search focus, arrow selection, Escape clear/close,
  typo suggestions and ordinary ranking. Hide the bar without exact supplemental data, including
  idle, related-only, error and suggestion pages. Dim and skip unavailable modes.
- [x] Ship credited local data with no runtime downloads. Keep Dictionary.sqlite3 unchanged.
  Respect the approved +50 MB indexed and +20 MB gzip ceilings (D-0012).

Accepted handling of ambiguity in WI-E1: show separate language/headword sections
in accepted exact-entry order, deduplicating identical keys. Bank and bank can coexist on one page.
Keep German groups unlabeled even where the mockup illustrates headings. Keep adjective similarities
distinct from strict synonyms. Defer German-language prose, ancestry trees and translation-side lookup.

## Source checks — 2026-12-12

- [OpenThesaurus text export](https://www.openthesaurus.de/about/download) offers a CC BY-SA 4.0
  option. Preserve the source link and check notices inside the changing archive.
- Pin [Open English WordNet 2024](https://github.com/globalwordnet/english-wordnet/releases/tag/2024-edition).
  The [project](https://en-word.net/) identifies CC BY 4.0 and Princeton ancestry.
- Kaikki marks the [English](https://kaikki.org/dictionary/English/index.html) and
  [German](https://kaikki.org/dictionary/German/index.html) postprocessed exports deprecated.
  Prefer one [raw English-edition stream](https://kaikki.org/dictionary/rawdata.html) filtered to en/de.
  Currently ~2.9 GB compressed, 24.8 GB expanded across languages. This changes development transfer
  and possibly extraction results. Verify parity before relying on it. Never save expanded JSONL.
- Check [Wikimedia reuse terms §7](https://foundation.wikimedia.org/wiki/Policy:Terms_of_Use/en)
  for attribution, change disclosure and share-alike. Retain source page references through cleanup.

## Word info tasks

Run only when requested under `/Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS/commands/execute.md`.
Source paths below start in `01_Project/SmallDictionary/`, Swift tests in `01_Project/SmallDictionaryTests/`.
Each task exclusively owns its listed files during its wave. Coordinator owns tracking, Git,
`01_Project/project.yml`, XcodeGen, shared builds, integration and Atlas. No release, push or merge.
Validate dependencies before dispatch. Gate names below limit only the indicated claims.

### Wave 1 — freeze the shared contract

- [x] **WI-1 — Prove one bilingual fixture round trip.** Depends on none. External gates none.
  Own `scripts/wordinfo/schema.sql`, `scripts/tests/test_wordinfo_schema.py`, `Services/WordInfo.swift`
  and `WordInfoContractTests.swift`. Freeze schema version, indexed (language, original headword)
  keys, ordered groups, terms with tags and relation kind, optional gloss, ordered origins with
  source title, dataset metadata and async Sendable lookup interface. Use synthetic Bank/bank,
  a one-mode key and a miss. Check SQL results against Swift expectations, stable IDs and empty
  availability with P and S. Serial because both importer and clients need this contract.

### Wave 2 — independent producers and presentation

- [x] **WI-2 — Generate the actual database.** Installed after size approval. [Size decision and evidence](../trials/wordinfo-wave2.md). Depends on WI-1. External gate G1 for full data only.
  Own `scripts/build-wordinfo.py`, `scripts/wordinfo/` importers and manifest, `scripts/tests/test_wordinfo_import.py`,
  `scripts/README.md` and ignored `Resources/WordInfo.sqlite3`. Read trial scripts as evidence.
  Record dated inputs, URLs, hashes, notices and dictionary fingerprint. Separate explicit refresh
  from repeatable offline conversion. Stream, verify all stages and atomically replace only after
  integrity, version and coverage checks. Test truncation and checksum failure preserve the old file.
  - Normalize German groups once, retain regional/register tags, exclude self and duplicates,
    deterministically cap at six useful groups per key. Preserve English sense order up to six,
    short definitions, adjective similar links and explicit sense-specific opposites only.
  - Clean ancestor trees without dropping prose, placeholders and doubled Cognates headings.
    Preserve distinct numbered origins. Prefer direct data per mode, then same-language bundled
    lemmas ranked by existing importance. Suppress ambiguous unrelated fallbacks. Test ran/run
    versus rin, ging and Häuser with fixtures. Never create an exact translation result.
  - Run P and D. Compare two builds for stable ordered content, report language counts, misses,
    40-word differences, beautiful, light, Bank, Fernweh and dog. Measure indexed and compressed
    sizes including glosses, aliases and adjective links omitted from the trial estimate.
- [x] **WI-3 — Read data offline.** Depends on WI-1. External gates none. Own
  `Services/WordInfoStore.swift` and `WordInfoStoreTests.swift`. Implement injected actor using
  private read-only SQLite access off the main actor. Batch only accepted exact keys, preserve
  order, cancel obsolete requests and log failures without query contents. S must prove indexed
  plans, language isolation, one-mode records, misses, cancellation, corrupt/missing/wrong-version
  databases and recovery without disrupting translations. Use fixture URLs, no production resource.
- [x] **WI-4 — Drive navigation from accepted pages.** Depends on WI-1. External gates none.
  Own `Views/LookupPresentation.swift`, `ViewModels/LookupViewModel.swift` and their matching tests.
  Inject the interface with an empty default. Publish translations first. Invalidate delayed reads
  and stale actions on edits/reset, including A → B → A and retained debounce rows. Preserve
  selection on late arrival. Expose modes, enabled states, grouped rows, active targets and footer
  actions. Scope IDs by key, mode, group and occurrence. S with delayed fakes and private pasteboard
  must prove cycling, direct jumps, disabled no-op, synonym and opposite actions, targetless Origins,
  reset, hide/show, Escape and unchanged translation/suggestion behavior.

### Wave 3 — connect the panel and package data

- [x] **WI-5 — Deliver the interactive panel.** Depends on WI-3 and WI-4. External gates none
  for fixture integration. Own `App/AppDelegate.swift`, `Views/{PanelRootView,SearchField,ResultsList,PanelPresentation,ModeBar}.swift`,
  `Panel/LookupPanelController.swift`, `PanelPresentationTests.swift`, `PanelControllerTests.swift`
  and `ModeBarTests.swift`. Inject store, render native AppKit mode controls with accessible
  selected/disabled states below the divider. Capture Tab/Shift-Tab via field editor commands and
  Command-1/2/3 via key equivalents only when applicable. Preserve editing and focus on clicks.
  Use measured frames for wrapped groups, tags, headings, numbered prose, Wiktionary credit and
  mode-specific footer. Count the bar once. Reset scrolling on mode/page changes even without targets.
  S and B must cover narrow/long layouts, scrolling, hit targets, first responder and both key paths.
  Fixture results cannot establish real bundle behavior.
- [x] **WI-6 — Package and credit the verified sources.** Depends on WI-2. External gate G2
  for attribution sign-off. Own `Views/AboutView.swift`, `Resources/WordInfoCredits.txt`,
  `scripts/release.sh` and `scripts/tests/test_wordinfo_package.py`. Preserve WikDict. Include
  Daniel Naber/OpenThesaurus, OEWN community and required upstream notices, Wiktionary contributors,
  Kaikki/Tatu Ylonen/Wiktextract, versions, source and license links, page attribution and edits.
  Verify readable offline notices and applicable licenses for derived data. Require both databases
  and credits before packaging and in exported app. Run P, B and `bash -n scripts/release.sh`.
  Exercise resource checks on complete and incomplete mock bundles without executing a release.

### Wave 4 — serial verification of the combined app

- [x] **WI-7 — Verify the actual offline journey.** Depends on WI-5 and WI-6. External gate G3
  for screen evidence. Coordinator owns `docs/trials/wordinfo-validation.md` and validation outputs.
  Run P, S, B and V. Compare packaged hashes to inputs and verify original dictionary unchanged.
  Record cold/warm timing and rapid typing against translation-only baseline. Investigate stalls,
  stale text, clipping or lost focus before acceptance. Check real Bank/bank, light, a long origin,
  a verified one-mode word, no-data and typo pages, key/click parity, scroll, footer and credits
  in fresh SmallDictionary under Atlas. Retain screenshots and clean up. One integrated artifact
  is required. Route defects to owners and repeat affected checks.

WI-2/3/4 share only the frozen contract. WI-5 and WI-6 can proceed independently as their inputs
validate. Serialize Xcode generation and validation on integrated snapshots. No cyclic dependencies.

## Checks and external acceptance

Before builds/tests read `/Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS/34_testing.md`
and inspect startup. From the repository root, use the following planned commands. P discovers
available Python tests. D is the proposed builder CLI. Regenerate after source/resource changes.
Use the hostless checks scheme and isolated fixtures. No app-hosted tests or desktop interaction.

```bash
# P
python3 -m unittest discover -s scripts/tests -p 'test_wordinfo*.py'
# D
python3 scripts/build-wordinfo.py --manifest scripts/wordinfo/sources.json --verify-sample
# Regenerate
xcodegen generate --spec 01_Project/project.yml
# S
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -configuration Debug -derivedDataPath 04_Exports/WordInfo/DerivedData
# B
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug -derivedDataPath 04_Exports/WordInfo/DerivedData build
# V
R=04_Exports/WordInfo/DerivedData/Build/Products/Debug/SmallDictionary.app/Contents/Resources
for f in Dictionary.sqlite3 WordInfo.sqlite3 WordInfoCredits.txt; do cmp "01_Project/SmallDictionary/Resources/$f" "$R/$f" || exit 1; done
sqlite3 -readonly "$R/WordInfo.sqlite3" 'PRAGMA integrity_check;'
```

- **G1** requires verified snapshots and sufficient disk. Bound initial comparison to one English
  edition stream, two languages and the existing 40 words. Stop full promotion on unavailable
  inputs, unexplained coverage loss or material size increase. Report measured options before
  changing sources, dropping approved features or expanding scope. Continue fixture work.
- **G2** requires exact snapshot notices and attribution review. Resolve discrepancies before
  accepting packaging. Independent panel work can continue.
- **G3** requires ready Atlas helper and screenshot evidence. If unavailable, retain technical
  results and leave visual verification open.
- [x] **WI-E1 — User acceptance.** Depends on WI-7. User tries both languages and confirms
  group clarity, useful English headings, readable histories, mixed-language handling and keyboard
  flow. Record feedback here. Gates product acceptance only. TS-E1, Settings Spaces and historical
  E3 remain separate.

  2026-12-12 trial feedback on loop in all three modes. Positive overall, with a request for
  more visible buttons in dark mode. For selected words, make Return look up and
  Command-Return copy and close by default. Allow restoring the old mapping in Settings.
  [Revised shortcuts and dark footer](../sessions/2026-12-12.md#resume-return-key) verified in Atlas. User passed WI-E1 on 2026-12-12 after reviewing the revised build.

## Word info execution log

| Wave / IDs | Assignment or serial reason | Evidence | Commit or exception | Next action or stop |
|---|---|---|---|---|
| 1 / WI-1 | Coordinator serial, shared schema and Swift contract. Fresh independent reviewer checked integrity. | [Shared fixture and results](../sessions/2026-12-12.md#progress), P 3 passed, S 152 passed excluding interactive PanelControllerTests. Fractional IDs rejected. | ff776a6 | Wave 1 limit. WI-2/3/4 ready when requested, G1 for full data. |
| 2 / WI-3, WI-4 | Fresh store and state agents in parallel, coordinator integration, independent review | 164 hostless Swift tests passed excluding interactive PanelControllerTests. Live cursor cancellation and stale copy paths covered. | b61f4aa | WI-5 ready on request. |
| 2 / WI-2 | Fresh import agent, coordinator source acquisition and integration, independent review | 12 Python tests passed. Two identical builds stopped at size guard. [Comparison](../trials/wordinfo-wave2.md). | d5e028a | G1 awaits size decision, blocks installation and WI-6. No Wave 3 requested at that point. |
| 2 / WI-2 follow-up | Coordinator applied explicit size approval | P 12 passed. D exited 0. Installed SHA-256 matches both candidates. Dictionary unchanged. | 71e5ce6 | G1 passed. WI-6 ready. |
| 3 / WI-5 | Fresh panel and layout agents in parallel with credits, independent UI review, coordinator validation | 172 hostless tests passed, visible PanelControllerTests excluded. Debug build and [Atlas checks](../sessions/2026-12-12.md#wave-3-validation) passed. | 185c311 | WI-7 remains separate. |
| 3 / WI-6 | Fresh credits agent and coordinator notice review | G2 passed against pinned notices. 14 Python tests, shell syntax, mock resource checks, app resource comparisons and Atlas credits scroll passed. | 9ab1f1b | WI-7 ready. Stopped at Wave 3 limit. WI-E1 open. |
| 4 / WI-7 | Serial coordinator verification of one build, fresh independent timing review | [Validation](../trials/wordinfo-validation.md). P 14, S 172 excluding interactive PanelControllerTests, B and V passed. G3 passed in Atlas. | b0b2a39 | Selected scope complete. WI-E1 awaits user trial. |
| WI-E1 | User trial and follow-up | User passed the revised default, Settings option and dark footer. 174 hostless tests, Debug build and Atlas passed. | 50f4c2f | Accepted 2026-12-12. Separate TS-E1 remains open. |
