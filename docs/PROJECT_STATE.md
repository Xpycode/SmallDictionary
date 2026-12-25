# Project State

## Identity
- **æsh** (SmallDictionary project) is a macOS agent app for offline German↔English word lookup.
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  bundled WikDict translations and supplemental data (~66 MB together).

## Now
- **Phase:** implementation for æsh 1.1. SmallDictionary 1.0.0 remains the public release.
  <!-- Phase changed: 2026-12-17 -->
- **Focus:** Lookup refinements for æsh 1.1. Keep signed 1.1 support links separate. In-app updates remain deferred.
- **Execution:** [Lookup and Settings refinements](plans/2026-12-25-lookup-polish.md) · 10/11. Wave 5 U11 automated and user Debug checklist passed. Signed baseline and extended checks remain before promotion. No Atlas per user.
- **Personal Dictionary:** [Personal Dictionary](plans/2026-12-20-personal-dictionary.md) implemented in Debug. PD3 keyboard/focus and PD4 interactive acceptance are pending. The user is testing by hand.
- **Release:** [Plan 1: support links](plans/2026-12-17-ash-support-links.md) · 4/5 · SL4 verified. Website gate C passed. SL5 packaging passed. Signed interactive acceptance deferred. [Plan 2: Sparkle](plans/2026-12-17-ash-updates.md) deferred. The offline rule stays.
- **Candidate:** [Notarized 1.1.0 build 1102](sessions/2026-12-17.md#resume-after-notarizing-build-1102) includes the support links. The original DMG was located and reverified on December 20.
- **Open issue:** [Launch at Login](TASKS.md#backlog) is disabled on the user’s installed build 1102 in /Applications as well as in the helper. The app disables the control on Service Management’s notFound status. The underlying cause is open.
- **Next:** Complete deferred signed 1102 offline, link and upgrade checks and integrated acceptance for U11. Keep manual bilingual acceptance open. Run `/check ship` before release.
- **Repo:** `fix/ash-shortcut-upgrade`, tracking `origin/fix/ash-shortcut-upgrade`. Integration commit `7a3cacf` includes the app and tests. Screenshots and build products stay local. Not merged to main. App candidate unpublished.
- **Current handoff:** [Resume after integration checkpoint](sessions/2026-12-25.md#resume-after-integration-checkpoint)
- **Settings:** General opens first in Debug. About & Support contains credits and links. User verified both pages. Signed comparison remains open.

## Recent
- **2026-12-25:** Split Settings after adding miss editing, grammar labels, Back and Recents. Updated Help and verified the isolated build with 294 hostless tests.
- **2026-12-21:** User [accepted the lookup layout fix](sessions/2026-12-21.md) while typing “main”.
- **2026-12-20:** Completed the [translation audit](sessions/2026-12-20.md#completed-translation-audit) on build 1102. Added two reviewed pairs to the next-build dictionary and verified both lookup directions.
- **2026-12-17:** Build 1102 passed notarization. The user confirmed the login-item issue on the installed app and provided 14 publication screenshots.
- **2026-12-17:** Added a test that fails if the app ever uses network code. 223 tests pass and the review found no blockers. The helper recorded zero matching network events through Help, returned Haus offline and started no browser.

## Detail
- **Publication screenshots (local only):** [14 original PNGs](../03_Screenshots/). Suggested sequence: [Wörterbuch → dictionary](../03_Screenshots/95782C45-CD5F-40A1-B685-0F3D236A33C3.png), [German synonyms](../03_Screenshots/EAA1DEC1-EEC6-492D-8521-BA30F78F387F.png), [word origin](../03_Screenshots/2E845B65-92C0-41B9-92B2-800A2707BAE2.png).
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Earlier plans](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-25.*
