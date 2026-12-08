# Glossary

Project-specific terms for SmallDictionary.

- **WikDict:** Free dictionary website/dataset generated from Wiktionary editions
  (wikdict.com); the source of the bundled German↔English data, CC-BY-SA 4.0.
- **de-en.sqlite3 / en-de.sqlite3:** WikDict SQLite snapshots; `written_rep` is a headword
  of the source language (German in de-en, English in en-de), `trans_list` the pipe-
  separated translations, `max_score`/`rel_importance` ranking signals.
- **`simple_translation`:** WikDict table with one row per headword: `written_rep`,
  `trans_list`, `max_score`, `rel_importance` — the primary lookup table.
- **`translation`:** WikDict table with per-sense rows (`lexentry`, `sense`, `written_rep`,
  `trans_list`, `score`, `is_good`, `importance`) — available for richer, sense-grouped
  results later.
- **Agent app:** macOS app with LSUIElement set — no Dock or menu-bar icon, launched at
  login, surfaces via global hotkey (LaunchAway model).
- **Umlaut folding:** Mapping typed ASCII (ae, oe, ue, ss) to umlaut forms (ä, ö, ü, ß)
  so "strasse" finds "Straße".
