# Decisions

## D-0001 — Build a new small app; publish it (2026-12-08)
**Context:** New-project assessment. User wants a small macOS app like LaunchAway for
offline German↔English word lookup.
**Decision:** Build now with publishing intent (Gumroad/site, direct notarized
distribution). No existing app fits (online dictionaries need network; macOS Dictionary.app
needs manually installed translation dictionaries).
**Revisit when:** bundled data proves inadequate for daily lookups, or scope expands beyond
the lookup panel.

## D-0002 — WikDict SQLite as offline data source (2026-12-08)
**Context:** Needed free, redistributable, offline German↔English data. Options: WikDict
(Wiktionary-derived, CC-BY-SA 4.0), FreeDict deu-eng (GPL, ~46k headwords), system
DictionaryServices (depends on user-installed dictionaries).
**Decision:** WikDict SQLite snapshots, one per direction:
`https://download.wikdict.com/dictionaries/sqlite/2/de-en.sqlite3` (26 MB, 170,906 rows)
and `.../en-de.sqlite3` (21 MB, 166,139 rows). Verified live on 2026-12-08 — both answer
everyday words ("Haus" → house/home/household; "house" → Haus/beherbergen). License
CC-BY-SA 4.0 satisfies publishing with attribution.
**Consequences:** Attribution required in About UI; databases are build-time downloads,
gitignored, not committed. Snapshot 2026-11-25.
**Revisit when:** coverage is inadequate → WikDict "recommended" TEI variant or FreeDict
addition.

## D-0003 — LaunchAway-style agent app with global hotkey (2026-12-08)
**Context:** UX model choice.
**Decision:** Agent app (LSUIElement, no Dock/menu-bar icon), global hotkey opens a small
floating search panel, results as you type, Escape hides; app stays resident. Copy LaunchAway
patterns: SwiftUI + AppKit, Swift 6, hardened runtime, direct notarized distribution.
**Consequence:** Default hotkey must not collide with LaunchAway (Option-Command-Space) or
the system look-up hotkey (Command-Control-D) — exact default is an open spec question.

## D-0004 — Both lookup directions from two one-directional databases (2026-12-08)
**Context:** Each WikDict DB holds headwords of one source language (`de-en`: German
headwords → English translations; `en-de`: English headwords → German translations). A
reverse lookup through `trans_list` would be slow and lossy.
**Decision:** Support both directions by merging both databases into one 24.5 MB `lookup`
table (275,549 rows) with a precomputed ASCII-folded `fold` column for case/umlaut
insensitive search; one DB, one query path, one bundled file. No sense table, no FTS5 in v1
(early-exit LIKE stays under the 50 ms budget). Verified with measured timings
(0.14 ms exact, 0.04 ms prefix range). Fold = lowercase + diacritic fold + ß→ss; query
side additionally collapses ae/oe/ue. Never fold ä→ae in the DB (breaks "uber"→"über").
**Supersedes** the packaging deferral note in this decision's original text (was: defer to
plan). See IMPLEMENTATION_PLAN.md "Researched interfaces".

## D-0005 — Default hotkey Option-Space, user-assignable; relaxed validation (2026-12-08)
**Context:** User wants an assignable shortcut, default Option-Space (LaunchAway occupies
Cmd/Option-Cmd-Space; Spotlight and input-source switching use Cmd-Space/Ctrl-Space, so
Option-Space is free).
**Decision:** Port LaunchAway's Carbon `RegisterEventHotKey` service but relax its
`isValid` rule (Cmd/Ctrl requirement exists because sandboxed apps on macOS 15+ cannot
register option-only shortcuts — SmallDictionary is non-sandboxed). Persist keyCode +
modifiers in UserDefaults; recorder UI via local NSEvent monitor; fallback to default on
registration failure; documented caveat: Carbon returns noErr even on silent conflicts, so
the recorder always allows reassignment.
**Deployment target:** macOS 15.0 (user choice, same session).

## D-0006 — XcodeGen project generation, LaunchAway build conventions (2026-12-08)
**Context:** Need reproducible project generation matching house conventions.
**Decision:** Mirror LaunchAway: XcodeGen `project.yml` as source of truth, `LSUIElement`
via Info.plist + `NSApp.setActivationPolicy(.accessory)`, manual Developer ID signing with
hardened runtime, no sandbox, release chain from LaunchAway's `release.sh` (no Sparkle in
v1). Research confirmed LaunchAway's shell code (Carbon hotkey, NSPanel, event monitors)
compiles for macOS 15 with no availability annotations.

## D-0007 — Public GitHub repository for the app source (2026-12-10)
**Context:** The 1.0.0 release push revealed the repo had no remote at all; with `.git` excluded
from Syncthing, all history existed only on the M1 Max. A remote was needed; visibility was the
user's call.
**Decision:** Public repo `Xpycode/SmallDictionary` (user: "public remote is okay"). History was
scanned before publishing: only the GitHub noreply author address, no keys or credentials; the
WikDict databases are gitignored build-time downloads, so no third-party data is in the repo.
**Consequences:** Source is visible but unlicensed until a LICENSE is chosen (TASKS Inbox). The
paid DMG stays the distribution channel; anyone could build the app from source.
**Revisit when:** a license is chosen, or paid distribution makes a private repo preferable.

