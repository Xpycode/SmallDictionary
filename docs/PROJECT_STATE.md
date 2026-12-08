# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** define — setup and feature spec complete; no implementation yet.
- **Focus:** resolve the spec's open questions (default hotkey, deployment target,
  one merged vs. two bundled databases, result presentation), then create the
  implementation plan.
- **Next:** `make-plan` for `specs/offline-word-lookup.md` → then first implementation wave
  (Xcode project scaffold in `01_Project/`).
- **Blockers:** none.
- **Current handoff:** [2026-12-08 Setup session](sessions/2026-12-08.md).

## Recent
- **2026-12-08:** Project scaffolded (structure, Directions docs, entry points, git).
  Feasibility verified live: WikDict `de-en.sqlite3` (26 MB, 170,906 rows) and
  `en-de.sqlite3` (21 MB, 166,139 rows) download fine and answer both directions.
  Spec `specs/offline-word-lookup.md` written with acceptance criteria.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-08.*
