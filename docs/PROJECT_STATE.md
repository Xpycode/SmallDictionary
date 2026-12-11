# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** implementation — answer-first layout awaiting user acceptance; v1.0.0 remains released.
  <!-- Phase changed: 2026-12-11 -->
- **Focus:** user trial of the validated answer-first layout; languages/features remain in TASKS Inbox.
- **Artifact:** `04_Exports/SmallDictionary-1.0.0.dmg` (12.8 MB, Notarized Developer ID,
  stapled, Gatekeeper accepted; notary id `54fbb10e…`).
- **Next:** user tries the fresh running panel and confirms AF-E1; then close/archive the layout plan.
- **Execution:** [Answer-first plan](../IMPLEMENTATION_PLAN.md#answer-first-tasks), 3/3 tasks;
  62 focused tests, build and Atlas checks passed. Fresh app handed off. AF-E1 user acceptance open.
- **Blockers:** no implementation blockers; user acceptance AF-E1 and historical final-icon E3 open.
- **Repo:** public at https://github.com/Xpycode/SmallDictionary (created 2026-12-10; before that
  the history existed only on the M1 Max).
- **Current handoff:** [Answer-first trial](sessions/2026-12-11.md#resume-answer-first-trial)

## Recent
- **2026-12-11 (answer-first implementation):** individual selection/copy and grouped native layout
  verified in Atlas light/dark, copy/focus/scroll checks passed; accessibility names fixed; fresh build running.
- **2026-12-11 (answer-first planning):** user approved layout 2 and its browser preview; recorded
  [requirements](specs/answer-first-layout.md) and serial AF-1–AF-3 plan. No app source changes,
  builds or tests in planning. “Krankenkassa” flagged separately for data review. Existing other-session
  handoff and release/icon gates preserved.
- **2026-12-11 (redesign):** 1.0.0 installed in Applications; result rows redesigned (word left,
  bigger translations right); a macOS AutoFill pop-up flashing on first summon switched off.
- **2026-12-11 (website):** 1.0.0 live on the apps portal — https://apps.lucesumbrarum.com/apps/smalldictionary.html
  (LU-023, free, DMG verified). Screenshots + final icon follow after the redesign; README rewritten.
- **2026-12-10/11 (release):** trial passed; broken placeholder icon caught and redrawn;
  1.0.0 built, notarized and verified; project put on GitHub (it had never been pushed).

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Implementation plan](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-11 (answer-first validated and handed off; user trial pending).*
