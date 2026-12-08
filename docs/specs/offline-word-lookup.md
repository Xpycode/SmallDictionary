# Offline German↔English Word Lookup — Specification

**Status:** Approved
**Created:** 2026-12-08
**Last Updated:** 2026-12-08

---

## Problem Statement

### What problem does this solve?
A small, fast, offline German↔English word-translation utility, published like LaunchAway
(direct signed distribution via Gumroad/site). Smallest worthwhile outcome: press a global
hotkey, type a German or English word, instantly see translations — with no network needed.

### Who has this problem?
Anyone (primarily the developer's audience of small Mac utilities) who reads/writes German
or English and wants a zero-friction word lookup without a browser, a dictionary tab, or an
internet connection.

### How do they solve it today?
Browser tabs to online dictionaries (slow, needs network, breaks focus), macOS
Dictionary.app (needs manually installed translation dictionaries; heavy window), or
 Spotlight/Look Up (English definitions only on default installs). Frequency: many times a
day when reading or writing in the other language.

New-commitment assessment (2026-12-08):

- Choice and why now: **Build now, publish.** User explicitly chose a new small app for
  publishing; existing apps (e.g. dict.cc web, Duden) are either online, license-restricted
  or heavyweight. Free WikDict data makes an offline app feasible at small effort.
- Investment and trade-off: A LaunchAway-scale utility (days, not weeks). LaunchAway
  acceptance/update work gets less attention while this is in flight — intentional.
- Reconsider when: bundled data proves inadequate for daily lookups (critical assumption
  below), scope expands beyond the lookup panel (e.g. full-text translation, learning
  features), or maintenance cost exceeds a small published utility's return.

---

## Proposed Solution

### One-Liner
A LaunchAway-style agent app (no Dock icon, global hotkey, small floating panel) that
instantly translates typed German or English words offline from a bundled WikDict database.

### Key Capabilities
1. **Global hotkey panel** — agent app (LSUIElement), hotkey opens a small search panel;
   typing shows results as you type; Escape/hotkey hides it; app stays resident.
2. **Bidirectional lookup without mode switching** — the query language is auto-detected:
   German input shows English translations, English input shows German translations.
3. **Fast ranked results** — exact match first, then prefix matches, then substring matches,
   ordered by WikDict importance/score; lookups feel instant (target < 50 ms after keystroke).
4. **Fully offline** — the SQLite database ships in the app bundle; zero network calls.
5. **Publishable** — CC-BY-SA attribution for WikDict data in the About UI, hardened runtime,
   Developer ID signed + notarized DMG export like LaunchAway.

### User Flow
1. Source/input: user is reading/writing text anywhere on the Mac.
2. User action: presses the configured global hotkey, types a word (German or English),
   optionally copies a result.
3. Destination/output: translations appear live in the small panel.
4. Observable outcome: correct translations for e.g. "Haus" → "house, home, household" and
   "house" → "Haus, beherbergen"; panel hides on Escape; works with Wi-Fi off.

### Usefulness or Feasibility Check
- Uncertainty: **Critical benefit assumption** — bundled WikDict data covers everyday
  vocabulary well enough for daily use (benefit), and both directions are queryable fast
  from SQLite (technical).
- Smallest check (technical — done 2026-12-08, see docs/sessions/2026-12-08.md):
  - `de-en.sqlite3` (26 MB, 170,906 rows, de.wiktionary-derived): "Haus" →
    "house | home | household | family | shell | bod" ✔
  - `en-de.sqlite3` (21 MB, 166,139 rows, en.wiktionary-derived): "house" →
    "Haus | beherbergen | Kammer | unterbringen | Mutter, Vater, Kind" ✔
  - Prefix search over `simple_translation` works ("hau%" → 414 rows). ✔
- Observable result: schema `translation(lexentry, sense_num, sense, written_rep, trans_list,
  score, is_good, importance)` + `simple_translation(written_rep, trans_list, max_score,
  rel_importance)` is directly usable; one DB per direction (headwords of the source
  language) so both databases are bundled, or a merged reverse index is built at import time.
- Benefit check (pending): use the app daily for a few days; if common words (everyday
  verbs, compounds, colloquial terms) are frequently missing, reconsider data source.
- Stop/replan: coverage inadequate for daily use → try WikDict "recommended" TEI variant or
  FreeDict addition; both still offline. Scope expansion (sentences, learning mode) → park
  or new spec.

---

## Acceptance Criteria

> Given/When/Then; see 56_acceptance-criteria.md.

### Core Functionality
- [ ] Given the app is running with no Dock or menu-bar icon, when the user presses the
      configured global hotkey, then a small search panel appears with keyboard focus in the
      search field.
- [ ] Given the panel is open, when the user types a German word (e.g. "Haus"), then English
      translations appear as they type, exact match first.
- [ ] Given the panel is open, when the user types an English word (e.g. "house"), then
      German translations appear as they type, without any mode toggle.
- [ ] Given a query with no exact match, when results are shown, then prefix and substring
      matches of headwords are listed (fallback), or a clear "no translations found" message
      when nothing matches.
- [ ] Given the panel is open, when the user presses Escape or the hotkey again, then the
      panel hides; the app keeps running and the hotkey still works afterwards.
- [ ] Given the Mac has no network connection, when the user performs any lookup, then the
      lookup works identically (verified: no network APIs are used at all).
- [ ] Given a result is selected, when the user presses Command-C (or copy shortcut), then
      the translation is copied to the pasteboard and the panel gives subtle confirmation.

### Edge Cases
- [ ] Given input with umlauts ("Häuser", "Straße"), when queried, then results match
      case-insensitively; typing "strasse"/"strase" still finds "Straße" via transliteration
      folding (ae→ä, oe→ö, ue→ü, ss→ß where unambiguous).
- [ ] Given a multi-word phrase present in the database, when typed, then it is found
      (whitespace-aware matching).
- [ ] Given very short input (1–2 characters), when results would be huge, then results are
      capped (e.g. 50 rows) and remain responsive.
- [ ] Given repeated rapid keystrokes, when queries fire, then stale results are cancelled
      and the UI never shows results for an older query string.

### Error States
- [ ] Given the bundled database is missing or unreadable, when the app launches, then a
      clear error explains the problem (rather than a silent empty panel).
- [ ] Given an empty query, when the panel updates, then a friendly empty-state prompt is
      shown, no spinner or error.

### Publishing / Release
- [ ] Given a release build, when exported, then the DMG is Developer ID signed, notarized,
      and passes `spctl -a -t exec` and `stapler validate`.
- [ ] Given the About UI, when opened, then WikDict/Wiktionary is credited under
      CC-BY-SA 4.0 with a link to the license.
- [ ] Given the default global hotkey, when LaunchAway's Option-Command-Space is registered
      simultaneously, then there is no hotkey conflict (different default; user-configurable).

---

## Technical Considerations

### Dependencies
- **Data:** WikDict SQLite snapshots from
  `https://download.wikdict.com/dictionaries/sqlite/2/de-en.sqlite3` (26 MB) and
  `.../en-de.sqlite3` (21 MB), CC-BY-SA 4.0. Downloaded by a script into the app resources
  at build time (gitignored; snapshot of 2026-11-25 verified).
- **Frameworks:** SwiftUI + AppKit (NSPanel/NSStatusItem not needed — agent app), SQLite3
  (system library), Carbon RegisterEventHotKey or a modern hotkey approach as used by
  LaunchAway.

### Architecture Notes
- MVVM with Actors per house style: `DictionaryStore` (actor over SQLite) →
  `LookupViewModel` (@MainActor, @Observable) → panel `Views/`.
- Launch patterns copied from LaunchAway: agent app (LSUIElement), global hotkey, floating
  panel, direct notarized distribution, Sparkle later if wanted.
- Bundle ID: `com.lucesumbrarum.SmallDictionary`; team `FDMSRXXN73`; Swift 6.0;
  hardened runtime enabled.
- Query strategy (initial): exact + prefix on `simple_translation.written_rep` of both DBs;
  rank by `max_score`/`rel_importance`; exact-match headword pinned on top.

### Performance
- Both databases ~47 MB total bundled; resident lookup target < 50 ms per keystroke;
  debounced (e.g. 50 ms) with task cancellation for stale queries.
- SQLite indexes: add `COLLATE NOCASE` index on `written_rep` at import time if measured
  queries need it.

### Security
- No network access, no personal data, no persistence beyond window position/hotkey
  settings (UserDefaults). Sandboxing not required for direct distribution (match LaunchAway).

---

## Out of Scope
- Sentence or full-text translation.
- Pronunciation/audio, images, example sentences beyond what WikDict rows contain.
- Learning features (flashcards, history, favorites) — later ideas, separate spec.
- Language pairs other than German↔English.
- iOS version, App Store distribution, sandboxed variant.
- Sparkle auto-update (can be added post-v1 like LaunchAway).

---

## Open Questions

| Question | Status | Answer |
|----------|--------|--------|
| Default global hotkey | Resolved | **Option-Space**, user-assignable via recorder UI. Option-Space is free of default system conflicts (Spotlight = Cmd-Space, input-source switching = Ctrl-Space). Valid for non-sandboxed apps on macOS 15. |
| Minimum deployment target | Resolved | **macOS 15.0** (user choice 2026-12-08). |
| Bundle both DBs or merge | Resolved | **One merged 24.5 MB DB** (275,549 rows, `lookup` table with precomputed `fold` column). See IMPLEMENTATION_PLAN.md and D-0006; verified live with timings. |
| Result presentation | Resolved | Flat list, one row per headword with translations inline; direction shown via lang label. Exact match pinned first. |

Hotkey validation note (from LaunchAway port + research 2026-12-08): LaunchAway's
`HotKeyService.isValid` requires Cmd/Ctrl because that restriction applies to sandboxed
apps on macOS 15+; SmallDictionary is non-sandboxed, so option-only bindings register
fine — relax the validation, keep status-error surfacing and fallback-to-default.

---

## Related
- Decisions: docs/decisions.md (D-0001–D-0004)
- Feasibility session: docs/sessions/2026-12-08.md
