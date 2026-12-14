# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  bundled WikDict translations and supplemental data (~66 MB together).

## Now
- **Phase:** build — offline lookup. v1.0.0 remains released.
  <!-- Phase changed: 2026-12-11 -->
- **Focus:** Lookup layout accepted. Settings shortcut recorder next.
- **Artifact:** `04_Exports/Aligned/SmallDictionary.app`, Debug 1.0 build 1. Launched and accepted by the user.
- **Next:** Use the LLM-UsageStatus recorder standard in Settings. Final icon approval remains open before release preparation.
- **Execution:** [Typo plan](../IMPLEMENTATION_PLAN.md#typo-tasks) 3/3 technical tasks verified. TS-E1 accepted.
- **Blockers:** None for spelling. Historical E3 final icon and Preferences feedback remain deferred.
- **Repo:** [SmallDictionary](https://github.com/Xpycode/SmallDictionary) on main. Book spine, navigation and regional labels accepted for this checkpoint. No new release.
- **Current handoff:** [Shortcut recorder](sessions/2026-12-14.md#shortcut-recorder)

## Recent
- **2026-12-14:** User confirmed two-column navigation. Added four regional labels and aligned both columns. 180 hostless tests passed.
- **2026-12-13:** Book spine in ivory and charcoal. 175 hostless tests passed, both appearances checked in Atlas.
- **2026-12-13:** user accepted spelling suggestions and keyboard flow. LaunchAway integration parked. Keep the launcher focused.
- **2026-12-12:** user accepted [synonyms and origins](plans/2026-12-12-synonyms-origins.md), the brighter footer and configurable Return key.
- **2026-12-12:** verified the combined app, translation timing, keyboard flow and scrolling.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Implementation plan](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-14 (WI-E1 and TS-E1 accepted).*
