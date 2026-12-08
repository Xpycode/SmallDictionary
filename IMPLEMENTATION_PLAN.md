# Implementation Plan — SmallDictionary v1

> **Persists across sessions.** Execute using the shared `commands/execute.md` procedure.
> Repair scheduling errors while preserving task IDs, completed evidence and approved scope.
> Task state/evidence is authoritative here; TASKS links here and holds backlog/inbox.

**Progress:** 4/12; external acceptance: E1, E2, E3 open.
**Task states:** unchecked = pending / implemented-unverified / blocked (name gate);
checked = complete with required evidence.

## Goal
Ship SmallDictionary v1: a LaunchAway-style non-sandboxed macOS 15 agent app where a
user-assignable global hotkey (default Option-Space) opens a small panel for instant,
fully offline German↔English word lookup over a bundled 24.5 MB merged WikDict database.

Journey: user presses hotkey anywhere → types a word → ranked translations appear as they
type → Escape hides the panel; identical behavior with networking disabled; DMG exports
signed and notarized like LaunchAway.

## Acceptance Criteria
From `docs/specs/offline-word-lookup.md` (authoritative):
- [ ] Hotkey (default Option-Space, user-assignable) shows a focused floating panel; no Dock icon.
- [ ] German or English input returns ranked translations (exact → prefix → substring), both directions, no mode switch.
- [ ] "strasse"/"STRASSE" finds "Straße" (fold column); results capped at 50; stale queries cancelled; lookups < 50 ms after keystroke.
- [ ] Escape/hotkey hides panel; app stays resident; zero network calls ever.
- [ ] Copy result with confirmation; empty/no-match/missing-DB states handled.
- [ ] About credits WikDict/Wiktionary CC-BY-SA 4.0.
- [ ] Release DMG Developer-ID signed, notarized, passes `spctl` + `stapler validate`.

## Specs
- `docs/specs/offline-word-lookup.md` — v1 requirements (status: Approved; open questions resolved 2026-12-08)

## Researched interfaces (established before dispatch)

**Fold algorithm** (build time in SQL, runtime in Swift — must produce identical output):
`fold(s) = s.lowercased().folding(.diacriticInsensitive)` then `ß` → `ss` (ä→a, ö→o, ü→u
via diacritic folding). Query side adds a second pass collapsing `ae→a, oe→o, ue→u` in user
input only (never in DB — verified: folding ä→ae in the DB breaks "uber"→"über").

**Bundled database** (verified built at /tmp/dict_lean.sqlite3 by research, 2026-12-08):
```sql
CREATE TABLE lookup (
  lang TEXT NOT NULL,          -- 'de' (from de-en.simple_translation) | 'en' (from en-de)
  written_rep TEXT NOT NULL,   -- display headword
  fold TEXT NOT NULL,          -- folded key
  trans_list TEXT NOT NULL,    -- pipe-separated translations
  max_score REAL, rel_importance REAL
);
CREATE INDEX idx_lookup_fold ON lookup(fold, lang, max_score DESC);
```
275,549 rows, 24.5 MB VACUUM'd; no sense table in v1 (is_good filtering not needed —
max_score already ranks); no FTS5 in v1 (early-exit LIKE tier stays under the 50 ms budget;
FTS is a documented later optimization at +13 MB).

