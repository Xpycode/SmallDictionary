# æsh lookup and Settings refinements

**Progress** 10/11 complete. Waves 1–4 verified in Debug. Wave 5 automated checks and the user’s Debug checklist passed. P approved for U10. Signed acceptance S deferred for Debug U10 only. U11 remains open for signed baseline and interactive checks. Development resources unchanged.

**Goal** Make results easier to scan, revisit and extend while keeping the panel steady during typing. The [behavior spec](../specs/lookup-polish.md) covers all nine changes. Defaults remain proposals. The [242 hostless tests](../sessions/2026-12-25.md#validation-and-handoff) cover the starting point only. Live confirmation of the miss transition is still open.

## Ownership and checks

Use the current working tree, including the uncommitted panel and bilingual editor changes. Paths start at the repository root, Swift sources under `01_Project/SmallDictionary` and Swift tests under `01_Project/SmallDictionaryTests`. The coordinator owns project generation, shared build directories, resource staging, integration, status and Git. Preserve existing work and the signed 1102 artifacts. No publication, updater or login-item changes.

Dispatch by validated dependencies and confirmed gates. Parallel tasks have exclusive files. A placement check holds only the affected control. Record separately validated interfaces so other work can proceed without marking a whole task complete. Serialize generation and checks on the integrated tree, or use isolated worker copies and derived data. A task stays unchecked while pending, partially verified or blocked. Log the exact missing evidence. Follow Directions execution and testing rules when execution is requested.

Run the named checks from the repository root. Inspect startup and test effects first. Use temporary stores, private pasteboards, simulated login services and recording URL openers. H is hostless and excludes live panel tests. It omits AppDelegate and bundled resources, so B and V cover their wiring. Save commands, exit codes, logs and test results.

~~~sh
# G · regenerate from project.yml whenever Swift or resource membership changes
(cd 01_Project && xcodegen generate)
# H · Swift tests including offscreen rendering
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -skip-testing:SmallDictionaryTests/PanelControllerTests -derivedDataPath 04_Exports/PolishChecks
# B · Debug build and read-only bundle check
xcodebuild build -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug -derivedDataPath 04_Exports/PolishDebug &&
bash scripts/release.sh --check-resources "04_Exports/PolishDebug/Build/Products/Debug/æsh.app/Contents/Resources"
# T · offline Python tests with disposable databases, including dictionary corrections
python3 -B -m unittest discover -s scripts/tests -p 'test_*.py'
# I · check tracked changes and inspect new files separately
git diff --check && git diff --cached --check
git status --short
~~~

## Wave 1 · Independent starting points

- [x] **U1 · Group exact results.** Depends on none. External gates none.
  - Owns `Views/PanelPresentation.swift` and `PanelPresentationTests.swift`. Use the accepted page’s ordered exact entries. Emit one “Exact match” heading and one direction line. For mixed languages, show “German ↔ English” and label each entry. Preserve related headings, including “Related phrases”, and prefix-only “Matches”.
  - **H** Check German `übersetzen` and `Übersetzen`, German `Bank` with English `bank`, empty and related-only sections. Assert every target ID and order, stable first-row position, columns, 16 pt medium originals, 17 pt regular translations, wrapping and 40 pt minimum rows at 608 and 400 pt.

- [x] **U2 · Define session navigation.** Depends on none. External gates none.
  - Owns new `ViewModels/LookupHistory.swift` and `LookupHistoryTests.swift`. Provide U6 with separate in-memory Recents and Back state. Recents holds ten distinct trimmed, NFC-normalized query strings, case preserved, newest first. Back stores the query, mode, logical selection and visible anchor with offset. Use language, headword, target kind and text, plus sense or occurrence where needed. Generation-bound IDs and row indices expire on requery.
  - **G, H** Test staged push and pop, commit once on a matching successful generation, cancellation, duplicate actions, case and Unicode, eviction, clearing and empty relaunch. Keep Back bounded and scoped to the current chain. Never persist or log history or include it in support links.

- [x] **U3 · Check grammar feasibility.** Depends on none. External gates none for the audit.
  - Owns new `scripts/wordinfo/audit_grammar.py`, `scripts/tests/test_wordinfo_grammar.py` and `docs/plans/2026-12-25-grammar-audit.md`. Limit the audit to the pinned Kaikki source, at most 50 sample entries across both languages and one disposable SQLite prototype. Verify the raw snapshot against the manifest before use. The filtered cache drops records without origins or form links and omits gender. It cannot establish that a spelling has only one sense.
  - **T** and, once implemented, `python3 -B -m scripts.wordinfo.audit_grammar --limit 50`. Report sample counts, omissions, conflicting evidence, provenance, reuse terms and estimated size separately for part of speech (POS) and German articles. Include `übersetzen`, `Übersetzen`, `Haus`, `Band`, `Bank`, `bank`, plural-only and unknown cases. Mark incomplete sense coverage unknown. Missing or unverified inputs can conclude the audit with a documented blocker. Stop before any download, provider change or budget increase.

- [x] **U4 · Map matches to visible text.** Depends on none. External gates none.
  - Owns new `Views/MatchRanges.swift` and `MatchRangesTests.swift`. Match the accepted trimmed query with existing Fold variants and exact, prefix and substring priorities. Map back to whole characters in the original headword and convert safely to UTF-16 for drawing. Skip uncertain spans. Leave SQL and ranking alone.
  - **G, H** Cover `strasse` in `Straße`, `ueber` and `uber` in `über`, literal digraphs, partial expansions, decomposed accents, punctuation, invisible characters, empty and ambiguous ranges.

## Wave 2 · Independent features after their own prerequisites

- [x] **U5 · Highlight matches and mark personal translations.** Depends on U1 and U4. External gate P for the bookmark.
  - Owns `Views/LookupPresentation.swift`, `Views/PanelPresentation.swift`, `Views/ResultsList.swift`, `LookupPresentationTests.swift` and `PanelPresentationTests.swift`. Tint only the original spelling. Use the same attributed text for Core Text and wrapped drawing. Draw decorations on both paths before returning from single-line or wrapped drawing. Use the existing trailing inset for the bookmark. Mark each pair by membership in `personalEntries`, even with no note. Announce “Personal translation”.
  - Supply U9 with measured noninteractive label frames and accessible text independent of copy targets. Expose a defaulted miss-row height input in `contentHeight` for U8 so parallel layout edits stay disjoint.
  - **H, B** Check selected and unselected contrast, unchanged geometry, long words, notes and regions, overrides, reverse deduplication, restoration and plain copy text.

- [x] **U6 · Connect Back and Recents.** Depends on U2. External gate P for controls and shortcut.
  - Owns `ViewModels/LookupViewModel.swift`, `Views/PanelRootView.swift`, `Views/SearchField.swift`, new `Views/RecentLookups.swift`, `Panel/LookupPanel.swift`, `Panel/LookupPanelController.swift`, `App/AppDelegate.swift` and `LookupViewModelTests.swift`.
  - Distinguish typing, following a result, suggestion, recall, Back and editor refresh before changing the query. Capture the source before lookup clears selection. Only a successful follow pushes Back. Requery on Back and consume the entry only on success. Wait for matching word info before restoring Synonyms, including when translations publish first. On missing data, complete the fallback without a second history commit. Resolve fresh IDs or fall back to the first valid target in an available mode. Give U8 generation-scoped anchor capture and one-shot restoration callbacks.
  - Record the current accepted search on explicit result action or dismissal. Record successful deliberate destinations once. A suggestion or recall starts a fresh lookup without pushing the miss or empty field. Copy never pushes Back. Reject stale pages, misses, failed navigation and intermediate typing. Retain the search across ordinary hide/show. An editor refresh must not create a history step. Clear the chain on unrelated typing or query clearing. Clear Recents clears both lists and invalidates pending history writes.
  - **G, H, B** Keep Back space reserved and search focused. With an empty field, Down Arrow opens Recents despite the idle layout. Test list height and scrolling, arrow selection, Return lookup under either preference, Escape closing the list first, typing, empty list, repeated Return, disabled Back, A → B → A races, delayed synonyms, deletion and editing shortcuts.

- [x] **U7 · Build verified grammar data.** Depends on U3. External gate D-source to build each field and D-candidate to accept it.
  - Owns `scripts/wordinfo/{sources.py,sources.json,convert.py,schema.sql,verify.py}`, `scripts/build-wordinfo.py`, `scripts/tests/wordinfo-fixture.sql`, `scripts/tests/test_wordinfo_{grammar,sources,import,schema,package}.py`, `Resources/WordInfoCredits.txt`, `Services/WordInfo.swift`, `Services/WordInfoStore.swift`, `WordInfoStoreTests.swift` and `WordInfoContractTests.swift`.
  - Preserve the pinned origins pipeline. Extract grammar from verified complete records by language and exact NFC spelling. Handle conflicts across senses before filtering. Keep each field optional. Provide an indexed, cancellable batch reader independent of synonyms and origins. Test v1 without grammar, supported new data, malformed fields and unsupported versions. Align schema checks in Python and Swift. Prepare the matching notice and credits alongside the candidate in the isolated project copy. Run the package and attribution tests there. Keep existing credits paired with the development database until promotion.
  - **T, H** First implement and test a candidate-only output path that refuses to overwrite inputs, the bundle or existing candidates. The current CLI promotes by default. Then run the proposed command below with a fresh output path. Record digest, byte counts, coverage per field and comparison against existing synonym and origin checks. Verify the pinned snapshots and bundled databases remain unchanged.

~~~sh
python3 -B scripts/build-wordinfo.py --manifest scripts/wordinfo/sources.json --verify-sample --candidate-only 04_Exports/PolishData/WordInfo.sqlite3
~~~

## Wave 3 · Complete the panel

- [x] **U8 · Add from a miss and finish navigation wiring.** Depends on U5 and U6. External gate P for the add action only.
  - Owns `Views/EmptyStateView.swift`, `Views/PanelRootView.swift`, `Views/PersonalDictionaryActions.swift`, `Views/PersonalDictionaryEditor.swift`, `Views/ResultsList.swift`, `App/AppDelegate.swift`, `PersonalDictionaryActionTests.swift`, `LookupViewModelTests.swift` and new `ResultScrollTests.swift`.
  - Capture the visible logical row and offset before following a target. After layout, apply the matching Back request once, clamp to bounds and prevent the usual page reset or pending selection reveal from overriding it. Test manual scrolling, different widths, deleted rows and stale requests independently of the add action.
  - Show Add only on a settled healthy miss with a nonempty folded query. Disable it immediately on typing, including while the old miss is still visible. Recheck the captured generation and accepted spelling on click. Use the same measured row height in the view and panel calculation for inline and stacked placement. Preserve the previous results height, suggestions, their shortcuts and scrolling.
  - Pass an explicit miss origin through the editor request. On a miss, the current add request defaults to German. The manager normally stays open after Save or Cancel. For a miss, let the user assign the spelling to English or German explicitly, with the other field blank. Keep the default Both languages option. For a one-way entry, confirm at P whether to switch the query to the searchable side if it differs from the original miss. Cancel returns to the same miss. On successful save return to the refreshed personal result once. Preserve drafts on error or Control-Tab and never overwrite a newer query or another draft. Retain normal manager, Command-N and Command-E behavior.
  - **G, H, B** Test both languages, narrow layout, misses with and without suggestions, stale clicks including repeated spelling, empty and unavailable states, save failure, cancellation, focus callbacks and ordinary manager behavior.

- [x] **U9 · Display parts of speech and German articles.** Depends on U5 and the corresponding verified U7 field. External gates P and D per field.
  - Owns `Services/DictionaryModels.swift`, `Services/DictionaryStore.swift`, `Views/LookupPresentation.swift`, `Views/PanelPresentation.swift`, `DictionaryStoreTests.swift` and `PanelPresentationTests.swift`. Inject U7’s reader for fixtures and resolve bundled WordInfo in the production store. After merging and capping results, batch all distinct visible keys before publishing. The existing exact-only synonym request misses prefix rows. Preserve cancellation and personal warnings. A grammar failure leaves ordinary lookup usable.
  - **H, B** Use U5’s label frames. Keep lowercase articles with verified German singular common nouns. Suppress unsupported fields independently and prioritize the spelling when narrow. Assert distinct verb and noun labels for verified `übersetzen` and `Übersetzen` fixtures, no article for ambiguous `Band`, and an article for an unambiguous fixture. Check selected rows, exact-to-prefix transitions, unchanged ranking and copy text. Compare lookup timing with and without metadata on a full page. Verify actual field coverage against the staged candidate. Record missing examples as gaps rather than forcing labels.

## Wave 4 · Settings in Debug

- [x] **U10 · Split Settings.** Depends on none. P approved. User authorized automated Debug checks with S deferred.
  - Owns `Views/SettingsView.swift`, `Settings/SettingsWindowController.swift`, `Views/AboutView.swift`, `Views/SupportActionsView.swift` and `SettingsActionsTests.swift`. Use the retained window and an AppKit segmented control. General opens first with shortcut, Return behavior, theme and Launch at Login. Put version, credits, licenses and support actions in About & Support. Keep Help, Restart and Quit on both pages.
  - **H, B** Adjust both content and window minima. Compare General to the 675 pt initial height. Keep the top edge stable, test both pages at minimum size, accessible selection, focus through the recorder, reopening and support failure recovery. Pane changes must never open the browser or alter login registration.

## Wave 5 · Integrated acceptance

- [ ] **U11 · Verify the complete journeys.** Depends on U8, U9 and U10 including all prerequisites. External gate V for completion.
  - Coordinator owns final project wiring, staged resources, `Resources/Help/help-{lookup,commands,settings}.md`, `HelpTests.swift` and evidence. Reconcile Help with confirmed shortcuts, history lifetime, miss versus manager behavior, grammar coverage and Settings. Run G if needed, H, T, B and I. Check offline behavior, support privacy and attribution. Record the exact tested app and resource hashes.
  - Run partial checks as features land. For U9 and U11, copy the current project including uncommitted sources and ignored databases into an isolated build folder. Stage U7’s verified candidate as `Resources/WordInfo.sqlite3` with its matching credits before G and B there. Compare packaged hashes with the staged files. Only U11 may promote the verified database and credits to development, after both fields and the integrated checks pass. Rebuild and compare hashes again. Preserve the amended translation database and signed 1102. No release.

## External checks and scheduling

- **P · Placement.** Trace existing controls and callbacks, show compact sketches with file and insertion point, and confirm each affected placement before UI work. Use AppKit controls. Review the proposed Command-Left Bracket binding for German and English layouts without taking over text editing. Verify actual key delivery in V2. Resolve how the miss editor chooses the language and returns to lookup. Keep unrelated work moving.
- **D-source · Evidence to start U7.** Require verified reusable source fields, licensing, attribution and conflict rules independently for POS and articles. Never infer from case, endings, translations or folded keys. Record unavailable fields as blocked.
- **D-candidate · Evidence to finish U7 and use real data in U9.** Require the complete candidate to pass existing coverage checks and [D-0011 and D-0012](../decisions.md) with at most 50,000,000 indexed and 20,000,000 gzip bytes. Match its metadata to the current manifest, including the amended dictionary. The existing WordInfo predates that amendment. A fixture or audit estimate cannot pass this gate. A verified field can proceed through U9 while the other stays open. Keep U7, U9 and final acceptance unchecked until both pass or scope explicitly changes.
- **S · Signed baseline.** Keep the [Settings comparison](../../../_AppsInGeneral/patterns/settings-adoption-briefs.md#smalldictionary--æsh) after [SL5 signed acceptance on build 1102](2026-12-17-ash-support-links.md). Packaging alone does not pass S. The user subsequently deferred S for Debug U10. S still gates final acceptance. Personal Dictionary PD3 and PD4, the manual bilingual check and the login-item issue remain separate.
- **V · Interactive verification.** Use a fresh Debug copy of æsh in a ready Atlas helper with disposable data. Verify the running path, capture light and dark screenshots and clean up only this run. No automation on the user’s desktop. The borderless panel takes the lesser of 608 pt and the visible screen width. Exercise 400 pt offscreen in H. For narrow screenshots, use a constrained helper display or have the coordinator cap the width at 400 pt in a separate disposable Debug copy of `Panel/LookupPanelController.swift`. Record that build separately and keep the cap out of the integrated app. Record unavailable live cases as open.

| Case | Action and expected result |
|---|---|
| V1 · Layout | Type through `üb → über → übers → übersetzen → übersetzend`, delete the final d, then clear. Verify fixed columns, tabs, heading and first-row position, stable height through the miss, and collapse on clear. Check both spellings and the mixed `Bank` heading. |
| V2 · Navigation | In `Bank` choose Synonyms, follow `Sitzbank`, then its translation `bench`. Go Back twice. Check mode, selection, scroll and focus. Recall from the empty field and clear both lists. Repopulate history, relaunch and verify both lists start empty. Test the confirmed shortcut on both layouts and both Return preferences. Verify lookup leaves the clipboard unchanged and copy writes only the selected text in isolation. |
| V3 · Personal | Start from an absent test pair. Cancel, reopen and save. Check the refreshed result, marker without a note, reverse lookup, an override and restoration. Verify suggestion keys and draft retention. |
| V4 · Grammar | Use U3/U7 evidence to name verified examples and ambiguous or missing controls. Check POS and articles separately. Ambiguous labels stay hidden, long words remain legible and copied spelling stays unchanged. |
| V5 · Settings | Compare both pages with the baseline at the same scale. Traverse by keyboard, reopen, find credits and Release Notes, and confirm no browser opens on switching. |

U1–U4, U5–U7 and U8–U9 have disjoint write sets within each wave. U8 consumes U5’s sizing input and U6’s history callbacks. U9 uses U5’s drawing interface. If that interface needs changes, serialize them with U8 and rerun affected checks. U11 is serial because it verifies one assembled app. Record pass, failure or blocker and evidence per case.

## Execution log

| Tasks | Owner or serial reason | Evidence | Commit or exception | Open checks and next action |
|---|---|---|---|---|
| U1 | Coordinator, parallel with U2–U4 | The regression test failed on repeated headings, then H passed at both widths with grouped directions and unchanged target order. | Working tree only. The row helper and font weight under test are pre-existing uncommitted changes. Isolated U1.patch saved with validation. | Ready for U5. Live V1 open. |
| U2 | Fresh history agent | G and H passed. Independent review found no blocker. Back and Recents each retain ten items in memory. | 5b4077d | U6 checks current page before record or follow and waits for settled destination before finish. P pending for controls. |
| U3 | Fresh grammar agent | [Raw grammar audit](2026-12-25-grammar-audit.md) and T passed. Independent review prompted stricter rejection of conflicting nominative evidence. | 823251b | U7 can start both fields. Require candidate checks before use. |
| U4 | Fresh ranges agent | G and H passed. Whole-character matches use original UTF-16 offsets. Ambiguous or partial expansions return nil. | 5b4077d | Ready for U5 drawing. |
| U5 | Fresh drawing agent, coordinator checked offscreen pixels | G, H and B passed. Tint and personal bookmarks cover both drawing paths, selection states, restoration and accessibility. | Working tree with U5.patch. Depends on dirty U1 layout and prior renderer edits. | U8 sizing and U9 annotation frames ready. V1 and V3 open. |
| U6 | Fresh navigation agent, coordinator fixed stale scroll restoration after independent review | G, H and B passed. Delayed synonyms, cancellation, recall, shortcuts, scrolling and disabled Back covered. | Working tree with U6.patch. Depends on uncommitted panel, view model and editor wiring. | U8 uses captureAnchor and takeRestoration(for:). V2 open. |
| U7 | Fresh candidate agent for Python, coordinator for Swift and isolation | [Verified candidate and attribution](2026-12-25-grammar-candidate.md), T, H and B passed. Independent review strengthened output path checks. | 563e5cd | U9 may stage both fields. No promotion until U11. |
| U8 | Fresh scroll agent, coordinator integrated and corrected reflow after independent review | G, H, staged B and resource checks passed for Back scroll restoration. | Working tree and U8-scroll.patch because the renderer depends on uncommitted U5/U6. | P subsequently approved. See Wave 3 completion below. |
| U9 | Fresh data agent in parallel with U8, coordinator staged verified resources | G, H, staged B and resource checks passed for batching, cancellation, fallback, ranking and real data. Independent review found no data issue. | 480be90 for data layer and tests | P subsequently approved. See Wave 3 completion below. |

### Wave 1 checks · December 25

The coordinator regenerated once after adding Swift sources. G exited 0. H exited 0 with 255 tests and zero failures, including six history tests, six range tests and the U1 regression. The earlier red run selected only the new U1 test and exited 65. The hostless framework excludes app startup and resources. PanelControllerTests stayed excluded. Tests used offscreen views and isolated fixtures. No app build or launch. Atlas reported the helper logged out.

Logs and source receipts are in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishWave1`. The passing result bundle is `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishChecks/Logs/Test/Test-SmallDictionaryChecks-2026.12.25_14-34-24-+0100.xcresult`.

Final T exited 0 with 26 tests. The audit command under U3 exited 0 on the verified raw file, with 23 records across ten requested keys, five POS labels and two articles. See `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishAudit/sample-forms.log`. No downloads, provider changes or candidate writes. I passed for tracked changes. Reviewed the added sources and tests separately. User scope stops at Wave 1.

### Wave 2 checks · December 25

The user approved a bookmark in the trailing translation inset, a reserved Back button between the theme mark and search field, and a scrollable Recents list below the empty search field with Clear Recents. Command-Left Bracket activates Back. Command-Option-5 does so only where Option-5 produces a left bracket. Six rows fit before scrolling. P remains open for later controls.

Three parallel assignments followed U1/U4, U2 and U3 respectively. The coordinator serialized generation, tests and packaging. Two failures were resolved. Changing selection after Back now invalidates a queued scroll request. The offscreen bookmark test now samples the first line without flipping the bitmap twice. H passed 274 tests. G, H, B, bundle checks, T in both trees and I all exited 0. T passed all 33 in isolation and skipped the v2 package check on development v1. The coordinator reviewed new files and verified both patches against the working tree. These local patches separate this wave from prior edits without staging others’ work.

Evidence in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishWave2` includes G-ui, H-accepted, B-accepted, resources-accepted, T-final, staged-T, staged-resources, smoke, input-check and accepted-artifact logs, validated.sha256 and pre-wave copies. Hostless offscreen tests excluded PanelControllerTests and app startup, using isolated fixtures and private pasteboards. The final result is `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishChecks/Logs/Test/Test-SmallDictionaryChecks-2026.12.25_14-49-31-+0100.xcresult`. [Build handoff](../sessions/2026-12-25.md#lookup-wave-2). Atlas remained logged out. No launch or live acceptance. User scope stops at Wave 2.

### Wave 3 partial checks · December 25

P remains open. Proposed Add to Personal Dictionary beside the miss text or underneath at narrow widths, above suggestions. Reuse the book callback. Offer English and German above the existing editor fields with neither preselected, Both languages by default, and switch to the searchable side after a one-way save if necessary. Proposed lowercase article before the original and quiet part of speech after it, dropping labels for space. Await explicit confirmation before UI work.

Evidence in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishWave3` includes run.sh, commands with process IDs and exit codes, before copies, validated.sha256, coverage.sql and coverage.log, U8-scroll.patch and artifact-staged.sha256. Development G passed. Sandbox blocked Xcode test services (133). Hostless retry passed 283. Independent review led to a new failing case (65) for an offset beyond a rewrapped row. Restoring to that row’s start passed H with 284 tests and no failures. Offscreen checks used private pasteboards, temporary stores, fake services and no app startup or PanelControllerTests. H-reflow result at `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishChecks/Logs/Test/Test-SmallDictionaryChecks-2026.12.25_15-05-31-+0100.xcresult`. Isolated G, B, bundle checks, hash comparisons and I passed. New scroll tests inspected and patch reverse-checked.

For “aus”, 50 results retained order, 40 had parts of speech and 24 had articles. Warm median across 51 Debug lookups was 0.752 ms without grammar and 1.198 ms with it. All eight [U7 examples and gaps](2026-12-25-grammar-candidate.md) matched, including absent labels for Haus, Band and English bank. Joined dictionary coverage matched U7 for both fields. Development WordInfo stays at v1. [Staged build](../sessions/2026-12-25.md#wave-3-checkpoint). No live verification.

### Wave 3 placement review

Coordinator rechecked the 73 inputs in validated.sha256, development and staged hashes, U7 candidate and credits, and both Git whitespace checks on December 25. All matched or passed. The previous 284-test result still applies. No new test run, app launch or commit. Atlas reported the helper logged out. Both remaining tasks require P before dispatch.

- U8 · EmptyStateView.swift line 35, after the miss text and above suggestions. Proposed “No matches  [Add to Personal Dictionary…]” with the button below on narrow panels. Reuse the book control’s route through AppDelegate.openPersonalDictionary with a distinct miss request.
- U8 · PersonalDictionaryEditor.swift line 251, above the fields. Proposed “Word language  [English | German]” with neither selected. Default to Both languages and switch to the searchable side after a one-way save when needed.
- U9 · PanelPresentation.swift line 146, in the existing headword frame. Proposed “die  Straße  noun  |  street” as a layout example. Use verified labels only and omit them before compromising the spelling.

### Wave 3 completion · December 25

The user confirmed all three placement choices above. Selected scope complete, plan continues. Two fresh agents worked in parallel. The coordinator integrated, ran checks and addressed independent review.

- U8 · Editor agent handled language selection, Save, Cancel, callbacks and tests. Coordinator handled the miss row, query identity, refresh and tests. The shared AppKitButton now observes enabled state in SettingsView.swift. No Settings redesign. The miss row uses one sizing rule at 608 and 400 pt. Stale and repeated queries, suggestions, warnings, empty folded keys, duplicate saves, drafts and ordinary manager behavior covered.
- U9 · Rendering agent added measured article and part-of-speech labels. Offscreen tests cover selected and unselected ink, exact and prefix positions, accessibility, missing articles, narrow words and plain target text. Earlier data, coverage and timing evidence above still applies.
- G passed. H sandbox exit 133, retry exit 65 on missing new interfaces. Integrated H exit 65 with one failure in 290 tests. A second offscreen save lacked the return callback. Explicit session completion fixed it. Review also prompted retaining the spelling prompt and refreshing a newer matching reverse miss after Control-Tab. Final H passed 291 with zero failures, excluding live panel tests and app startup, with disposable data and private pasteboards. Staged G, B, bundle checks, packaged and development hash comparisons and I passed. Atlas logged out. V1–V5 remain open.
- Evidence in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishWave3UI` includes run.sh, commands, exit codes, H-lifecycle.log, B-integrated.log, resources-integrated.log, validated.sha256 and artifact-integrated.sha256. [Build and test result](../sessions/2026-12-25.md#wave-3-complete). U8.patch and U9.patch reverse-checked against the working tree. No isolated commit because these changes require earlier uncommitted panel and editor interfaces across the same files. U9 data remains in 480be90. No push or resource promotion.

### Wave 4 preflight

U10 blocked on S only. The user approved placement P and explicitly retained S. Coordinator inspected the single retained 520 × 675 pt Settings window, 480 × 645 pt minimum, and existing callbacks. No independent task to dispatch. No code change, build or commit. Approved inserting [General | About & Support] at SettingsView.swift line 27 above shortcutSection, keeping the shared Help, Restart and Quit callbacks below both pages. General first. Move AboutView and SupportActionsView together. SettingsWindowController retains ownership of sizing and top alignment.

The original 1102 DMG matches the [notarization receipt](../sessions/2026-12-17.md#resume-after-notarizing-build-1102). The absolute-path host signature check and resource check passed after inconclusive sandbox and relative-path attempts. Atlas reported logged out. Signed offline, browser actions and both upgrade paths remain unverified. After helper login, complete S before implementing U10. Confirmed both earlier app bundles are available for isolated upgrade checks. No change to release acceptance.

### Wave 4 completion · December 25

The user excluded Atlas and answered yes to proceeding with automated tests and deferring signed interactive acceptance. Applied this only to Debug U10. No app launch, release, resource promotion or SL5 sign-off. Coordinator implemented serially because the retained window, page selection and offscreen host tests form one task. Local commit bf9f4d3 excludes the earlier AppKitButton edit. Existing About and support content reused.

General starts at 520 × 430 pt instead of 520 × 675 pt. The minima are 480 × 400 and 480 × 500. Switching preserves the top edge and extra height. Reopening retains the selected page in the same process. H-red exited 65 on the missing selector. H-pages exited 65 on zero AppKit minima. Enabling minimum sizing on the hosting view fixed both. H-minimum passed 293 tests including offscreen focus, accessible selection, both minima, retained window, no login writes or URL opens on switching, and support recovery. Used injected login services, recording URL openers and private pasteboards. No app startup or PanelControllerTests.

Staged G, B, bundle checks, hash comparisons and I passed. All 73 recorded inputs matched the staged sources. Only three changed since Wave 3. Commands, logs, U10.patch and hashes in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishWave4`. [Build receipt](../sessions/2026-12-25.md#wave-4-complete). V5 live keyboard, resize and appearance remain open with V1–V4 and S. No Atlas use for implementation or validation. Next is U11 after the deferred checks.

### Wave 5 automated checks

U11 remains unchecked. Coordinator worked serially on one assembled app. Updated three Help topics and added offline search coverage. Working tree only because two topics overlap earlier uncommitted editor guidance and describe uncommitted UI. Reverse-checked U11.patch against this tree. No push.

Evidence in `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/PolishWave5` includes commands, run.sh, python.sh, logs, validated.sha256 and artifact-integrated.sha256. H sandbox exit 133. Hostless baseline exit 65 on missing guidance. H integrated exit 0 with 294 tests, including the network guard, support URL privacy and Help search. No AppDelegate startup or PanelControllerTests. Private pasteboards, temporary stores, simulated login services and recording openers. T exited 0 in both trees, 33 passed staged and one v2 check skipped in development. Staged G, B and resource checks exited 0. I passed. All 78 Swift and Help inputs matched. Packaged Help, amended dictionary, v2 and credits matched byte for byte. Verified About attribution in source. Development hashes unchanged. [Build receipt](../sessions/2026-12-25.md#wave-5-build).

S blocked pending signed 1102 offline, link and upgrade checks. Readiness diagnostic reported logged out. User excludes Atlas testing. No app control. Each case below still needs the live evidence specified above in both appearances with disposable data.

| Case | Automated evidence | Still open |
|---|---|---|
| V1 | Offscreen layout at both widths | Typing, miss and clear sequence on screen |
| V2 | History, shortcut matching, scroll and private copy tests | Both layouts, Return preferences, focus and relaunch |
| V3 | Editor callbacks and refresh | Cancel, save, reverse, restore and drafts in the app |
| V4 | Candidate tests and matching packaged bytes | Check übersetzen as verb, Übersetzen as noun, die Bank, das Fernweh and missing labels for Haus and Band |
| V5 | Offscreen Settings and recording openers | After S compare both pages, keyboard traversal, reopen and credits |

After S and V pass, promote the verified pair, rebuild and compare hashes again. No publication.

### Wave 5 manual results

December 25 · The user reported all five requested Debug checks passed after the verified switch from Wave 3. This updates the earlier live status above. [Evidence and handoff](../sessions/2026-12-25.md#resume-after-wave-5-manual-checks).

- V1 passed the typing and deletion sequence and grouped Bank heading.
- V2 passed the Bank navigation path, two Back actions, Recents and clearing.
- V3 passed cancel, save, bookmark, reverse lookup and editing.
- V4 passed all six requested grammar examples.
- V5 passed page switching, resizing, reopening, credits and Release Notes access.

Keep U11 open for S and additional coverage outside that checklist. Retain the passes above. Outstanding evidence includes light and narrow views, V1 full sequence and clear, V2 focus, scroll, relaunch, layout and Return variants and clipboard isolation, V3 override restoration, suggestions and drafts, V4 long words and copying, and V5 keyboard, browser behavior and signed comparison. Keep v2 isolated until acceptance.

### Integration checkpoint

Coordinator, serial U11 follow-up. Local 7a3cacf integrates the outstanding U1, U5, U6, U8, U9 presentation and U11 Help changes with their shared panel, editor and test dependencies. All 78 validated Swift and Help inputs match HEAD. Reused the 294 Swift and 33 staged Python passes and the user’s five Debug passes. Development resources unchanged. No promotion or push.

Signed 1102 executable and image match the notarized hashes. Resource check passed. The sandbox signature check failed, then strict host verification and Gatekeeper passed as Notarized Developer ID. S and the [remaining live cases](#wave-5-manual-results) still block U11. No independent task to delegate.
