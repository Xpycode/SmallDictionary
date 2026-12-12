# WI-7 · Offline lookup validation

12 December 2026, M1-Max.local, source 9ab1f1b, Debug 1.0 (1). The candidate and raw
evidence are local to this Mac in
`/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/WordInfo/Wave4`.
The app was copied with ditto from DD/Build/Products/Debug. Recursive comparison was clean.
The executable is linker-signed ad hoc, with no release signature or notarization.

## Reproduce from the project root

Use a fresh output directory for another run. No project inputs changed since generation.

```bash
W=04_Exports/WordInfo/Wave4
python3 -m unittest discover -s scripts/tests -p 'test_wordinfo*.py'
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -configuration Debug -derivedDataPath "$W/DD" -skip-testing:SmallDictionaryTests/PanelControllerTests
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug -derivedDataPath "$W/DD" build
test ! -e "$W/SmallDictionary.app" && ditto "$W/DD/Build/Products/Debug/SmallDictionary.app" "$W/SmallDictionary.app" || exit 1
R="$W/SmallDictionary.app/Contents/Resources"
for f in Dictionary.sqlite3 WordInfo.sqlite3 WordInfoCredits.txt; do cmp "01_Project/SmallDictionary/Resources/$f" "$R/$f" || exit 1; done
sqlite3 -readonly "$R/WordInfo.sqlite3" 'PRAGMA integrity_check;'
```

P passed 14 temporary-fixture tests. S passed 172 tests in the hostless framework,
with private pasteboards, isolated defaults and fixtures. Interactive PanelControllerTests
were excluded to keep windows off the user desktop. The sandboxed Swift plugin failed
before tests. Retrying outside the sandbox succeeded, as did B. See python.log, swift.log
(initial failure), retry.log, DD/Logs/Test and build.log, 22:52–22:54 CET.

V passed all three byte comparisons and SQLite returned ok. Dictionary matches the pinned
manifest and WordInfo metadata. WordInfo matches the approved build exactly, including its
previously checked size limits. Lookup uses local read-only stores. A Swift source scan
found no URLSession, URLRequest, NSURLConnection or NWConnection usage. No network
configuration was changed or external credits link followed.

| File | SHA-256 |
|---|---|
| Dictionary.sqlite3 | d5abee9ea5bd3379ad3ce521a2ff3c794bb12e6d2ef200f64db6cd60e8a352ab |
| WordInfo.sqlite3 | 5b00b446f223657551c6add04c1ae3b558bb02dabe8cab31c468a268419a58e0 |
| WordInfoCredits.txt | a622a2acf34aefca209bfc60979a6272122eab361e323211057f21e7e71e9a73 |
| SmallDictionary | 3a55c953fcf036580c17929bd9c0a3711c47ae8e94b07eaf58629ecfeec97ffc |
| SmallDictionary.debug.dylib | f132d85831221743126ac610113c35cc7384c099ba48d205f879ec9a23027b3a |

## Lookup timing

Timing.swift links the Debug test support framework and reads the candidate's databases.
Twelve paired runs alternated which configuration ran first. Both used the same view model
and a private pasteboard. Only the supplemental provider varied. ContinuousClock measured
from the final query edit through search task completion, then supplemental task completion.
Times include the 50 ms debounce. Cold means a new store with normal OS caching.
These are task timings, excluding window rendering and app startup.

| Median ms | Samples per arm | Translation only | With provider, translation | With provider, both |
|---|---:|---:|---:|---:|
| Cold Bank | 12 | 55.74 | 56.60 | 58.05 |
| Warm light, Handschuh, bank, Bank | 48 | 56.61 | 57.14 | 58.39 |
| Rapid edits ending on light | 12 | 54.18 | 54.24 | 55.43 |

All 144 ordered translation ID lists matched their respective scenarios. Each enabled lookup
switched to Origins before the next edit. The burst entered l, li, lig, Bank, ligh at 10 ms
intervals before light. The bar disappeared on edits and final results reset to Translations.
Delayed-provider and stale in-flight tests separately covered responses arriving out of order.
Rapid translation maxima differed (55.30 vs 84.32 ms). The slower sample preceded supplemental
completion by 0.59 ms. The longest warm searches in both arms involved Handschuh.
Probe.swift disabled only substring fallback. Six exact/prefix matches fall below the normal
threshold of ten. Median translation time fell from 95.07 to 55.36 ms without the provider
and from 85.42 to 55.58 ms with it. Production thresholds remain unchanged.

A second run checked the rapid outlier with 20 pairs and an explicit sub-second
assertion before converting durations to microseconds (Repeat.swift, repeat.log).
All 240 ordered lists again matched by scenario. Rapid medians were 55.12 and 55.45 ms,
maxima 78.75 and 60.26 ms respectively. Neither arm consistently had the longer tail.

## G3 · Atlas evidence

The helper copied this candidate and reported the matching executable under its copy
(PID 51396). DEBUG SMALLDICTIONARY_TEST_SHOW_PANEL=1 opened the panel. Generic typing
was refused before delivery. The screenshot and accessibility tree confirmed a focused
search field and no sheet. Explicitly targeting window 160261 worked. The global shortcut
was outside this check. Screenshots below are in the local Atlas folder.

- translation.png, synonyms.png, lookup.png — Bank, Tab, Down selected Sitzbank in the
  German seating group. Banking terms and English senses remained separate. The footer
  followed selection. Command-Return opened Sitzbank with translations and no mode bar.
- long.png, end.png, light.png — clicked Origins for light, scrolled to history five and
  the article credit. Command-2 returned to the top with Similar and Opposites separated.
- one.png, skip.png — typing after the mode change worked. Handschuh has zero groups and
  one history in SQLite. Command-2 stayed on Translations and Tab skipped to Origins.
- typo.png, missing.png — maintenancee suggested maintenance. zzzqqqzzzyyy had no matches.
  Neither showed the bar.
- lower.png, idle.png — bank and Command-3 showed separately numbered German and English
  histories. Escape cleared search. Return dismissal without copying is covered by
  testOriginsSkipDisabledSynonymsAndCloseWithoutCopy on a private pasteboard.
- settings.png, scrolled.png — Command-Comma opened Settings. Credits scrolled from
  OpenThesaurus to the Princeton notice. Atlas closed the copy and cleanup listed no work.

One English bank gloss ends mid-word at “centrif…”. The stored text matches the screen.
The importer limits definitions to 120 characters. Track word-boundary shortening separately.
WI-E1 remains open for the user's assessment of both languages, headings, histories and keyboard flow.
