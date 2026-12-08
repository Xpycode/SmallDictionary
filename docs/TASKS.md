# Tasks

## Active plan
None yet — run `make-plan` for `specs/offline-word-lookup.md` to create and link it here.
The plan owns task status and evidence; entries below are backlog mappings without mirrored
checkboxes.

## Backlog (from spec acceptance criteria)
- Create Xcode project in `01_Project/` (bundle id `com.lucesumbrarum.SmallDictionary`,
  team FDMSRXXN73, Swift 6, hardened runtime, LSUIElement agent app).
- Data pipeline: script to download WikDict `de-en.sqlite3` + `en-de.sqlite3` into app
  resources (gitignored); decide merged single DB vs. two bundled DBs.
- Global hotkey + floating search panel (show on hotkey, focus field, hide on Escape,
  app stays resident; no conflict with LaunchAway's Option-Command-Space).
- Bidirectional lookup with auto-detected query language, exact match first, then prefix
  and substring fallbacks, ranked by WikDict score/importance; results capped and stale
  queries cancelled (debounce).
- Umlaut folding (ae/oe/ue/ss → ä/ö/ü/ß) for case-insensitive lookups; multi-word phrase
  support.
- Copy result to pasteboard with confirmation; empty and no-match states; missing-DB error.
- Offline verification: app performs zero network calls (verify with Wi-Fi off).
- About UI with WikDict/Wiktionary CC-BY-SA 4.0 attribution.
- Release export: Developer ID signed, notarized DMG passing `spctl` and `stapler validate`.

## Inbox
- App icon (02_Design) — decide design later.
- LICENSE file choice for app code (data license is CC-BY-SA regardless) — user decision.
