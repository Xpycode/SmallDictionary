# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** build — plan approved, execution not yet requested.
- **Focus:** IMPLEMENTATION_PLAN.md ready; wave 1 (XcodeGen scaffold) is the first ready task.
- **Execution:** [implementation plan](../IMPLEMENTATION_PLAN.md), 0/12 tasks; waves 1–5
  defined with disjoint ownership; external gates E1 (user acceptance), E2 (notarization
  credentials), E3 (icon/branding) open.
- **Next:** `execute` to start wave 1 (project scaffold), then parallel wave 2
  (data pipeline, hotkey, panel shell).
- **Blockers:** none.
- **Current handoff:** [2026-12-08 Planning session](sessions/2026-12-08.md#planning).

## Recent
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

*Last updated: 2026-12-08.*
