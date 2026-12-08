# Tasks

## Active plan
[IMPLEMENTATION_PLAN.md](../IMPLEMENTATION_PLAN.md) — 12 tasks across 5 waves; 9/12 complete
(waves 1–4), wave 5 in progress: 5.1 automated verification done, manual trial (= E1) pending;
5.2 release script written, run blocked on E2 (notarytool profile) + the 5.1 trial. The plan
owns task status and evidence; backlog entries below are pre-plan mappings, kept for
discoverability.

## Backlog (superseded by plan tasks)
All v1 backlog items from the spec are now plan tasks (2.1 data pipeline, 2.2 hotkey,
2.3 panel, 3.1 lookup engine, 3.2 search UI, 3.3 settings/about, 4.1 integration,
4.2 placeholder icon, 5.1 verification, 5.2 release pipeline).

## Inbox
- App icon (02_Design) — decide design later.
- LICENSE file choice for app code (data license is CC-BY-SA regardless) — user decision.
- 2026-12-08 (wave 2, unconfirmed observation): WikDict headword noise — HTML markup
  (`<sup>†</sup>`), wiki remnants (`#Lüderitz (Englisch)`), parenthesized usage hints in
  some headwords. Consider a display-cleanup/filter in the results UI (wave 3.2) if it
  looks bad; ~90 invisible-char cases already fixed by the fold, this is display-only.