## D-0008 — Two-column result rows: original word quiet, translation prominent (2026-12-11)
**Context:** Wave-6 rows put the headword big and bold with smaller grey translations stacked
under it, plus "English to German" and "Copy" on every row. The user pointed out the sizing is
backwards: you know the word you typed; the translation is what you came for.
**Decision:** Two columns. Left (~170pt): original word 13pt medium secondary, wrapping to at most
two lines, with a compact "EN → DE" tag (VoiceOver reads it spelled out). Right: translations
15pt primary, one per line, each click-to-copy. "Copy" (whole entry) shows only on the selected or
hovered row. Row height = taller column; `PanelPresentation` measures the headword with the
rendering font, so the panel's height math stays exact.
**Alternatives:** inline comma-separated translations (denser, but loses per-translation copy
targets); keep the tag spelled out (doesn't fit the column).
**Consequences:** multi-translation rows got shorter, but one-translation rows still take two
short lines because of the tag. Dropping the tag when every result has the same direction would
make them one line (offered, not decided).


## D-0009 — Validate offline synonym and etymology data before UI implementation (2026-12-11)
**Context:** After accepting the single-row shortcut footer, the user asked about thesaurus and
etymology support. SmallDictionary must remain fully offline, and language coverage, sense grouping,
explanation language and extraction quality need evidence before expanding the panel.
**Decision:** Conduct a bounded combined data-quality trial next: OpenThesaurus for German synonyms,
Open English WordNet for English synonyms, and Wiktionary extracts via Kaikki/Wiktextract for origins.
Begin etymology with original explanatory text; preserve separate origins and source uncertainty.
The user approved this recommendation but explicitly deferred all execution during the log/commit turn.
**Alternatives:** Immediately implementing Translations/Synonyms/Origins risks building around uneven
coverage; word-history trees require additional relationship validation. Runtime APIs conflict with
fully offline lookup. Existing translation data remains unchanged during the trial.
**Consequences:** First produce a named representative sample, findings on coverage/quality, exact
snapshot/licence/attribution requirements and measured filtered data size. Source selections remain
provisional until evaluated. The three-mode UI is a proposal, not an approved detailed layout.
No thesaurus or etymology feature has been implemented. Source links and pickup scope live in TASKS.
**Revisit when:** trial findings establish data usefulness and support a concrete UI proposal.

## D-0010 — Add synonyms and origins with the trial-recommended sources (2026-12-11)
**Context:** The D-0009 trial ([findings](trials/synonyms-origins-findings.md)) measured coverage,
quality, licences and size for each candidate source on a 40-word sample.
**Decision:** Add both features. German synonyms from OpenThesaurus (CC BY-SA 4.0 option); English
synonyms and opposites from Open English WordNet 2024 (CC BY 4.0); origins for English and German
words from English Wiktionary via Kaikki (CC BY-SA 4.0), so German origins are explained in English.
Accept ≈ +32 MB app data (24 → ≈ 56 MB uncompressed, ≈ +13 MB compressed download).
**Alternatives:** synonyms only (+11 MB) or origins only (+21 MB); German-edition Wiktionary for
German-language explanations (unnumbered separate origins, duplicates, wrong fallbacks — deferred).
**Consequences:** Build-time pipeline must apply the trial cleanup rules (etymology-tree cut,
`[Term?]` removal, lemma fallback restricted to bundled headwords, WordNet sense cap + adjective
`similar` links). Attribution for all three sources joins WikDict in About. Runtime stays offline.
UI (Translations / Synonyms / Origins) still needs a proposal and user approval before implementation.
**Revisit when:** a German-language origins mode is requested, or bundle size becomes a concern.

## D-0011 — Key supplemental data by language and exact spelling (2026-12-12)
**Context:** One folded lookup can return several spellings and both source languages.
**Decision:** WordInfo v1 uses the language and NFC headword with binary comparison.
Within each parent, positive integer positions identify groups, terms and origins.
Shared German lists omit the current headword at read time without renumbering.
**Alternatives:** Folded keys can mix distinct histories. Per-entry copies duplicate lists.
**Consequences:** Normalize at import and Swift key creation. Preserve positions across filtering,
order explicitly and scope selection IDs by their parents. Reassess storage after WI-2 measures it.

## D-0012 — Retain complete indexed word data (2026-12-12)
**Context:** D-0010 used a trial estimate. [Production-format measurements](trials/wordinfo-wave2.md)
showed 41,467,904 additional bytes and 16,783,155 gzip bytes. The two candidates matched.
**Decision:** The user approved the full content. Apply ceilings of 50 MB indexed and 20 MB
gzip for this supplemental database. The approved rebuild matched the measured candidate.
**Alternatives:** Removing glosses and similar terms would still add about 38 MB and weaken
the agreed sense and adjective coverage.
**Consequences:** Keep both databases offline. Fail promotion above either ceiling.
The compressed database measurement is separate from the final package size.

## D-0013 — Publish as æsh and keep the SmallDictionary bundle identifier (2026-12-16)

The released app uses the name SmallDictionary and an ä placeholder icon. The user chose
lowercase æsh after comparing the wordmarks, then approved the name throughout the app.

Use æsh for the product, executable, display name, Settings and distribution filenames.
Use æ on the bookmark and spine. Keep the SmallDictionary project, scheme, Swift module,
preference keys and `com.lucesumbrarum.SmallDictionary` identifier.

An icon-only change would leave the old name in Finder and Settings. Changing the identifier
could separate existing users from their preferences. Keeping it lets the new build use the
same preferences domain. The filename change still allows both apps to coexist, so verify
upgrading from the released app, shortcut registration and saved settings before shipping.
