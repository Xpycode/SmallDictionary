# Tasks

## Active plan
[IMPLEMENTATION_PLAN.md](../IMPLEMENTATION_PLAN.md) — 13/13 complete; v1.0.0 released 2026-12-10
(notarized DMG). External gate E3 (final icon) open. The plan owns task status and evidence;
backlog entries below are pre-plan mappings, kept for discoverability.

## Backlog (superseded by plan tasks)
All v1 backlog items from the spec are now plan tasks (2.1 data pipeline, 2.2 hotkey,
2.3 panel, 3.1 lookup engine, 3.2 search UI, 3.3 settings/about, 4.1 integration,
4.2 placeholder icon, 5.1 verification, 5.2 release pipeline).

## Inbox
- More language pairs for v1.1 (user interest, 2026-12-10; spec lists them as a v1 non-goal):
  WikDict has de/en ↔ 25 more languages, ~10–25 MB per pair. Needs an active-pair picker,
  bundled pairs (downloads would break zero-network), Latin-script first; Cyrillic/Greek need
  fold rules, CJK a different search. User to pick which languages.
- Candidate features (discussed 2026-12-08, user asked for ideas beyond updates/themes;
  user picks before any wave): selection-lookup hotkey (look up the selected word in the
  frontmost app — top pick, needs Accessibility permission), lookup history in the idle
  bar, per-sense translations from the bundled WikDict `translation` table;
  second tier: favorites with CSV export, App Intents/Shortcuts action, one-edit typo
  fallback ("did you mean"), VoiceOver accessibility pass.
- MousePlus integration (2026-12-11): user tried having MousePlus start/trigger the installed
  1.0.0. It didn't work, and MousePlus apparently can't register Option-Space (the D-0005
  default). Rethink on either side: e.g. a URL scheme / `open -a` entry point or App Intent to
  open the panel without the hotkey, or a different default/secondary shortcut — or a fix in MousePlus.
- App icon (02_Design) — decide design later (E3). 1.0.0 ships the script-drawn placeholder
  (`scripts/make-icon.swift`).
- LICENSE file choice for app code (data license is CC-BY-SA regardless) — user decision;
  more pressing since the repo went public 2026-12-10 (D-0007).
- 2026-12-08 (wave 2, unconfirmed observation): WikDict headword noise — HTML markup
  (`<sup>†</sup>`), wiki remnants (`#Lüderitz (Englisch)`), parenthesized usage hints in
  some headwords. Consider a display-cleanup/filter in the results UI (wave 3.2) if it
  looks bad; ~90 invisible-char cases already fixed by the fold, this is display-only.
