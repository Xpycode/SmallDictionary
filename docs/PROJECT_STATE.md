# Project State

## Identity
- **SmallDictionary:** minimal macOS agent app for offline German↔English word lookup;
  Swift 6 / SwiftUI + AppKit; direct notarized distribution (Gumroad/site), like LaunchAway.
- Agent app: no Dock or menu-bar icon. Global hotkey opens a small search panel;
  WikDict CC-BY-SA SQLite data bundled (~47 MB, both directions).

## Now
- **Phase:** released — v1.0.0 notarized DMG built 2026-12-10; all 13 plan tasks complete.
  <!-- Phase changed: 2026-12-10 -->
- **Focus:** UI redesign (user, in progress) and v1.1 scoping: more language pairs
  (user interest; spec lists them as a v1 non-goal — needs a pair picker, bundled pairs,
  Latin-script first). Feature candidates in [TASKS Inbox](TASKS.md#inbox).
- **Artifact:** `04_Exports/SmallDictionary-1.0.0.dmg` (12.8 MB, Notarized Developer ID,
  stapled, Gatekeeper accepted; notary id `54fbb10e…`).
- **Next:** user picks languages / features for v1.1 → `spec` + `make-plan`.
- **Blockers:** none. E3 (final icon) open; a clean placeholder ("ä" tile,
  `scripts/make-icon.swift`) shipped in 1.0.0.
- **Repo:** public at https://github.com/Xpycode/SmallDictionary (created 2026-12-10; before that
  the history existed only on the M1 Max).
- **Current handoff:** [2026-12-11 release resume](sessions/2026-12-11.md#resume-pre-clear-release)

## Recent
- **2026-12-11 (website):** 1.0.0 live on the apps portal — https://apps.lucesumbrarum.com/apps/smalldictionary.html
  (LU-023, free, DMG verified). Screenshots + final icon follow after the redesign; README rewritten.
- **2026-12-10/11 (release):** trial passed; broken placeholder icon caught and redrawn;
  1.0.0 built, notarized and verified; project put on GitHub (it had never been pushed).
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

*Last updated: 2026-12-11 (v1.0.0 released, repo public).*
