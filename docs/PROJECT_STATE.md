# Project State

## Identity
- **æsh** (SmallDictionary project) is a macOS agent app for offline German↔English word lookup.
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  bundled WikDict translations and supplemental data (~66 MB together).

## Now
- **Phase:** build — offline lookup. v1.0.0 remains released.
  <!-- Phase changed: 2026-12-11 -->
- **Focus:** User accepted the æsh name and icon (E3). The project, scheme and bundle identifier stay unchanged.
- **Artifact:** `04_Exports/AshBrand/æsh.app`, Debug 1.0 build 1. SynonymRows remains the last accepted desktop build.
- **Next:** Commit the accepted branding and run `/check ship`. Check the upgrade from SmallDictionary to æsh, including saved shortcuts and themes. Settings Tab navigation remains deferred.
- **Execution:** [Typo plan](../IMPLEMENTATION_PLAN.md#typo-tasks) 3/3 technical tasks verified. TS-E1 accepted.
- **Blockers:** [Atlas recovery and cleanup](sessions/2026-12-16.md#branding-review) pending. Release verification remains open.
- **Repo:** [SmallDictionary](https://github.com/Xpycode/SmallDictionary) on main. Accepted Settings and synonym changes are on GitHub. No new release.
- **Current handoff:** [Branding acceptance](sessions/2026-12-16.md#branding-acceptance)

## Recent
- **2026-12-16:** User accepted the shortcut recorder, themes, Restart, Quit, whole-word headings and synonym navigation.
- **2026-12-15:** Shortcut recorder and reset verified in Atlas. 183 hostless tests passed.
- **2026-12-14:** User confirmed two-column navigation. Added four regional labels and aligned both columns. 180 hostless tests passed.
- **2026-12-13:** Book spine in ivory and charcoal. 175 hostless tests passed, both appearances checked in Atlas.
- **2026-12-13:** user accepted spelling suggestions and keyboard flow. LaunchAway integration parked. Keep the launcher focused.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Implementation plan](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-16.*
