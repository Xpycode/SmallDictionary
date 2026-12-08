# Tasks

## Active plan
[IMPLEMENTATION_PLAN.md](../IMPLEMENTATION_PLAN.md) — 13 tasks across 6 waves; 10/13 complete
(waves 1–4, plus 6.1 launcher restyle). Wave 5: 5.1 automated pass green and the user journey
confirmed functional (visual/icon portion pending, folds into the wave-6 trial); 5.2 release
script written, run blocked on E2 (notarytool profile). The plan owns task status and evidence;
backlog entries below are pre-plan mappings, kept for discoverability.

## Backlog (superseded by plan tasks)
All v1 backlog items from the spec are now plan tasks (2.1 data pipeline, 2.2 hotkey,
2.3 panel, 3.1 lookup engine, 3.2 search UI, 3.3 settings/about, 4.1 integration,
4.2 placeholder icon, 5.1 verification, 5.2 release pipeline).

## Inbox
- Candidate features (discussed 2026-12-08, user asked for ideas beyond updates/themes;
  user picks before any wave): selection-lookup hotkey (look up the selected word in the
  frontmost app — top pick, needs Accessibility permission), lookup history in the idle
  bar, per-sense translations from the bundled WikDict `translation` table;
  second tier: favorites with CSV export, App Intents/Shortcuts action, one-edit typo
  fallback ("did you mean"), VoiceOver accessibility pass.
- App icon (02_Design) — decide design later.
- LICENSE file choice for app code (data license is CC-BY-SA regardless) — user decision.
- 2026-12-08 (wave 2, unconfirmed observation): WikDict headword noise — HTML markup
  (`<sup>†</sup>`), wiki remnants (`#Lüderitz (Englisch)`), parenthesized usage hints in
  some headwords. Consider a display-cleanup/filter in the results UI (wave 3.2) if it
  looks bad; ~90 invisible-char cases already fixed by the fold, this is display-only.
