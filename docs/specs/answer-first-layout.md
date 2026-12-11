# Answer-first result layout

Status: implemented, validated and accepted by user (“pass”) on 2026-12-11. Selected plan:
[Answer-first tasks](../../IMPLEMENTATION_PLAN.md#answer-first-tasks).

## Latest interaction revision (2026-12-11)

User requested removal of visible copy icons/actions after the UI follow-up trial. Clicking a
translation selects it; Return copies that selected text and closes the panel. With no selected
result, Return closes without copying. A failed clipboard write keeps the panel open.
The centered Return footer shows the selected translation in bold (“Copy **translation** and close”).
App switching/losing keyboard focus dismisses the panel while retaining the search. Existing
hotkey toggle and two-stage Escape remain. Command-Return auto-paste is explicitly deferred.
These changes supersede the earlier visible Copy-action/confirmation and stay-open Return
requirements below; prior layout/selection/ranking requirements and historical evidence remain.

## Goal and user journey

Hotkey → focused search → exact entry with separate translations → select a translation →
Return or its Copy action → clipboard contains exactly that translation with inline confirmation.
Related entries remain available underneath. This changes presentation and selection only;
the app remains offline and bidirectional with existing database, ranking and result cap.

User selected layout 2 and approved the styled browser preview. Reference:
`/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/design-preview/answer-first-browser.html`.
The preview's simulated copy, wrapping arrow navigation and example-only search are not native
behavior requirements. Native arrow navigation stays clamped; production search remains editable.

## Required presentation and behavior

1. Keep search and quiet settings control at top. Below, show exact-match headword, direction
   once per exact entry, then generously spaced translations with a visible Copy action each.
   Preserve all exact matches, including same-spelling entries in both language directions.
2. Display related entries below a quiet divider/heading, source left and translations right.
   Use “Related phrases” for phrase-only content; “Related matches” when results include other
   words. With no exact result, show “Matches” directly, with no empty exact area.
3. Direction must remain unambiguous: one section label for a uniform direction; individual
   entry labels when a related section contains both directions. Never assume every result is English.
4. Selection is a single translation target, not a headword row. Clicking its text selects it;
   clicking Copy or pressing Return copies it. Related translations obey the same rule and have
   a discoverable copy action when selected. Keep search first responder for immediate typing.
5. Arrow keys move through the displayed targets in order, clamping at the first/last item.
   Scroll the selected translation into view. New accepted result pages select their first target;
   clear/reset and zero results have no actionable selection. Entries without translations retain
   a clearly labeled headword fallback rather than silently disappearing.
6. Footer names Return and the selected copy target. Copy confirmation is scoped to the target
   and clears on query replacement/reset; rapid successive copies cannot restore stale feedback.
7. Classify exact hits using existing fold/query variants for the accepted page's search query.
   Do not group old results using a newer live query during debounce; preserve cancellation behavior.
8. Use native system typography and semantic text/selection colors. The approved reference is
   640 points wide; size the actual panel to available screen space and content, with capped height
   and scrolling. Keep the top edge stable during growth and idle collapsed to search alone.
9. Long headwords/translations must wrap or have accessible full-text disclosure; no overlap,
   unreachable action or silently clipped last line. Geometry and rendered content must agree.
10. Use AppKit-backed interactive controls with accessible names and selection state. Preserve
    Escape, hotkey, Command-A, Command-Comma and Command-W behavior and the AutoFill-flash fix.

## Acceptance examples

- Given maintenance with three translations, selecting Wartung and pressing Return copies only
  Wartung; the visible highlight/footer/confirmation agree. Repeat for Unterhalt and a related word.
- Given multiple exact matches or mixed directions, all results retain correct language context.
- Given a folded/transliterated query, grouping agrees with the existing lookup engine.
- Given prefix-only results, no “Exact match” header is shown. No matches/database failure retain
  their existing distinct states; rapidly replacing the query never publishes an older search.
- Given many results or long strings, selection remains reachable and panel bounds/height are valid.
- Light/dark screenshots and native keyboard/mouse checks validate the integrated app, followed
  by user acceptance of the fresh artifact. Screenshot approval alone does not validate clipboard.

## Explicit non-goals

No new languages, dictionary downloads, source/ranking changes, invented senses, grammar or examples.
No per-word translation override in this UI work. The user's concern about “Krankenkassa” for
“health maintenance organization” is a separate data-quality investigation, not a confirmed typo
or an instruction to replace it with an unverified translation. No release or website update.

## Compatibility

Supersedes the original spec's flat result presentation and whole-row keyboard selection only.
Preserve original product requirements, release evidence, icon gate and unrelated session work.
