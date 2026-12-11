# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** implementation — answer-first layout awaiting native validation; v1.0.0 remains released.
  <!-- Phase changed: 2026-12-11 -->
- **Focus:** validate the implemented answer-first layout; languages/features remain in TASKS Inbox.
- **Artifact:** `04_Exports/SmallDictionary-1.0.0.dmg` (12.8 MB, Notarized Developer ID,
  stapled, Gatekeeper accepted; notary id `54fbb10e…`).
- **Next:** resolve helper-only global Option-Space permission, finish Atlas visual checks, then
  fresh-build handoff and user acceptance.
- **Execution:** [Answer-first plan](../IMPLEMENTATION_PLAN.md#answer-first-tasks), 1/3 tasks;
  AF-1 complete; AF-2 implemented with 62 focused tests passing, native verification pending;
  AF-3 blocked on helper summon permission. Native acceptance AF-E1 remains open.
- **Blockers:** Atlas cannot target a windowless agent for its initial summon; one helper-global
  hotkey requested, unanswered. No input sent. Historical final-icon E3 remains open.
- **Repo:** public at https://github.com/Xpycode/SmallDictionary (created 2026-12-10; before that
  the history existed only on the M1 Max).
- **Current handoff:** [Answer-first resume](sessions/2026-12-11.md#resume-answer-first)

## Recent
- **2026-12-11 (answer-first implementation):** individual selection/copy and grouped native layout
  implemented; 62 focused tests and Debug build passed. On-screen validation pending helper summon.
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

*Last updated: 2026-12-11 (answer-first built; native validation pending).*
