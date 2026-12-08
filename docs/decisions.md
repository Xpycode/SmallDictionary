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
**Decision:** Support both directions by using both databases (~47 MB bundled total), or a
merged index built at import time — final packaging choice deferred to the implementation
plan (open question in the spec).
