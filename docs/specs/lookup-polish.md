# Lookup and Settings refinements

Proposed December 25, 2026. [Implementation plan](../plans/2026-12-25-lookup-polish.md). These are proposed defaults for review. The scope includes all nine requested changes. Release timing remains separate.

## Reading results

Type `über`, continue to `übersetzen`, add a final `d`, then backspace. Keep the search field, tabs and first result anchored. Keep 16 pt medium originals, 17 pt regular translations, 40 pt minimum rows and the purple selection. Preserve wrapping, scrolling and the previous results height through misses. Clear to collapse.

- **Shared heading.** Show “Exact match” once for all exact entries. Show the common direction once or “German ↔ English” with per-entry directions when mixed. Preserve order, case, separate targets and senses. Keep “Related matches” separate. Prefix-only pages still say “Matches”.
- **Match highlighting.** Tint the matched characters in the original word using a readable accent. Keep weight, width and selection geometry fixed. Map folded matches back to whole displayed characters, including `strasse` in `Straße` and composed accents. Skip uncertain ranges. No tint in notes, translations or grammatical labels.
- **Personal entries.** A small bookmark in the translation’s existing trailing inset marks a saved or overridden pair even without a note. Include “Personal translation” in accessibility output. Deduplicate reverse results and remove the marker after restoration. Keep the book control for managing the dictionary.
- **Grammar.** Show a quiet part-of-speech label for verified headwords and a lowercase nominative article before a verified German singular common noun. Keep the spelling and article together in the left column. Reserve space consistently across match types. Avoid a new full row for a short label. Suppress conflicting, unsupported or ambiguous metadata independently. Never infer gender from capitalization, suffix, translation or a folded match. Prefer the headword if space is tight. No change to lookup keys, ranking, clipboard text or personal records.

## Moving through lookups

- **Back.** Follow a translation or synonym through the configured lookup action. A small Back control in the search bar and Command-Left Bracket return to the last accepted page. Reserve its space so the query never shifts. Keep the search editor focused. Restore query, mode, selection and scroll position when possible. Requery current data and fall back to the first valid result if an entry changed. Reject late responses. No history step for each typed character, copy-only action, failed navigation or Back itself.
- **Recents.** From an empty query press Down Arrow to open a list under the search bar. Up Arrow and Down Arrow select, Return looks up, Escape closes the list, typing starts a normal query. Include Clear Recents. Proposed limit is ten distinct successful lookups per app run, newest first. Count a search on an explicit result action or dismissal with a current accepted result. Include the destination of a successful deliberate lookup. Exclude intermediate typing, misses and stale pages. Preserve spelling and case, normalize equivalent Unicode, and keep only query strings in recents. Clear Recents also clears Back. Neither list goes to disk, logs or support links. Back is limited to the current lookup chain and resets on clearing or starting an unrelated typed search.
- **Unknown words.** For a settled miss, place “Add to Personal Dictionary…” alongside the no-match message, or beneath it at narrow widths. Leave “Did you mean?” and its keyboard behavior intact. Open the existing editor with the accepted spelling, editable language and blank translation. Never silently save a default language. Cancel returns to the same miss. Save refreshes the lookup and shows the personal result. Disable stale actions immediately on typing. No add action on an empty query or database error.

## Settings

Use the existing Settings window with an AppKit segmented control above two pages. General opens first with shortcut, Return behavior, theme and Launch at Login. About & Support contains version, credits, data licenses, feedback, tip and release notes. Keep Help, Restart and Quit reachable on both pages. Keep the top edge stable, test a shorter General page, preserve keyboard traversal and open browser links only on explicit action. Do not change login registration, the signed candidate or the update policy.

## Compatibility

Extends [offline lookup](offline-word-lookup.md) with session history and [answer-first layout](answer-first-layout.md) with sourced grammar and shared headings. Preserve [suggestion safety](offline-typo-suggestions.md), [Personal Dictionary](../plans/2026-12-20-personal-dictionary.md) and [support link privacy](updates-feedback-tips.md). All app lookups stay offline. No external service, sync, new language or release is proposed.
