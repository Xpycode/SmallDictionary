# Project State

## Identity
- **æsh** (SmallDictionary project) is a macOS agent app for offline German↔English word lookup.
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  bundled WikDict translations and supplemental data (~66 MB together).

## Now
- **Phase:** planning for æsh 1.1. SmallDictionary 1.0.0 remains the public release.
  <!-- Phase changed: 2026-12-17 -->
- **Focus:** æsh 1.1 adds browser-only feedback, tip and release-notes links ([spec](specs/updates-feedback-tips.md)). In-app updates are deferred.
- **Execution:** [Plan 1: support links](plans/2026-12-17-ash-support-links.md) · 0/5 · Wave 1 SL1–SL2 ready once requested. [Plan 2: Sparkle](plans/2026-12-17-ash-updates.md) deferred until its entry conditions. The offline rule stays.
- **Candidate:** [Notarized 1.1.0 build 1101](sessions/2026-12-17.md#build-1101) includes the Help fix. No updater yet. Build 1100 is preserved.
- **Open issue:** [Launch at Login](TASKS.md#backlog) remains disabled on the signed helper installation. Cause unknown.
- **Next:** `/execute` Plan 1 Wave 1. Decide [gate A1](plans/2026-12-17-ash-support-links.md#external-checks) (label, placement) before SL3. Run `/check ship` before release.
- **Repo:** `fix/ash-shortcut-upgrade` pushed to origin. Not merged to main. No publication.
- **Current handoff:** [Plan review and split](sessions/2026-12-17.md#plan-review-and-split)

## Recent
- **2026-12-17:** [Build 1101](sessions/2026-12-17.md#build-1101) passed packaging checks. The login warning persisted in the helper. Planned updates, feedback and tips.
- **2026-12-17:** [All seven usability tasks passed](plans/2026-12-17-ash-follow-ups.md). Verified Welcome, offline Help and simulated Launch at Login in Atlas.
- **2026-12-17:** Ship audit passed for build 1100. Verified clearer database errors and About build number in Debug and updated the build guide.
- **2026-12-17:** [All five release checks passed](plans/2026-12-17-ash-release-readiness.md#release-verification). Verified both dark themes and restored the helper.
- **2026-12-16:** Fixed shortcut recovery, notarized æsh and tested offline lookup and both upgrade paths.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Earlier plans](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-17.*
