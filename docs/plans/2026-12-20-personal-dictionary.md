# Personal Dictionary

PD1 and PD2 verified. PD3 implemented, keyboard and focus acceptance pending. PD4 partially verified headlessly. The signed 1.1 release has its own acceptance plan.

## What someone can do

Imagine looking up *Ausfall* while translating an internet provider’s status page. Choose **Add translation**, enter “service interruption”, and optionally add “internet or power service”. Save it and the personal translation appears first under Ausfall. **Also show in reverse lookup** starts unchecked. Turning it on makes the pair discoverable from either word. Copy or look up a translation using its text alone.

For a new headword, the editor opens from an empty result with the query prefilled. The editor always shows the source and target languages. Editing a bundled translation creates a personal replacement for that pair. **Restore original** removes the replacement and reveals the current bundled result. **Delete** removes a user-created entry. Cancelling leaves the last saved result intact.

## Delivery sequence

Each task owns its tests. The coordinator owns project generation, integration and release records.

1. **PD1 · Save and retrieve a personal pair.** No prerequisite or external gate. Add a PersonalDictionaryStore actor and model under Services, with a writable SQLite file under per-user Application Support. Inject a temporary location in tests. Use a stable entry ID and store language, original spelling, translation, optional note and reverse preference. Identify an overridden base pair by language and both original strings. Use folded keys only for searching. Create the schema on demand and version it. Test reopening after saving, concurrent edits, duplicate saves, deletion and a failed write with the original intact. The optional reverse result derives from the same saved record.
2. **PD2 · Return personal entries through ordinary lookup.** Depends on PD1. Own DictionaryStore, DictionaryModels, LookupViewModel and lookup tests. Merge personal entries into exact and prefix results, preserving exact-match priority, deduplicating displayed pairs and applying limits after merging. Personal exact matches take precedence over typo suggestions. Carry entry identity and note separately from copyable text. Verify add, edit, restore and delete with bundled fixtures, language collisions, direction changes and a replacement dictionary version. If a previously overridden base pair disappears after an update, keep the personal translation available. A personal-store failure must leave bundled lookup usable and surface the error.
3. **PD3 · Add and edit from the lookup panel.** Depends on PD2. Own PanelRootView, panel controller, editor, action wiring and Help text. Before UI coding, show a placement sketch for an existing result and an empty result, and confirm the editor placement. Use existing AppKit-backed control conventions. Include explicit language direction, save, cancel and context-appropriate restore or delete. Validate empty and whitespace-only inputs, keyboard-only editing and focus restoration. Saving refreshes the current query. An unsuccessful save keeps the draft open.
4. **PD4 · Verify offline use and persistence.** Depends on PD3. Own integration evidence. In an isolated helper profile, add a new headword, edit a bundled pair, toggle reverse lookup, relaunch, and replace the app bundle while retaining the profile. Verify the note and ranking, restore the bundled pair, delete the new headword, and confirm the shipped database hash is identical before and after the edits. Capture light and dark screenshots. Interactive acceptance requires a ready Atlas helper.

## Validation

Use the hostless SmallDictionaryChecks scheme with an isolated derived-data directory. For PD1 and PD2, select the new store and lookup tests individually with `-only-testing`. For PD3 and PD4, run the established integrated suite:

```sh
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -skip-testing:SmallDictionaryTests/PanelControllerTests -derivedDataPath 04_Exports/PersonalDictionaryChecks
```

## Execution evidence

- The user approved the menu beside Settings and a separate editor window. Fresh agents implemented storage, lookup integration and the independent editor component. The coordinator wired the panel, generated the project and tested the integrated build. Separating the window from panel wiring allowed development against the agreed store API. A separate reviewer checked ranking, entry identity and the UI actions.
- PD1–PD3 implementation is in local commit `3878cb5`. The final hostless run passed 234 tests, including 11 Personal Dictionary tests. The integrated Debug build and resource check passed. All 20 Python tests passed.
- A separate two-process check used a disposable personal store. It saved and retrieved a replacement in both directions with its note, reopened the same personal store against the original build 1102 database, then restored the bundled pair. The Debug bundle’s translation database matches its original input checksum.
- The helper account was logged out. Check keyboard navigation, cancel/save focus, editing after a real relaunch, and light/dark screenshots in the helper. PD3 interactive acceptance and PD4 remain open. [Resume](../sessions/2026-12-20.md#resume-after-personal-dictionary-implementation).
