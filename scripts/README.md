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
