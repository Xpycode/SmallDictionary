# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** build — waves 1–4 and the wave-6 launcher restyle complete; the panel now looks
  and behaves like a launcher (flat search bar, growing Spotlight-style panel, keyboard
  selection). Remaining: user visual acceptance of the restyle, then the release run.
- **Focus:** User trial of the restyled Wave-6 build closes the visual portion of the
  acceptance trial; then one-time notarytool profile setup (E2) unlocks the 5.2 release run.
- **Execution:** [implementation plan](../IMPLEMENTATION_PLAN.md), 10/13 tasks complete with
  evidence (1.1, 2.1–2.3, 3.1–3.3, 4.1–4.2, 6.1); full suite 121/121, clean Debug + Release
  builds; 5.1 automated pass green and the user confirmed the lookup journey works
  (2026-12-08), icon/visual portion still pending; 5.2 `scripts/release.sh` written and
  syntax-checked, run blocked on E2 (Developer ID cert present, notarytool keychain profile
  missing on this Mac). External gates E1 (visual remainder), E2, E3 open.
- **Next:** user trials the restyled panel (flat bar, arrow-key selection, Return copies,
  growing panel); then `xcrun notarytool store-credentials SmallDictionary …` and
  `BUILD_NUMBER=1 scripts/release.sh 1.0.0`.
- **Blockers:** E2 — no notarytool keychain profile on this Mac (one-time per-Mac setup,
  App Store Connect API key from 99-AUTH).
- **Current handoff:** [2026-12-08 Wave 6 resume](sessions/2026-12-08.md#resume-pre-clear-wave-6)
  (latest artifact: `04_Exports/Wave6d-DD/SmallDictionary.app`, PID 40023 — includes
  the Command-A select-all, gear-size, Command-Comma Settings and Command-W close fixes).

## Recent
- **2026-12-08 (wave 6):** Launcher-style restyle per user feedback ("works, but design is
  lame vs LaunchAway"): flat search bar with glyph + quiet gear, Spotlight-style panel that
  grows with results, rounded selection/hover fills, hidden scrollbars, arrow-key
  selection with Return copying the highlighted row's translation. 121/121 tests (15 new,
  one caught a real resize defect), clean Debug + Release builds. Trial feedback then
  fixed: oversized gear, Command-A select-all, Command-Comma settings, Command-W close —
  all self-handled key equivalents (the agent app has no menu bar). Fresh build handed off
  (old instance quit gracefully, new verified running).
- **2026-12-08 (wave 5):** Automated verification green: clean Debug + Release builds, 106/106
  tests, network-API grep 0 matches, binary links no network framework, 20-query latency spot
  check (exact/prefix ≤ 0.36 ms, substring worst 72 ms). `scripts/release.sh` written
  (LaunchAway port, no Sparkle); unsigned spctl rejection captured; E2 open — notarytool
  profile missing on this Mac.
- **2026-12-08 (user trial):** E1 journey on the Wave-5 build confirmed functional by the
  user; design feedback spawned wave 6.
- **2026-12-08 (wave 4):** App graph wired (hotkey → panel → lookup → settings, reset on
  dismiss, Escape, graceful teardown) and placeholder icon — 106/106 tests, AppIcon warning gone.
- **2026-12-08 (waves 1–3, planning, setup):** XcodeGen scaffold, data pipeline (275,549-row
  merged DB), hotkey service, lookup engine (Fold ≡ SQL fold), search UI, settings/about —
  researched via parallel agents, 12-task plan written, spec with acceptance criteria.

## Detail
- [Tasks / Backlog](TASKS.md) · [Decisions](decisions.md) · [Session index](sessions/_index.md)
- [Implementation plan](../IMPLEMENTATION_PLAN.md) · [Spec: Offline word lookup](specs/offline-word-lookup.md)

*Last updated: 2026-12-08 (wave 6).*
