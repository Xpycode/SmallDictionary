# Tasks

## Active plan

[Lookup and Settings refinements](plans/2026-12-25-lookup-polish.md) · Wave 5 automated and user Debug checklist passed. Signed and extended checks remain open. Keep the candidate isolated through integration.

## Separate release work

[Plan 1: feedback, tip and release-notes links](plans/2026-12-17-ash-support-links.md) · 4/5. SL1–SL4 are complete. Website verification and build 1102 packaging passed. SL5 signed acceptance remains open. [Plan 2: Sparkle updates](plans/2026-12-17-ash-updates.md)
is deferred until Plan 1 is integrated, the network exception is approved and LaunchAway passes its signed update test.

## Completed plans

[Usability follow-ups](plans/2026-12-17-ash-follow-ups.md) · 7/7 verified in Debug on December 17.

Completed plan · [æsh release readiness](plans/2026-12-17-ash-release-readiness.md#release-verification)

## Branding

- [x] The user accepted [æsh and the final icon](sessions/2026-12-16.md#branding-acceptance) on December 16 (E3). Version 1.0.0 shipped as SmallDictionary with the ä placeholder.

## Synonym navigation

- [x] Up Arrow and Down Arrow move by displayed row. Left Arrow and Right Arrow move by word in reading order. [Validation](sessions/2026-12-16.md#synonym-navigation). User accepted on December 16.

## Two-column navigation

- [x] Original words on the left are selectable. Press Up Arrow or Down Arrow or click a result to begin browsing. Use plain Left Arrow and Right Arrow to switch columns, with Up Arrow and Down Arrow moving within the selected column. By default Return looks up the selection and Command-Return copies it and closes. Respect the existing Return key preference. [User feedback](sessions/2026-12-14.md#resume)

## Regional labels

- [x] Verified the Austrian form Krankenkassa and put Krankenkasse first for health maintenance organization. [Scope and checks](sessions/2026-12-14.md#regional-labels)

## Accepted typo suggestions
[Offline typo suggestions](../IMPLEMENTATION_PLAN.md#typo-tasks) — 3/3 technical tasks complete.
TS-3 performance/native validation passed; user accepted suggestion placement and keyboard flow on 2026-12-13 (TS-E1).
[Spelling design](specs/offline-typo-suggestions.md) behavior/placement approved (UF-E2).
Prior UI follow-up: 5/5 validated and accepted; UF-E1/AF-E1 complete.

## Accepted synonyms and origins

[Archived plan and validation](plans/2026-12-12-synonyms-origins.md#word-info-tasks) — 7/7 verified.
WI-E1 passed on 2026-12-12. Return looks up a selection and Command-Return copies and closes.
Change Return key in Settings to restore the previous mapping.

## Historical offline synonyms and etymology data trial

Historical request, superseded by D-0010 and the active plan. User approved a combined data-quality trial on 2026-12-11, then explicitly requested logging only
for now. No downloads, prototype, data conversion or feature implementation started.

- Evaluate **OpenThesaurus** for German synonyms and **Open English WordNet** for English synonyms.
  Preserve meaning groups; evaluate opposites only where the source explicitly supplies them.
- Evaluate **Wiktionary via Kaikki/Wiktextract** for English/German etymology. Begin with the source's
  readable explanation, keep separate origins and uncertainty, and defer word-history trees.
- Sample everyday English and German words, including ambiguous words, compounds, inflected forms,
  missing entries and uncertain origins. Report usefulness, coverage on the named sample, extraction
  defects, source attribution/licence requirements and measured size of a filtered offline database.
- Distinguish the language of the word from the language of its explanation. English Wiktionary can
  explain German words in English; assess German-edition extraction before promising German explanations.
- Preserve fully offline runtime. Any downloads/conversion belong to development/build time, and
  source datasets remain gitignored. No change to the existing translation database for the trial.
- Return a concrete source recommendation and sample results before designing or implementing the UI.
  **Translations / Synonyms / Origins** is the proposed direction, not a finalized control layout.

Sources checked during discussion:
- https://www.openthesaurus.de/about/download — German synonym data, CC BY-SA 4.0 or LGPL.
- https://en-word.net/ and https://github.com/globalwordnet/english-wordnet — English synsets, CC BY 4.0.
- https://kaikki.org/ and https://kaikki.org/dewiktionary/rawdata.html — downloadable Wiktionary extracts.
- https://github.com/tatuylonen/wiktextract#etymologies — readable etymology extraction fields.
- https://kaikki.org/dewiktionary/index.html — inherited Wiktionary licensing; verify exact snapshot notices.

**Trial completed 2026-12-11** — [findings](trials/synonyms-origins-findings.md). User approved both features and
German origins explained in English (D-0010). Next: UI proposal, then build-time data script. Runbook: [trials/synonyms-origins-trial.md](trials/synonyms-origins-trial.md).
See [trial handoff](sessions/2026-12-11.md#resume-synonyms-and-origins-data-trial).

## Historical centered shortcut footer — original mapping

Selected translations now show one centered horizontal row: **Return** Copy **selected word**
and close; **Command-Return** Look up **selected word**. Suggestions retain Return alone.
Written key names, keyboard actions and no-selection behavior are preserved. Footer height follows
wrapped content (bounded); horizontal scrolling keeps the single row readable on unusually narrow screens. Debug build, 7 headless geometry
tests and Atlas checks passed, including a 280-point dark long-word fixture and production lookup/copy.
Fresh artifact and evidence: `04_Exports/CenteredFooter/SingleRow/`. User accepted the single-row footer (“wonderful”);
Settings multi-Space recheck and TS-E1 remain separate. See the latest session handoff below.

## Latest feedback (2026-12-11)

User approved Command-Return to look up the selected translation or suggestion, keeping the panel
open without copying. Implemented and validated with 50 headless tests and Atlas; ordinary Return
retains its existing action. This is separate from the deferred auto-paste proposal below.

User says the previous changes work. UF-5 now supersedes copy icons with icon-free selection,
Return copy-and-close, dismissal on app switching, and a bold translation in the footer.
Command-Return pasting was discussed and explicitly deferred: keep copy-and-close for now.
User passed the final native trial. No typo feature or auto-paste implementation.

## Next-session UI follow-up (2026-12-11 user feedback)

User called the native answer-first layout “better”; requested logging only now and continuation
next session. These four items are mapped to UF-1 (icons/keycap), UF-2 (spelling investigation), and UF-3
(retained search/Escape), with UF-4 verification. These follow-ups have their own status/evidence in the selected plan, separate from the AF count.

- Replace visible Copy text with a copy icon; retain accessible action names, discoverable tooltip
  and clear copied confirmation. Apply to exact and related translations.
- Consider offline misspelling support: `maintenancee` currently gives no matches; expected intended
  word is `maintenance`. Decide a bounded suggestion/fallback behavior, ranking and latency before
  implementation; do not silently alter the query. Promotes the earlier typo-fallback candidate.
- Remember the last query/results when closing and reopening the panel. Proposed Escape behavior:
  nonempty search → first Escape clears it while keeping panel open/focused; empty search → next
  Escape closes. Record as requested direction; persistence across app restart and retention of
  selection/scroll position were not specified. Avoid confusing this with a searchable history list.
- Center the bottom Return action hint; use a subtle slightly darker rectangular keycap behind
  Return. Keep the written key name; do not mimic the distinctive physical Enter-key outline.

Next pickup: [Synonyms and origins data trial](sessions/2026-12-11.md#resume-synonyms-and-origins-data-trial).

## Book spine review

The approved 608 × 68 pt design is implemented in both appearances. The user liked the prototype and requested two-column navigation. [Verification](sessions/2026-12-13.md#book-spine)

## Backlog

### Personal Dictionary

[Implemented in Debug](plans/2026-12-20-personal-dictionary.md). Helper verification of the editor and upgrade flow remains open.

### Offline translation audit

- [ ] Review the missing German contraction `übers` (über das) for the next data audit. The [December 25 check](sessions/2026-12-25.md#progress) found no exact entry. Verify context and translation before adding anything.

- [x] Compared both directions of the bundled German–English dictionary offline. [Counts, reviewed examples and Havarie context check](sessions/2026-12-20.md#completed-translation-audit).

### v1.1 follow-ups from the [ship audit](sessions/2026-12-16.md#ship-audit)

All six [usability fixes](plans/2026-12-17-ash-follow-ups.md) passed integrated checks.

**Polish**

- The v1.1 feedback and support links moved to [SL1 and SL3](plans/2026-12-17-ash-support-links.md).
- [ ] [v1.1] Investigate [Launch at Login on signed build 1101](sessions/2026-12-17.md#build-1101).
  The user reproduced the disabled control on installed build 1102. The running executable was confirmed at `/Applications/æsh.app/Contents/MacOS/æsh`. [Local review build](sessions/2026-12-25.md#login-and-lookup-review) passed user-operated registration and removal from a missing record. The Debug item is off. Verify a fresh signed build in an authorized isolated account. Check for duplicate registrations, first enable, approval, disable and the resulting app path. Leave the user’s login items unchanged.
- [ ] [v1.1] Write release notes covering the rename and new features.
- [ ] [v1.1] Refresh screenshots for the accepted æsh design.

### Other projects

- 2026-12-12 · LaunchAway follow-up remains open. Aloft has Restart and Quit, and no matching controls were found in LaunchAway. [SmallDictionary implementation and verification](sessions/2026-12-16.md#restart-and-quit) completed and accepted on December 16.

### Completed follow-up

- [x] Shorten long English synonym headings at word boundaries. [Verified with bank](sessions/2026-12-16.md#synonym-headings) against the [original report](trials/wordinfo-validation.md).

### Historical backlog (superseded by plan tasks)
All v1 backlog items from the spec are now plan tasks (2.1 data pipeline, 2.2 hotkey,
2.3 panel, 3.1 lookup engine, 3.2 search UI, 3.3 settings/about, 4.1 integration,
4.2 placeholder icon, 5.1 verification, 5.2 release pipeline).

- [x] **Align shortcut recording (2026-12-12).** [Verified 2026-12-15](sessions/2026-12-15.md#shortcut-recorder). [User accepted 2026-12-16](sessions/2026-12-16.md#progress). Keep click-to-record. Replace the monospaced lookup button with the centered field and move reset alongside it. Verify reset restores Option-Space. See the [LLM-UsageStatus recorder standard](</Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS/33_app-minimums.md#macos-shortcut-recorder>).

## Inbox
- **Settings Tab navigation (2026-12-16, log only for later).** The first Tab focuses the shortcut recorder. Further Tab presses leave focus there instead of advancing to the next control. [User report](sessions/2026-12-16.md#theme-acceptance). Not independently reproduced.
- Preferences follow-up (2026-12-11, user requested **log only for later**):
  - Command-Comma clarification: Settings opened behind other windows and stayed inactive.
    Targeted correction implemented after user report: dismiss panel before showing/activating Settings,
    move Settings to active Space. Atlas reproduced inactive state and verified active/front fix;
    exact user Spaces scenario awaits recheck. Remaining Preferences features stay deferred.
  - Show the installed dictionary/language pair and its source in Preferences.
  - Offer user-selected interface language: English or German initially. This changes app UI
    language, independently of dictionary lookup direction; no localization work started.
  - Explore optional user-downloaded dictionaries. Current source is WikDict's Wiktionary-derived
    `sqlite/2/de-en.sqlite3` and `sqlite/2/en-de.sqlite3`, merged at build time. Data is CC BY-SA 4.0.
    User prefers browser-guided downloads via a direct link, then easy local import (drag-and-drop
    or file chooser). Preserve no in-app network calls and offline lookup. Direct links may break:
    provide a provider download-page fallback and clear manual-import guidance. Plan supported formats,
    language-pair validation and attribution/share-alike. Implementation remains deferred.
    Related to the existing additional-language-pairs item below; not part of TS-1–TS-3.
  - Settings organization: user raised tabs/categories as these features grow. Proposed categories
    for later review: General (interface language/hotkey), Dictionaries (installed packs, browser
    download links/import), Results (enabled target languages/order), About (version/attribution).
    Exact navigation and placement are not yet approved or implemented.
- Multilingual results (2026-12-11, log only for later): optionally show translations in more
  than one target language together, with Preferences for enabled result languages and their
  display/priority order. Separate from interface language. Requires appropriate installed
  dictionaries; exact grouping, ranking and selection/copy behavior need later design. No work started.
- More language pairs for v1.1 (user interest, 2026-12-10; spec lists them as a v1 non-goal):
  WikDict has de/en ↔ 25 more languages, ~10–25 MB per pair. Needs an active-pair picker,
  bundled pairs (downloads would break zero-network), Latin-script first; Cyrillic/Greek need
  fold rules, CJK a different search. User to pick which languages.
- Candidate features (discussed 2026-12-08, user asked for ideas beyond updates/themes;
  user picks before any wave): selection-lookup hotkey (look up the selected word in the
  frontmost app — top pick, needs Accessibility permission), lookup history in the idle
  bar, per-sense translations from the bundled WikDict `translation` table;
  second tier: favorites with CSV export, App Intents/Shortcuts action, VoiceOver accessibility pass.
  Command-Return paste to the previous app deferred by user on 2026-12-11; keep copy-and-close.
  One-edit typo fallback ("did you mean") promoted to the next-session follow-up above.
- MousePlus integration (2026-12-11): user tried having MousePlus start/trigger the installed
  1.0.0. It didn't work, and MousePlus apparently can't register Option-Space (the D-0005
  default). Rethink on either side: e.g. a URL scheme / `open -a` entry point or App Intent to
  open the panel without the hotkey, or a different default/secondary shortcut — or a fix in MousePlus.
- LICENSE file choice for app code (data license is CC-BY-SA regardless) — user decision;
  more pressing since the repo went public 2026-12-10 (D-0007).
- 2026-12-08 (wave 2, unconfirmed observation): WikDict headword noise — HTML markup
  (`<sup>†</sup>`), wiki remnants (`#Lüderitz (Englisch)`), parenthesized usage hints in
  some headwords. Consider a display-cleanup/filter in the results UI (wave 3.2) if it
  looks bad; ~90 invisible-char cases already fixed by the fold, this is display-only.

- [Count Clock Wise settings proposal](../../_AppsInGeneral/patterns/settings-adoption-briefs.md#smalldictionary--æsh) (2026-12-18, mapped to [U10](plans/2026-12-25-lookup-polish.md)). Compare General and About & Support. Keep the lookup shortcut immediately visible and the dictionary credits and support actions easy to find.
