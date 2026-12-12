# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  bundled WikDict translations and supplemental data (~66 MB together).

## Now
- **Phase:** build — offline lookup. v1.0.0 remains released.
  <!-- Phase changed: 2026-12-11 -->
- **Focus:** remaining typo suggestion trial.
- **Artifact:** `04_Exports/WordInfo/ReturnKey/SmallDictionary.app`, Debug version 1.0/build 1.
  Atlas checked both mappings. Revised build launched and verified for user testing.
- **Next:** Collect TS-E1 feedback on the spelling suggestion and keyboard flow for maintenancee.
- **Execution:** [Typo plan](../IMPLEMENTATION_PLAN.md#typo-tasks) 3/3 technical tasks verified. TS-E1 awaits user trial.
- **Blockers:** TS-E1 needs user feedback. Historical E3 final icon and Preferences feedback remain deferred.
- **Repo:** public at https://github.com/Xpycode/SmallDictionary; current work on `feature/answer-first-layout`.
  Trial docs + `scripts/trial/` committed and pushed on the feature branch at user request; no release or merge requested.
- **Current handoff:** [User trial](sessions/2026-12-12.md#resume-return-key)

## Recent
- **2026-12-12:** user accepted [synonyms and origins](plans/2026-12-12-synonyms-origins.md), the brighter footer and configurable Return key.
- **2026-12-12:** verified the combined app, translation timing, keyboard flow and scrolling.
- **2026-12-12:** installed the approved data and checked the lookup modes and credits in Atlas.
- **2026-12-11:** ran the synonyms/origins data trial; user approved both features (+32 MB) and the mode-bar design.
- **2026-12-11:** user accepted single-row footer and approved a future synonyms/etymology data trial; logged only.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Implementation plan](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-12 (WI-E1 accepted, TS-E1 open).*
