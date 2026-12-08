# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** build — waves 1–4 complete; wave 5 automated verification done, **awaiting user manual trial (E1)**.
- **Focus:** User trial of the fresh Wave-5 build (journey with networking off, icon visual check) closes
  5.1/E1; then one-time notarytool profile setup (E2) unlocks the 5.2 release run.
- **Execution:** [implementation plan](../IMPLEMENTATION_PLAN.md), 9/12 tasks complete with evidence
  (1.1, 2.1–2.3, 3.1–3.3, 4.1–4.2); 5.1 automated pass green (clean Debug+Release builds, 106/106
  tests, zero network APIs in source + binary, 20-query latency ≤ 0.4 ms exact/prefix), manual trial
  handed to user; 5.2 `scripts/release.sh` written and syntax-checked, run blocked on E2 (Developer ID
  cert present, notarytool keychain profile missing on this Mac) + 5.1 trial. External gates E1, E2, E3 open.
- **Next:** user runs the trial checklist (below / session log); then `xcrun notarytool store-credentials
  SmallDictionary …` and `BUILD_NUMBER=1 scripts/release.sh 1.0.0`.
- **Blockers:** E2 — no notarytool keychain profile on this Mac (one-time per-Mac setup, App Store
  Connect API key from 99-AUTH).
- **Current handoff:** [2026-12-08 Wave 5 resume](sessions/2026-12-08.md#resume-pre-clear-wave-5).

## Recent
- **2026-12-08 (wave 5):** Automated verification green: clean Debug + Release builds, 106/106
  tests, network-API grep 0 matches, binary links no network framework, 20-query latency spot
  check (exact/prefix ≤ 0.36 ms, substring worst 72 ms). Fresh Debug artifact preserved at
  `04_Exports/Wave5-DD/SmallDictionary.app`, launched and left running for the user trial (manual
  journey + offline + icon check pending = E1). `scripts/release.sh` written (LaunchAway port,
  no Sparkle); unsigned spctl rejection captured; E2 open — notarytool profile missing on this Mac.
- **2026-12-08 (wave 4):** App graph wired (hotkey → panel → lookup → settings, reset on
  dismiss, Escape, graceful teardown) and placeholder icon (gradient squircle, "a" with umlaut
  dots) — coordinator-owned serial wave; 106/106 tests, AppIcon warning gone.
- **2026-12-08 (wave 3):** Lookup engine (Fold ≡ SQL fold, tiered DictionaryStore actor,
  29 tests), search UI + view model (injectable debounce, stale-query cancellation proof,
  private-pasteboard copy tests, 13 tests), Settings/About window (recorder + CC-BY-SA
  attribution) — 3.1 + 3.3 parallel agents, then 3.2; integrated 106/106 tests green.
- **2026-12-08 (wave 2):** Data pipeline (275,549-row merged 23.3 MB DB + committed
  fixture, verified timings), hotkey service (Option-Space default, assignable, 57
  tests), panel shell (summon/dismiss/click-away, 6 tests) — all via parallel agents;
  integrated build 64/64 tests green.
- **2026-12-08 (wave 1):** XcodeGen scaffold complete: project.yml (macOS 15.0, Swift 6,
  com.lucesumbrarum.SmallDictionary, manual Developer ID for Release, no sandbox),
  agent-app shell (LSUIElement + .accessory), test-support framework pattern, app icon
  asset stub. Debug + Release builds and scaffold smoke test green; agent launch verified.
  Note: LaunchAway uses com.xpycode.* but identity doc + Conjoyn/Magpie confirm
  com.lucesumbrarum.* as canonical for new apps.
- **2026-12-08 (planning):** Researched via three parallel agents (LaunchAway patterns,
  WikDict DB design, hotkey APIs). Decisions D-0005/D-0006: default hotkey Option-Space
  (assignable, relaxed validation, non-sandboxed), macOS 15.0, one merged 24.5 MB folded
  lookup DB. 12-task plan written.
- **2026-12-08 (setup):** Project scaffolded (structure, Directions docs, entry points, git).
  Feasibility verified live: WikDict `de-en.sqlite3` (26 MB, 170,906 rows) and
  `en-de.sqlite3` (21 MB, 166,139 rows) download fine and answer both directions.
  Spec `specs/offline-word-lookup.md` written with acceptance criteria.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Implementation plan](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-08 (wave 5).*
