# Bounded offline spelling suggestions — UF-2 proposal

Status: investigation complete; **UF-E2 behavior and UI placement approved for planning on 2026-12-11**.
User replied “continue” to the summarized design approval request. The TS plan in
`/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/IMPLEMENTATION_PLAN.md` is prepared;
TS-1–TS-3 are technically validated (89 selected tests, build, real Swift benchmark and Atlas);
TS-E1 user acceptance remains open. The proposal and measured spike evidence below are retained.
Date: 2026-12-11. No production source, schema, dictionary or lookup ranking changed by this spike.

## Recommendation

Proceed to a separately approved implementation plan for **generated one-edit candidates queried
through the existing fold index**, with the restricted eligibility and explicit activation below.
The prototype meets the provisional added-cost target on this dictionary/Mac. Reject the compared
length-filter scan: its measured p95 exceeds 50 ms. This is feasibility evidence, not a shipped
feature or a guarantee of production latency. Do not expand to edit distance two or a fuzzy system.

A material behavior tradeoff needs approval: suggestions run only after **all ordinary lookup tiers
return zero results**. A typo that happens to match a prefix or substring gets ordinary results,
without spelling suggestions. For example, `computerr` finds `Computerraum`, `Schlüssell` finds
`Schlüsselloch`, and `Schlüssle` finds `Nebelschlussleuchte`. Changing this would be a different
product decision; do not silently weaken the zero-result gate during implementation.

## Inspected contracts

- `Services/DictionaryStore.swift`: actor-owned read-only database; exact, indexed prefix range,
  then substring when exact/prefix produce fewer than ten results; both fold variants; 50-result
  cap; cancellation checks between tiers. Ordinary ranking stays untouched.
- `Services/Fold.swift`: Foundation lowercase/diacritic fold, `ß → ss`, explicit extended Latin
  mappings; optional second query variant collapsing `ae/oe/ue`. The spike compiles this exact
  source rather than approximating it in Python. Database folds are never digraph-collapsed.
- `Services/DictionaryModels.swift`: `LookupPage` currently carries ordinary results and states
  `results`, `noMatch`, `databaseUnavailable`. Suggestions must be a separate payload/state from
  translations, so activating one cannot accidentally copy it.
- Bundled `lookup` schema: `lang`, `written_rep`, `fold`, `trans_list`, `max_score`,
  `rel_importance`; existing index `idx_lookup_fold(fold, lang, max_score DESC)`.
- Store tier failures are currently logged and skipped. A future implementation must distinguish
  a healthy completed no-match from a failed/cancelled lookup before starting suggestions; do not
  treat an infrastructure error as evidence of a spelling mistake.

All service paths above are under
`/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/01_Project/SmallDictionary/`.

## Proposed behavior, bounds and ranking

1. Finish normal lookup first. Only a healthy, uncancelled, current query with zero normal results
   may request suggestions. Database failure, empty input or any exact/prefix/substring result
   suppresses them. Do not rerun ordinary lookup just to test eligibility.
2. Trim surrounding whitespace, use existing `Fold.queryVariants`, and require the plain folded
   input to be one word of **4–32 ASCII letters (`a`–`z`)**. This explicitly narrows the initial
   single-word scope to Latin input that the existing fold normalizes to those letters; German
   diacritics and `ß` work. Embedded spaces, punctuation, numbers, emoji and remaining non-Latin
   letters are ineligible. A 32-letter query is eligible; 33 is not. Apply the same length and
   alphabet gate to the optional collapsed variant; do not let an ineligible raw/plain query
   qualify by collapsing it. No language detection or keyboard-layout inference.
3. Generate deletion, insertion, substitution and **adjacent transposition** candidates for each
   eligible fold variant. Deduplicate generated strings, exclude unchanged strings, and query
   existing rows using `fold IN (…)`, with at most 400 parameters per batch. Only existing
   single-word ASCII-fold headwords qualify; their original spelling is shown. Candidate lengths
   may be 3–33 because it is the user's input that is limited to 4–32. There are at most
   `53n + 25` generated keys per variant before duplicate removal: at most 1,721 for length 32,
   or 3,442 over both variants. No database writes, startup vocabulary loading or new indexes.
