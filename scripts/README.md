# scripts/

Data pipeline for SmallDictionary's bundled offline German<->English dictionary,
plus the release pipeline for the notarized DMG.

## What's here

| File | What it does |
|---|---|
| `fetch-dictionary.sh` | Downloads the two WikDict SQLite databases (de-en, en-de) into a temp dir, then builds the merged app database at `01_Project/SmallDictionary/Resources/Dictionary.sqlite3` (gitignored; rebuilt, never committed). Prints a summary of sizes and row counts. |
| `build-dictionary.sql` | The import SQL (a template): ATTACHes both source DBs (paths substituted by `fetch-dictionary.sh`), creates the `lookup` table + `idx_lookup_fold` index, imports 275,549 rows, `VACUUM`s and runs `integrity_check`. Also the single source of truth for the `fold` expression. |
| `make-fixture.sh` | Builds the tiny **committed** test fixture at `01_Project/SmallDictionaryTests/Fixtures/fixture.sqlite3` (~46 rows, ~12 KB). Reuses the core block of `build-dictionary.sql` verbatim, so the fixture always has the identical schema and fold expression. Fails if any verification query fails. |
| `release.sh` | Full release chain: xcodegen → archive (Developer ID, Hardened Runtime) → export → re-sign → DMG → sign DMG → notarytool submit → stapler → spctl verify. Ported from LaunchAway (no Sparkle). Usage: `BUILD_NUMBER=1 scripts/release.sh 1.0.0`; add `--skip-notarize` for a signed-only DMG. One-time setup (Developer ID cert + notarytool keychain profile) is documented in the script header. |

## Prerequisites

- `curl` and `sqlite3` (both ship with macOS). Network access to `download.wikdict.com`.

## Rerunning

```sh
./scripts/fetch-dictionary.sh    # rebuild Dictionary.sqlite3 (~25 s incl. ~47 MB download)
./scripts/make-fixture.sh        # rebuild fixture.sqlite3 (downloads again; set
                                 #   WIKDICT_DE=/path/de-en.sqlite3 WIKDICT_EN=... to reuse local copies)
```

Both scripts are idempotent: they always rebuild their output from scratch. The
fixture is committed normally (the root `.gitignore` has an explicit exception
for it); `Dictionary.sqlite3` stays untracked.

## The `fold` column

`fold` is the search key: lowercased `written_rep` with diacritics folded to the
base letter (`ä`→`a`, `é`→`e`, …), `ß`→`ss`, and stray invisible characters
(soft hyphen, no-break space, U+FEFF, U+200E) cleaned up. Deliberately **not**
German transliteration: `ü`→`u`, never `ue` — typing "uber" must find "über",
typing "strasse" must find "Straße". Note SQLite's `lower()` is ASCII-only, so
capital diacritics (Ä, Ö, Ü, É, ẞ, …) have explicit `replace()` entries. The
app-side query fold must match this expression exactly; it is defined once in
`build-dictionary.sql` between the `@CORE-BEGIN@`/`@CORE-END@` markers.

## Data source & license

The dictionary data comes from [wikdict.com](https://wikdict.com/) (derived from
Wiktionary) and is licensed **CC-BY-SA 4.0**. Attribution ships in the app's
About UI.

## Supplemental offline dictionary (WordInfo v1)

Use Python 3.11+ from the project root. Xcode and the app never fetch sources.
`scripts/wordinfo/sources.json` pins the existing translation bundle and the three
source archives. Keep the matching archives in the ignored `04_Exports/WordInfo/`
directory. The trial's OpenThesaurus ZIP and WordNet XML gzip can be copied there
unchanged. The Kaikki source is the **raw English edition** (both languages).
Allow space for ~3.1 GB compressed plus the filtered SQLite file and build outputs.
The expanded JSONL is never stored.

```bash
# Explicit network step only if a matching archive is missing.
python3 scripts/wordinfo/sources.py --fetch
# Alternatively, rebuild the filtered cache from local pinned archives, offline.
python3 scripts/wordinfo/sources.py
# Test, then run offline conversion and print the 40-word comparison.
python3 -B -m unittest discover -s scripts/tests -p 'test_wordinfo*.py'
python3 scripts/build-wordinfo.py --manifest scripts/wordinfo/sources.json --verify-sample
```

A rolling URL may have advanced since the snapshot. A mismatch fails closed.
Restore the pinned archive from a trusted copy or review a new snapshot separately.
For an intentional update, stage files outside the active cache, verify the upstream
dates, notices, file lengths, compression integrity and SHA-256, then review the
manifest changes. Record the filtered database hash on the same Python/SQLite
toolchain. Review regenerated content before accepting a new fingerprint, including
changes due to a different SQLite version. Preserve the existing translation database.

The converter checks coverage even without the verbose flag. Compare the candidate
hashes from two builds. A size rejection leaves the inspected candidate under
`04_Exports/WordInfo/WordInfo.candidate.sqlite3` and preserves any existing
`01_Project/SmallDictionary/Resources/WordInfo.sqlite3`. Only a passing conversion
replaces that resource. Regenerate the Xcode project after adding resources.
