# Project State

## Identity
- **æsh** (SmallDictionary project) is a macOS agent app for offline German↔English word lookup.
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  bundled WikDict translations and supplemental data (~66 MB together).

## Now
- **Phase:** implementation for æsh 1.1. SmallDictionary 1.0.0 remains the public release.
  <!-- Phase changed: 2026-12-17 -->
- **Focus:** æsh 1.1 adds browser-only feedback, tip and release-notes links ([spec](specs/updates-feedback-tips.md)). In-app updates are deferred.
- **Execution:** [Plan 1: support links](plans/2026-12-17-ash-support-links.md) · 3/5 · SL1–SL3 done; Settings has the three browser buttons. SL4 (offline proof, review) ready. [Plan 2: Sparkle](plans/2026-12-17-ash-updates.md) deferred. The offline rule stays.
- **Candidate:** [Notarized 1.1.0 build 1101](sessions/2026-12-17.md#build-1101) includes the Help fix. No updater yet. Build 1100 is preserved.
- **Open issue:** [Launch at Login](TASKS.md#backlog) remains disabled on the signed helper installation. Cause unknown.
- **Next:** `/execute` SL4. Gates C (website) and D (signing) block SL5. Run `/check ship` before release.
- **Repo:** `fix/ash-shortcut-upgrade`, 5 commits not yet pushed. Not merged to main. No publication.
- **Current handoff:** [Resume after SL3](sessions/2026-12-17.md#resume-after-sl3)

## Recent
- **2026-12-17:** Added Send Feedback, Leave a Tip and Release Notes buttons to Settings (Plan 1, 3/5). Checked all three in Atlas in light and dark.
- **2026-12-17:** [Build 1101](sessions/2026-12-17.md#build-1101) passed packaging checks. The login warning persisted in the helper. Planned updates, feedback and tips.
- **2026-12-17:** [All seven usability tasks passed](plans/2026-12-17-ash-follow-ups.md). Verified Welcome, offline Help and simulated Launch at Login in Atlas.
- **2026-12-17:** Ship audit passed for build 1100. Verified clearer database errors and About build number in Debug and updated the build guide.
- **2026-12-17:** [All five release checks passed](plans/2026-12-17-ash-release-readiness.md#release-verification). Verified both dark themes and restored the helper.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Earlier plans](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-17.*
