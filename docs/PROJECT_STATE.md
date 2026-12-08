# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** build — waves 1–4 complete (9/12); wave 5 ready, execution paused at the user wave boundary.
- **Focus:** Wave 5 next — 5.1 full verification pass (manual journey, offline check, icon visual
  check) needs a fresh build handed to the user; 5.2 release pipeline after E2 credentials.
- **Execution:** [implementation plan](../IMPLEMENTATION_PLAN.md), 9/12 tasks (1.1, 2.1–2.3,
  3.1–3.3, 4.1–4.2 complete with evidence; integrated build 106/106 tests green, Debug+Release
  clean, AppIcon warning gone); external gates E1, E2, E3 open.
- **Next:** say "execute wave 5" for the verification pass (5.1) and release pipeline (5.2, needs E2).
- **Blockers:** none.
- **Current handoff:** [2026-12-08 Wave 4 resume](sessions/2026-12-08.md#resume-pre-clear-wave-4).

## Recent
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

*Last updated: 2026-12-08 (wave 4).*
