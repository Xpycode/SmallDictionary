# Project State

## Identity
- **æsh** (SmallDictionary project) is a macOS agent app for offline German↔English word lookup.
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  bundled WikDict translations and supplemental data (~66 MB together).

## Now
- **Phase:** shipping. SmallDictionary 1.0.0 remains the public release.
  <!-- Phase changed: 2026-12-16 -->
- **Focus:** Final release review for [æsh](decisions.md#d-0013--publish-as-æsh-and-keep-the-smalldictionary-bundle-identifier-2026-12-16).
- **Artifact:** [Notarized 1.1.0 build 1100](sessions/2026-12-16.md#signed-release-candidate), `04_Exports/æsh-1.1.0.dmg` on M1-Max.
- **Next:** Run `/check ship` before release. Keep Settings Tab navigation deferred.
- **Repo:** Local `fix/ash-shortcut-upgrade`. No merge, push or publication.
- **Current handoff:** [Resume release review](sessions/2026-12-17.md#resume-release-review)

## Recent
- **2026-12-17:** [All five release checks passed](plans/2026-12-17-ash-release-readiness.md#release-verification). Verified both dark themes and restored the helper.
- **2026-12-16:** Fixed shortcut recovery, notarized æsh and tested offline lookup and both upgrade paths.
- **2026-12-16:** Pushed the new æsh name, icon, Settings and lookup marks. The app keeps its existing bundle identifier.
- **2026-12-16:** User accepted the shortcut recorder, themes, Restart, Quit, whole-word headings and synonym navigation.
- **2026-12-15:** Shortcut recorder and reset verified in Atlas. 183 hostless tests passed.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Earlier plans](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-17.*
