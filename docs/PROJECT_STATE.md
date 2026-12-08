# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** build — wave 1 complete; wave 2 ready, execution paused at the user wave boundary.
- **Focus:** Wave 2 next — 2.1 data pipeline, 2.2 hotkey service, 2.3 panel shell (parallel, disjoint files).
- **Execution:** [implementation plan](../IMPLEMENTATION_PLAN.md), 1/12 tasks; 1.1 complete
  with evidence (builds + tests green, agent behavior verified); external gates E1, E2, E3 open.
- **Next:** say "execute wave 2" (or "continue") to dispatch the three parallel tasks.
- **Blockers:** none.
- **Current handoff:** [2026-12-08 Setup + wave 1](sessions/2026-12-08.md#resume-pre-clear-2026-12-08).

## Recent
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

*Last updated: 2026-12-08.*