**Query tiers** (measured): exact `fold = :q` (0.14 ms) and prefix range
`fold >= :q AND fold < :q || X'FF'` (0.04 ms) every keystroke; substring
`fold LIKE '%'||:q||'%' ORDER BY max_score DESC LIMIT 50` early-exit (typically 3–85 ms)
only when tiers 1–2 return too few results. Do NOT use prefix LIKE (45 ms — BINARY index
can't serve it).

**Hotkey binding:** `HotKeyBinding(keyCode: UInt32, modifiers: UInt32 Carbon masks)`;
default `optionKey + kVK_Space (49)` = Option-Space (free of default system conflicts;
Spotlight is Cmd-Space, input-source switching is Ctrl-Space). Store in UserDefaults
(`hotKeyCode`, `hotKeyModifiers`). Non-sandboxed ⇒ Option-only registration works on
macOS 15 (the Cmd/Ctrl requirement in LaunchAway's `HotKeyService.isValid` exists for
sandboxed apps — relax it; keep status-error surfacing, fallback to default on failure,
silent-conflict caveat documented: `RegisterEventHotKey` returns noErr even when another
app holds the combo).

**LaunchAway patterns to port** (verified macOS-15-safe by research; no `@available` needed):
Carbon `RegisterEventHotKey` with non-capturing `EventHandlerUPP` + `Unmanaged` context box
(`import Carbon.HIToolbox`, not bare `Carbon`); `NSPanel` subclass with
`[.borderless, .nonactivatingPanel]` set at init, `canBecomeKey = true`, `.floating` level,
`[.canJoinAllSpaces, .fullScreenAuxiliary]`; `makeKeyAndOrderFront` without
`NSApp.activate`; click-away dismissal via global mouse monitor; Escape via
`.onKeyPress`; XcodeGen `project.yml` as project source of truth; manual Developer ID
signing + hardened runtime, no sandbox; release chain from LaunchAway `scripts/release.sh`.

**App settings/persistence:** `AppSettings` (`@Observable @MainActor`) singleton mirroring
LaunchAway `Model/AppSettings.swift`, `onHotKeyChange` callback → rebind.

## Execution schedule and ownership
- Execution scope/limits: plan approved 2026-12-08; execution not yet requested. No
  publishing, App Store, Sparkle, or design-system work in v1.
- Coordinator-owned files/resources: `01_Project/project.yml`, Xcode project generation,
  `App/AppDelegate.swift` graph wiring, build/test runs, git, shared `Resources/`.
- Interfaces to establish before dispatch: fold spec, DB schema, query tiers,
  `HotKeyBinding`, `PanelController.summon()/dismiss()`, `DictionaryStore.lookup(_:) async -> LookupPage`, all specified above and in each task's contract.

## Tasks

### Wave 1 — project scaffold (coordinator; single task: creates the shared build resource every later task compiles against)

- [x] **1.1**: XcodeGen scaffold → `01_Project/project.yml`, `01_Project/SmallDictionary/App/AppDelegate.swift`, `Resources/Info.plist`
  - Depends on / external gates: none
  - Owns: `01_Project/project.yml`, `App/`, `Resources/Info.plist` (LSUIElement true, `NSApp.setActivationPolicy(.accessory)`)
  - Interface: targets `SmallDictionary` (app) + `SmallDictionaryTests`; Debug/Release; macOS 15.0; Swift 6; `DEVELOPMENT_TEAM = FDMSRXXN73`; hardened runtime; no sandbox; bundle id `com.lucesumbrarum.SmallDictionary`; source folders `App/ HotKey/ Panel/ Model/ Services/ ViewModels/ Views/ Settings/ Resources/`
  - Success: `xcodegen generate` then `xcodebuild -scheme SmallDictionary -configuration Debug build` succeeds; app launches with no Dock icon
  - Backpressure: the two commands above, run from `01_Project/`
  - **Complete 2026-12-08:** xcodegen 2.46 generated `SmallDictionary.xcodeproj` (targets: SmallDictionary, SmallDictionaryTestSupport, SmallDictionaryTests; schemes: SmallDictionary, SmallDictionaryChecks). Debug build succeeded; `SmallDictionaryChecks` test suite passed (ScaffoldSmokeTests 1/1); Release build succeeded (`CODE_SIGNING_ALLOWED=NO` pending release credentials — full Developer ID signing exercised in 5.2). Built Info.plist verified: `LSUIElement=true`, `CFBundleIdentifier=com.lucesumbrarum.SmallDictionary`, `LSMinimumSystemVersion=15.0`. App launched from the fresh artifact, ran with no Dock icon/window, quit cleanly on SIGTERM (PID 44239). Generated `.xcodeproj` gitignored like LaunchAway (`project.yml` is source of truth).

### Wave 2 (parallel — disjoint ownership; all depend on 1.1)

- [ ] **2.1**: Dictionary data pipeline → `scripts/fetch-dictionary.sh`, `scripts/build-dictionary.sql`, `scripts/make-fixture.sh`
  - Depends on: 1.1
  - External gates: none (network at build time only)
  - Owns: `scripts/`, output `Resources/Dictionary.sqlite3` (gitignored) + `SmallDictionaryTests/Fixtures/fixture.sqlite3` (tiny committed fixture, ~50 rows incl. Straße/Haus/house/über)
  - Interface: DB schema + fold spec above; `make-fixture.sh` applies the identical fold SQL to the fixture
  - Success: fetch script downloads both WikDict DBs (pinned URLs, `sqlite/2/`), builds the 24.5 MB merged DB (275,549 rows), VACUUMs, `PRAGMA integrity_check` ok; fixture builds; row counts verified
  - Backpressure: `scripts/fetch-dictionary.sh && sqlite3 Resources/Dictionary.sqlite3 "SELECT COUNT(*) FROM lookup;"` → 275549
  - **Complete 2026-12-08 (agent data-pipeline):** `fetch-dictionary.sh` (idempotent, ~25 s) + `build-dictionary.sql` + `make-fixture.sh` + `scripts/README.md`. Verified: 275,549 rows (147,113 de + 128,436 en), 23.3 MB after VACUUM, `integrity_check` ok. Fixture reuses the import SQL's core block verbatim (schema diff identical); fold cross-checked against an independent implementation over all 275,549 headwords — 0 mismatches. Timings: exact 0.02–0.34 ms, prefix 0.03–0.16 ms, substring 6.2–8.6 ms. Coordinator independently re-verified row count, sanity rows (haus/strasse/house), integrity, fixture (46 rows, Straße present). Data-quality findings: SQLite `lower()` is ASCII-only (explicit capital-diacritic replaces needed); invisible-char debris stripped by fold; WikDict headword noise (HTML/wiki remnants) noted to TASKS Inbox.

- [ ] **2.2**: Hotkey service + app settings + recorder UI → `HotKey/`, `Model/AppSettings.swift`, `Settings/HotKeyRecorderView.swift`
  - Depends on: 1.1
  - External gates: none
  - Owns: `HotKey/HotKeyService.swift`, `HotKey/HotKeyFormatter.swift`, `HotKey/HotKeyError.swift`, `Model/AppSettings.swift`, `Settings/HotKeyRecorderView.swift`, `HotKey/HotKeyServiceTests.swift`
  - Interface: `HotKeyService.register(_:onPress:) throws` with relaxed validation (any modifier incl. option-only; reject no-modifier and function keys), `AppSettings.hotKeyBinding` with `onHotKeyChange`, binding persisted per spec; recorder = local NSEvent keyDown monitor, Esc cancels
  - Success: registration with Option-Space succeeds in a test host; fallback-to-default on failure; unit tests for validation/formatting/persistence
  - Backpressure: `xcodebuild test -only-testing:SmallDictionaryTests/HotKeyServiceTests`
  - **Complete 2026-12-08 (agent hotkey):** Ported LaunchAway's HotKeyService/AppSettings/recorder with required changes: default Option-Space (`optionKey` + kVK_Space 49); validation relaxed for option-only (non-sandboxed) but structural (rejects no-modifier and modifier-key codes); `HotKeyBinding.normalized` strips insignificant masks; spelled-out formatter ("Option-Space") per house rule; AppKit-backed recorder button; defaults-injectable `AppSettings` for tests; signature `'SDct'`. 57 tests (HotKeyService 20, HotKeyBinding 28, AppSettings 9) pass; no real hotkey registered in tests. API for wave 4: `register(_:onTrigger:)`, `rebind(_:onTrigger:)`, `unregister()`, `AppSettings.shared.onHotKeyChange` (see plan interfaces + agent report in session log).

- [ ] **2.3**: Panel shell → `Panel/LookupPanel.swift`, `Panel/LookupPanelController.swift`, `Views/PanelRootView.swift`
  - Depends on: 1.1
  - External gates: none
  - Owns: `Panel/`, `Views/PanelRootView.swift` (placeholder content)
  - Interface: `PanelController.summon()` (position near mouse, top-third like LaunchAway), `dismiss()`, `onDismiss` callback; borderless nonactivating NSPanel per LaunchAway pattern; click-away monitor; `acceptsFirstMouse` hosting view
  - Success: panel shows/hides programmatically in manual run; no activation steal (frontmost app keeps focus when panel opens via test harness)
  - Backpressure: `xcodebuild build` + `SmallDictionaryTests/PanelControllerTests` (summon/dismiss state machine)
  - **Complete 2026-12-08 (agent panel):** `LookupPanel` (borderless nonactivating NSPanel, canBecomeKey, floating, all-Spaces), `LookupPanelController` (summon near-mouse top-third, `makeKeyAndOrderFront`, click-away monitor with deinit safety net, guarded idempotent `dismiss()` firing `onDismiss` once, `toggle()`), `VisualEffectView` backdrop, `PanelRootView` placeholder (480×320). 6 tests pass (no duplicate panel/monitor on re-summon, dismiss/toggle/deinit semantics; monitor-teardown RunLoop pump for the nonisolated-deinit hop). API for wave 4: `summon()`, `dismiss()`, `toggle()`, `isVisible`, `onDismiss`.

### Wave 3 (parallel — disjoint ownership; consume wave 2 interfaces)

- [ ] **3.1**: Lookup engine → `Services/Fold.swift`, `Services/DictionaryStore.swift`, `Services/DictionaryModels.swift`
  - Depends on: 2.1 (fixture + schema)
  - External gates: none
  - Owns: `Services/`, `SmallDictionaryTests/FoldTests.swift`, `SmallDictionaryTests/DictionaryStoreTests.swift`
  - Interface: `DictionaryStore` actor, `lookup(_ query: String) async -> LookupPage` with tier results + `lang` labels, cap 50, `LookupResult {lang, headword, translations: [String], maxScore, relImportance}`; opens DB `SQLITE_OPEN_READONLY`
  - Success: FoldTests prove Swift fold ≡ SQL fold (incl. Straße→strasse, STRASSE, Häuser, über/uber, ae/oe/ue second pass); DictionaryStoreTests against fixture cover exact/prefix/substring tiers, both directions, cap, missing-DB error
  - Backpressure: `xcodebuild test -only-testing:SmallDictionaryTests/FoldTests -only-testing:SmallDictionaryTests/DictionaryStoreTests`

- [ ] **3.2**: Search UI + view model → `ViewModels/LookupViewModel.swift`, `Views/SearchField.swift`, `Views/ResultsList.swift`, `Views/EmptyStateView.swift`
  - Depends on: 3.1, 2.3
  - External gates: none
  - Owns: `ViewModels/`, `Views/SearchField.swift`, `Views/ResultsList.swift`, `Views/EmptyStateView.swift`
  - Interface: `LookupViewModel` (`@MainActor @Observable`): debounce ~50 ms, task cancellation of stale queries, results publishing, copy-to-pasteboard with confirmation, empty/no-match/missing-DB states; `SearchField` = NSTextField wrapper (house rule: AppKit controls), results list display-only SwiftUI
  - Success: typing in the panel shows tiered results; stale-query cancellation proven by unit test (rapid input changes → only final query's results published); copy works
  - Backpressure: `xcodebuild test -only-testing:SmallDictionaryTests/LookupViewModelTests`

- [ ] **3.3**: Settings + About → `Views/SettingsView.swift`, `Views/AboutView.swift`, `Settings/SettingsWindowController.swift`
  - Depends on: 2.2 (recorder)
  - External gates: none
  - Owns: `Views/SettingsView.swift`, `Views/AboutView.swift`, `Settings/SettingsWindowController.swift`
  - Interface: gear button in panel opens standard window with hotkey recorder (from 2.2) + About with WikDict/Wiktionary CC-BY-SA 4.0 attribution (link to license + wikdict.com); controls via AppKit wrappers
  - Success: recorder rebinding changes the live hotkey; attribution visible
  - Backpressure: manual verification step in 5.1 covers it (no unit tests for window UI)

### Wave 4 (serial integration — coordinator)

- [ ] **4.1**: App graph integration → `App/AppDelegate.swift`, `Views/PanelRootView.swift`
  - Depends on: 2.2, 2.3, 3.1, 3.2, 3.3
  - External gates: none
  - Owns: `App/AppDelegate.swift`, `Views/PanelRootView.swift`, `Panel/LookupPanelController.swift` (final wiring only)
  - Interface: hotkey → summon → LookupViewModel reset; Escape/hotkey toggle; click-away dismiss; settings window from panel; missing-DB banner path; teardown in `applicationWillTerminate` (nonisolated deinit rule from LaunchAway)
  - Success: full journey works: hotkey → type → results → copy → Escape → hotkey again; app keeps running, no Dock icon
  - Backpressure: `xcodebuild build` + full test suite + manual journey in 5.1

- [ ] **4.2**: Placeholder app icon → `Resources/Assets.xcassets/AppIcon.appiconset`
  - Depends on: 1.1 (asset catalog) only
  - External gates: E3 (final branding decision replaces it)
  - Owns: `Resources/Assets.xcassets/AppIcon.appiconset`
  - Success: app shows a distinctive placeholder icon (not blank/generic); DMG looks intentional
  - Backpressure: `xcodebuild build` + visual check in 5.1

### Wave 5 (verification + release)

- [ ] **5.1**: Full verification pass
  - Depends on: 4.1, 4.2
  - External gates: none
  - Owns: verification evidence in `docs/sessions/`
  - Success: clean Debug + Release builds; all tests green; **offline check**: Mac networking disabled, full journey (hotkey, both directions, "strasse"→Straße, copy, settings persistence across relaunch) passes; lookup latency feels instant (spot-check 20 queries); no network APIs anywhere (grep for network frameworks = none, no `Network`, `URLSession`, `CFNetwork`)
  - Backpressure: documented command outputs + checklist in session log

- [ ] **5.2**: Release pipeline → `scripts/release.sh`
  - Depends on: 5.1
  - External gates: E2 (notarytool keychain profile + Developer ID cert available)
  - Owns: `scripts/release.sh` (adapted from LaunchAway: xcodegen → archive → export Developer ID → codesign verify → DMG → notarytool submit → stapler), no Sparkle
  - Success: unsigned-app `spctl -a -t exec` rejected before signing, accepted after signing+stapling; DMG built
  - Backpressure: `spctl -a -vvv` and `stapler validate` outputs retained

## External checks

- [ ] **E1**: User acceptance of the full journey on the user's Mac
  - Depends on: 5.1
  - Requires: fresh build handed off per app-handoff procedure; user trial with networking off
  - Gates: spec acceptance criteria; overall v1 completion
  - Success / verification: user confirms hotkey default comfort, result quality (everyday words), copy behavior
  - While unavailable: plan complete at "implemented, validated"; completion claim withheld
- [ ] **E2**: Notarization credentials/profile available (reuse LaunchAway keychain profile)
  - Depends: 5.2 attempt; gates its completion
- [ ] **E3**: Final icon/branding decision (user supplies or approves design; placeholder until then)
  - Gates: Gumroad-quality release; not internal verification tasks

---

## Operational Learnings
- `RegisterEventHotKey` returns `noErr` even on silent conflicts — hotkey always re-assignable, status errors surfaced (research 2026-12-08).
- Option-only hotkeys are rejected only for sandboxed apps on macOS 15+; SmallDictionary is non-sandboxed like LaunchAway, so Option-Space is valid (research 2026-12-08).
- `LIKE 'x%'` scans (45 ms) on a BINARY index; use range scans for prefix; FTS5 trigram is the +13 MB fallback if substring ever exceeds budget.
- Do not fold ä→ae in the database; "uber"→"über" breaks. Fold diacritics to base letters, ß→ss, and collapse ae/oe/ue on the query side only.

## Blocked Tasks
(none)

---

## Execution Log

| Wave / task IDs | Assignments or serial reason | Validation / evidence | Commits or exception | Remaining gates / next action or stop reason |
|---|---|---|---|---|
| 1 / 1.1 | Coordinator (shared build resource; single task wave per plan) | `xcodegen generate` OK; Debug build SUCCEEDED; test suite passed (ScaffoldSmokeTests 1/1); Release build SUCCEEDED (signing deferred to 5.2); built plist LSUIElement=true, bundle id + 15.0 min verified; launched fresh artifact, ran as agent, quit cleanly (SIGTERM, PID 44239) | `abe7d0e` | Wave 2 ready (2.1, 2.2, 2.3 parallel); execution paused at user wave boundary |
| 2 / 2.1, 2.2, 2.3 | Three parallel fresh-context agents, disjoint ownership (data-pipeline, hotkey, panel); coordinator owned .gitignore fixture exception + integration build | 2.1: scripts green, 275,549 rows, 23.3 MB, integrity ok, timings ≤ 8.6 ms; fixture 46 rows verified. 2.2: 57 tests pass. 2.3: 6 tests pass. Integrated: `xcodegen generate` + Debug build SUCCEEDED, full suite 64/64 in 1.17 s, Release build SUCCEEDED (CODE_SIGNING_ALLOWED=NO); coordinator re-verified DB row count/sanity/integrity independently. Only expected warning: AppIcon unassigned (fixed by 4.2) | `<this commit>` | Wave 3 ready (3.1 needs 2.1 fixture ✓; 3.2 needs 3.1+2.3; 3.3 needs 2.2 ✓ — 3.1 and 3.3 parallel, then 3.2); execution paused at user wave boundary |
<!-- Updated by /execute as waves complete; do not prefill completions. |

---
*Keep active while required work or acceptance is incomplete. On completion, archive with
execution evidence and update incoming links before retiring the active copy.*