4. Rank all matches deterministically: plain-variant matches before collapsed-only matches;
   then `max_score` descending, `rel_importance` descending (NULL last for both), folded headword,
   original headword, and language in binary lexical order. Edit operations are equal cost;
   no invented preference for a transposition over a substitution. Existing scores are dictionary
   metadata, not a calibrated probability that a correction is right.
5. Deduplicate by canonical **fold**, keeping the highest-ranked representative, then show at
   most three. This avoids separate `computer`/`Computer` actions for essentially the same search.
   Diacritic/case spellings sharing a fold are one choice; activation runs ordinary lookup across
   both directions and can return all those entries. Do not discard language directions from
   normal results. The prototype returns a representative language for evidence, not a proposed
   language-filtering behavior.
6. Never silently replace the input. Click or keyboard-activate a suggestion to replace the
   query with its original dictionary headword and perform a fresh normal lookup. Return on an
   explicitly selected suggestion means **Look up**, not Copy; normal translation Return-to-copy
   resumes only after accepted results arrive. Initially select no suggestion, so pressing Return
   in the original no-match search does not silently choose the top candidate.
7. On no eligible candidates, retain the current no-match message without an empty suggestion
   heading. On timeout, discard partial candidates and show ordinary no-match; log diagnostics
   without presenting an arbitrary partial ranking. Actual database failures use the error state.

## Proposed location and lifecycle

Put a compact **“Did you mean?”** group directly below the existing no-match message, replacing
no other result section. Use at most three single-line native action rows, accessible labels such
as “Look up maintenance”, and a footer describing the currently selected action. Arrows enter and
move through these rows; Return activates only a selected row. Keep typing focus in the search
field. Do not reuse the copy icon for these actions. Panel height/scroll integration and a narrow
layout need their own implementation and Atlas validation; no UI was rendered in this spike.

Keep suggestion work off the main actor on an owned read-only connection/worker. Use the existing
query generation/token contract so older normal or suggestion responses cannot overwrite newer
input. Check cancellation before candidate generation, between SQL batches and before publication;
use a SQLite progress handler or interrupt mechanism on the owned worker for an in-flight batch.
A proposed 50 ms monotonic deadline bounds added work; publish only a complete ranked set before
it. Clearing query cancels pending work immediately. Hiding can allow the current query to finish,
consistent with retained ordinary results, but no stale generation may publish. Opening another
query or activating a suggestion invalidates the previous generation. Retain accepted suggestions
only in memory with their query; restart starts empty. Cancellation/timeout and UI behavior are
**requirements for future code, not validated features of this synchronous prototype**.

## Two strategies and measured evidence

The headless spike reads the actual bundled database and compares only:

| Strategy | Access/work | Decision |
|---|---|---|
| Generated edits + indexed probes | Bounded candidate set, existing index, rank/dedup returned rows | Recommend |
| Length filter + one-edit verification | `length(fold)` filter scans the table; verify insertion/deletion/substitution/transposition in Python | Reject on measured budget |

SQLite `EXPLAIN QUERY PLAN` reports `SEARCH lookup USING INDEX idx_lookup_fold (fold=?)` for
probes and `SCAN lookup` for the length filter. No schema migration was attempted. The scan is
capped at two dictionary traversals (551,098 inspected rows); it does not create an auxiliary index.
Both strategies produced identical ranked suggestions for all 26 eligible no-match inputs.

Hardware: MacBookPro18,2, Apple M1 Max (10 cores: 8 performance + 2 efficiency), 64 GB memory.
Runtime: macOS 27.2 arm64, Python 3.15.2, SQLite 3.54.1. Dataset: 24,465,408 bytes,
275,549 rows (147,113 German + 128,436 English). SHA-256 before and after the run was identical:
`d5abee9ea5bd3379ad3ce521a2ff3c794bb12e6d2ef200f64db6cd60e8a352ab`.

