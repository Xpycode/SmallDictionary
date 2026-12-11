# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** build — typo suggestions technically validated; user trial pending. v1.0.0 remains released.
  <!-- Phase changed: 2026-12-11 -->
- **Focus:** single-row shortcut footer accepted; synonyms and etymology data trial approved for next pickup.
- **Artifact:** `04_Exports/CenteredFooter/SingleRow/SmallDictionary.app`, version 1.0/build 1.
  Fresh Debug build verified; tested in Atlas and helper cleaned up. User explicitly requested replacement;
  previous instance quit normally and fresh executable verified running (PID 62223), version 1.0/build 1.
- **Next:** run the bounded [synonyms and etymology data trial](TASKS.md#next-pickup--offline-synonyms-and-etymology-data-trial).
  Log-only close: no trial or feature implementation started. TS-E1 and Settings Spaces recheck remain open.
- **Execution:** [Typo plan](../IMPLEMENTATION_PLAN.md#typo-tasks), 3/3 technical tasks complete.
  Awaiting TS-E1 user acceptance; no technical blocker. Keep plan active until acceptance.
- **Blockers:** TS-E1 needs user feedback. Historical E3 final icon and Preferences feedback remain deferred.
- **Repo:** public at https://github.com/Xpycode/SmallDictionary; current work on `feature/answer-first-layout`.
  User authorized commit and push of current work; no release or merge to main requested.
- **Current handoff:** [Synonyms and origins data trial](sessions/2026-12-11.md#resume-synonyms-and-origins-data-trial)

## Recent
- **2026-12-11:** user accepted single-row footer and approved a future synonyms/etymology data trial; logged only.
- **2026-12-11:** centered single-row hints built and checked in Atlas; corrected build launched and verified.
- **2026-12-11:** added Command-Return lookup and corrected inactive Settings; 50 tests, build and Atlas passed.
- **2026-12-11:** corrected suggestion text alignment; user accepted the result.
- **2026-12-11:** typo Wave 3 performance/native validation passed; TS-E1 remains open.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Implementation plan](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-11 (footer accepted; synonyms/origins trial next; TS-E1 pending).*
