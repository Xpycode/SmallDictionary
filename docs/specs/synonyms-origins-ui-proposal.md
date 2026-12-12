# Proposal — Translations / Synonyms / Origins in the lookup panel

Status: **approved by user 2026-12-11** — mode bar, synonyms of the looked-up word, Tab / Shift-Tab +
Command-1/2/3. Not yet implemented; next step is the implementation plan.
Data decision: D-0010. Trial evidence: [findings](../trials/synonyms-origins-findings.md).

## Principles kept from the current panel

- Answer-first: every new query opens on **Translations**, exactly as today.
- Search field keeps focus; arrows move selection; Return copies the selection and closes;
  Command-Return looks up the selected word; Escape clears, then closes.
- Idle stays the bare search bar. Panel height follows content (same measured layout).

## 1. Similar existing elements and wiring

- Results area: `Views/ResultsList.swift` draws an AppKit document from measured frames produced by
  `PanelPresentation.layout(_:width:)` (`Views/PanelPresentation.swift:59`). Selection state is
  `LookupViewModel.selectedTargetID`; targets come from `LookupPresentation.selectableTargets`.
- Footer hints: `Views/PanelRootView.swift:105–150` (`shortcutKeycap`, `footerText`).
- Keys: arrows/Return/Command-Return are captured in `Views/SearchField.swift` `doCommandBy:`
  and routed to view-model actions.
- Data: `Services/DictionaryStore.swift` (actor over the bundled `Dictionary.sqlite3`).

## 2. Proposed layout (recommended: mode bar)

A slim mode bar appears directly below the search-bar divider, **only** when the page has an exact
match and that headword has synonyms or origins. Otherwise the panel looks exactly as it does now.

```
┌──────────────────────────────────────────────────────────────┐
│ 🔍 Bank                                                    ⚙ │
├──────────────────────────────────────────────────────────────┤
│  Translations   Synonyms   Origins                Tab to switch│
│  ‾‾‾‾‾‾‾‾‾‾‾‾                                                 │
│  EXACT MATCH                                                  │
│  Bank                                     German → English    │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │ bank                                                     │ │
│  └──────────────────────────────────────────────────────────┘ │
│    bench                                                      │
│  … related matches as today …                                 │
├──────────────────────────────────────────────────────────────┤
│        Return Copy bank and close   Command-Return Look up bank│
└──────────────────────────────────────────────────────────────┘
```

Synonyms (selectable, same selection highlight and keys as translations):

```
│  Translations   Synonyms   Origins                            │
│                 ‾‾‾‾‾‾‾‾                                       │
│  SYNONYMS OF Bank                                             │
│  Seat                                                         │
│    Parkbank   Sitzbank                                        │
│  Financial institution                                        │
│    Bankhaus   Finanzinstitut   Geldinstitut   Kreditinstitut … │
│  (colloquial / regional labels shown small and secondary)     │
│  OPPOSITES          (English only, when WordNet supplies them) │
│    heavy                                                      │
```

- Groups: WordNet groups use a shortened definition as their heading. OpenThesaurus groups have no
  label, so they are listed as plain groups with no invented heading. Show at most 6 groups;
  OpenThesaurus labels such as `ugs.` and `österr.` appear as small tags.
- Return copies the selected synonym and closes; Command-Return looks it up (new query).

Origins (read-only text, nothing selectable):

```
│  Translations   Synonyms   Origins                            │
│                            ‾‾‾‾‾‾‾                            │
│  ORIGIN OF Bank                                               │
│  1  From Middle High German and Old High German banc, bank    │
│     ("height"), from Proto-West Germanic *banki …             │
│  2  15th century, after Italian banco, banca ("bench" and     │
│     "bank"), from Old High German bank …                      │
│  Wiktionary · CC BY-SA 4.0                                    │
```

- Separate origins numbered; uncertainty wording kept verbatim. Long texts wrap; the panel scrolls
  as today. Footer in Origins: Return closes.

## 3. Keyboard

- **Tab / Shift-Tab** cycle Translations → Synonyms → Origins (captured in the search field's
  `insertTab:` / `insertBacktab:`; the field has no other Tab use in this panel).
- **Command-1 / 2 / 3** jump to a mode directly.
- A mode with no data for this word is shown dimmed and skipped by Tab.
- Every new query resets to Translations.

## 4. Scope and wiring (for the plan, after approval)

- Build time: `scripts/build-wordinfo.py` produces `WordInfo.sqlite3` (gitignored, bundled) with
  the trial cleanup rules; attribution for OpenThesaurus, OEWN and Wiktionary/Kaikki in About.
- Runtime: new `actor WordInfoStore`; `LookupViewModel` gains `mode` and loads word info for the
  exact-match headword of each accepted page; `PanelPresentation` lays out the two new modes with
  the same measured-frame approach, so height math stays exact.
- Words without an exact match (only related matches/suggestions): mode bar hidden.

## Alternatives considered

- **Inline sections** under the translations (a "Synonyms" line and a one-line "Origin" teaser):
  no new keys, but every lookup gets taller and pushes related matches down, which undermines
  answer-first.
- **Synonyms of the selected translation** (looking up `Bank` → English synonyms of `bank`) instead
  of the headword: useful for writing in the other language, but doubles data lookups and the meaning
  is ambiguous across translations. Could be a later addition.

## User answers (2026-12-11)

1. Mode bar — approved.
2. Synonyms of the looked-up word — approved.
3. Tab / Shift-Tab plus Command-1/2/3 — approved.