| Candidate-only cost | Samples | Median | p95 | Maximum | ≤50 ms p95 |
|---|---:|---:|---:|---:|---|
| Indexed probes, connection-cold | 26 | 0.641 ms | 1.184 ms | 1.506 ms | Pass |
| Indexed probes, warm | 130 | 0.357 ms | 0.940 ms | 1.306 ms | Pass |
| Length scan, connection-cold | 26 | 97.304 ms | 144.851 ms | 184.448 ms | Fail |
| Length scan, warm | 130 | 97.189 ms | 145.292 ms | 187.685 ms | Fail |

The 40-input corpus includes controls; 26 inputs passed the ordinary no-result and eligibility
gates and were timed. Cold means a new read-only SQLite connection per query, with empty SQLite
page/statement caches. **macOS filesystem caches were uncontrolled**, so these are not disk-cold
measurements. Warm means one priming invocation followed by five repetitions per eligible query
on a reused connection. p95 uses nearest rank. Timings include generation, SQL prepare/execute,
filtering, deduplication and ranking, but exclude preceding normal lookup, folding and connection
opening. There is already an open connection in production; its existing substring scan cost is
additional to these numbers. Benchmarks used Python candidate code and a Swift production-fold
adapter; they do not prove Swift actor scheduling, UI latency, hard-deadline behavior or performance
on another machine. Re-measure the integrated Swift implementation before accepting the feature.

## Observed cases

| Input | Observed outcome |
|---|---|
| `maintenancee` (extra letter) | `maintenance` |
| `maintenace` (missing letter) | `maintenance` |
| `maintenxnce` (substitution) | `maintenance` |
| `maintenacne` (adjacent swap) | `maintenance` |
| `xaintenance` (first-letter error) | `maintenance` |
| `Schlüsel` | `Schlüssel`, `Schluse` |
| `Schlüxsel` | `Schlüssel` |
| `Straßf` | `Straße`, `Strass` |
| `uebersetzugn` / `übersetzugn` | `Übersetzung` (collapsed/plain variant respectively) |
| `boox` (ambiguous) | `book`, `Boot`, `box`, in that metadata-based order |
| `translaton` | `translation`, `translator` |
| `Strßae` / `zzzzzzzz` | No suggestion; edit bound is not broadened |
| `qzx` | No normal result, ineligible because shorter than four |
| `maintenance` / `mainten` | Ordinary exact/prefix result; suggestion work skipped |
| `über` / `ueber` / `strasse` | Ordinary exact folded result; suggestion work skipped |
| `computerr` / `Schlüssell` / `Schlüssle` | Ordinary prefix/substring matches suppress suggestions |
| `two words` / 33 repeated `a` letters | Ineligible; no suggestions |
| 32 repeated `a` letters | Eligible but no candidate found |

The runnable assertions verify all four maintenance edit operations, transposition versus a
two-swap rejection, insertion/deletion/substitution checks, strategy output equality, stable warm
outputs, at least twenty eligible timed queries, and unchanged database hash. The benchmark exits
zero. Normal-result gating uses equivalent existence queries on this healthy supported-language
data; it does not execute the app's complete actor/view-model path. Corpus breadth is a feasibility
sample, not a claim about correction quality for all dictionary words.

## Reproduction and follow-up approval

All prototype code, exact commands and outputs are retained under:
`/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/UIFollowUp/TypoSpike/`.
Read `README.md` there for the two commands; source is `spike.py` plus `main.swift`.
Evidence is `metadata.json`, `cases.json`, `timings.json`, `summary.json` and `run.log`.
The master testing guide was inspected; execution was headless, read-only on the production DB,
with outputs isolated to this export directory. No app, clipboard, defaults or live profile was used.

UF-E2 must approve eligibility (including ASCII-fold restriction), the strict zero-result gate,
metadata ranking/fold dedup, explicit activation semantics and proposed placement before a new
production task is planned. That task must add meaningful stale/cancellation/error/boundary tests,
measure integrated cold/warm candidate costs against the same corpus and DB identity, and validate
keyboard/focus/accessibility and panel geometry in Atlas. No new approval is needed to consider
this investigation complete; approval gates the feature, not the UF-2 report.
