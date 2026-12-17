Current plan · [æsh feedback, tip and release-notes links](docs/plans/2026-12-17-ash-support-links.md) · Deferred · [æsh in-app updates](docs/plans/2026-12-17-ash-updates.md)

The completed plans below retain their original evidence.

# Implementation Plan — Offline typo suggestions

**Selected scope (2026-12-11):** user answered “continue” to approval of spelling behavior
and placement so its implementation plan could be prepared. UF-E2 is approved for planning;
user subsequently authorized Waves 1 and 2, now complete, and **Wave 3** in this run. TS-3 is validated; TS-E1 accepted 2026-12-13.
**Progress:** 3/3 tasks complete; user trial accepted.
Unchecked tasks are pending. This section owns TS task state and evidence; prior plans remain below.

## Typo goal and acceptance

After a healthy ordinary lookup has no matches, offer up to three existing dictionary headwords
one edit away. The user explicitly chooses one, gets ordinary translations, then can copy and close.
Requirements: [approved spelling design](docs/specs/offline-typo-suggestions.md).

- Preserve ordinary exact/prefix/substring ranking and both language directions. Any normal result
  suppresses suggestions, including incidental matches for `computerr` and `Schlüssle`.
- Eligibility: trimmed plain fold is 4–32 ASCII letters; apply the same gate to an optional collapsed
  variant. German diacritics/ß use existing Fold rules. Candidate headwords may fold to 3–33 letters.
- Generate insertion/deletion/substitution/adjacent-transposition candidates; existing fold index,
  at most 400 SQL parameters per batch, no dictionary writes, new indexes or vocabulary preload.
  Rank plain before collapsed-only, then scores descending (NULL last), fold/headword/language in
  binary order; deduplicate by fold and show at most three original spellings.
- Place native “Look up …” action rows directly below the no-match message, with “Did you mean?”
  only when candidates exist. Initially select none; arrows select and Return activates. Click
  activates directly. Search keeps typing focus. Selected suggestion Return never copies/closes;
  unselected Return retains existing quick-dismiss behavior without choosing a correction.
- One owned off-main-actor worker/connection; cancellation before generation, between batches,
  inside SQLite work and before publication. A 50 ms monotonic added-work deadline discards partial
  rankings. Include generation, SQL, filtering and ranking in that budget; measure connection setup
  separately. Errors are not healthy no-matches. New input/clear/activation invalidates old work.
- Retain accepted suggestions with their query only in memory across hide/show; restart empty.
  No autocorrection, network, edit-distance-two, auto-paste or release work.

## Typo schedule and ownership

Three serial waves: TS-1 → TS-2 → TS-3. Each depends on the preceding validated interface;
parallel production work would require guessing contracts or sharing UI/state files. No cycles or
concurrent writers. Execution follows
`/Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS/commands/execute.md` when requested.
Coordinator owns tracking, `01_Project/project.yml`, generated project resources, shared build/test
outputs, Atlas/helper use and eventual handoff. Preserve all existing dirty work; no commit/push/release.
Source ownership paths below are relative to `01_Project/SmallDictionary/`; test names are under
`01_Project/SmallDictionaryTests/`. New file names are planned, not claims that files already exist.

## Typo tasks

### Wave 1 — bounded lookup outcome

- [x] **TS-1: Produce healthy, bounded suggestion results through the real lookup service.**
  - Depends on: none. External gates: none; UF-E2 behavior/placement approved.
  - Owns: `Services/DictionaryStore.swift`, `Services/DictionaryModels.swift`, new
    `Services/SpellingSuggestions.swift`; `DictionaryStoreTests.swift`, new
    `SpellingSuggestionsTests.swift`, isolated test fixtures if needed. Read/reuse `Services/Fold.swift`.
  - Interface: extend LookupPage with a separate typed suggestion payload (default empty for existing
    callers); expose enough outcome information to prevent cancelled/failed tiers from initiating
    suggestions. Retain the injected async lookup seam used by LookupViewModel tests. Freeze this
    contract before TS-2. Keep successful ordinary results/ranking compatible; a failed empty lookup
    reports databaseUnavailable, while cancellation is suppressed before UI publication.
  - Success: service performs normal lookup once, then only eligible healthy empty queries enter
    the bounded worker. Complete deterministic ranking, fold deduplication, 3-result limit, no partial
    result on deadline, and safe progress-handler teardown/connection lifetime. Cancellation of an old
    request must not interrupt a newer request using the worker. Database failures use the error state.
  - Backpressure: command A, including new deterministic fixtures for four edit types, both fold
    variants, 3/4/32/33 input boundaries, invalid alphabets, ties/NULL scores, duplicate folds and
    languages, ordinary-match suppression, failed tiers, expired deadline and in-flight cancellation.
    Verify production DB is opened read-only; use isolated fixture DBs for fault injection.

  - Validated 2026-12-11: 83 selected headless tests passed, including 11 suggestion tests and
    two added store transport/cancellation tests; independent review complete after Unicode ordering
    fix. Existing actor-owned connection retained; checked-Sendable request context uses Mutex for
    deadline state. No app UI or production timing claim. Evidence:
    `04_Exports/TypoSuggestions/Wave1/Checks-5.xcresult`, `checks-5.log`, `validation-notes.md`.
  - Accepted TS-2 interface: `LookupPage.suggestions` defaults empty; `SpellingSuggestion` has
    fold identity, original headword and language. Suggestions accompany `.noMatch`, not results.
    `isCancelled` marks an empty transport-only page; TS-2 must explicitly reject it as well as
    retaining the current task cancellation check. Failed empty lookups return databaseUnavailable.

### Wave 2 — complete user journey

- [x] **TS-2: Integrate suggestions, explicit activation and panel lifecycle.**
  - Depends on: TS-1 validated LookupPage contract. External gates: none.
  - Owns: `ViewModels/LookupViewModel.swift`, `Views/EmptyStateView.swift`, new
    `Views/SuggestionList.swift`, `Views/PanelRootView.swift`, `Views/PanelPresentation.swift`,
    `Views/SearchField.swift`, `App/AppDelegate.swift`; `LookupViewModelTests.swift`,
    `PanelPresentationTests.swift`. Coordinator handles project regeneration for new files.
  - Existing wiring: PanelRootView renders EmptyStateView outside results; noMatch currently has
    a fixed row height. SearchField routes arrows to view-model selection and Return to AppDelegate,
    whose current callback dismisses on no selected translation. Native ResultsList action controls
    are the comparable pattern; new suggestion actions must be distinct from translation copy targets.
  - Interface: a testable confirmation outcome distinguishes lookup/keep-open from copy/dismiss;
    AppDelegate consumes it. Suggestion selection is separate from selectedTargetID. Query changes
    immediately invalidate suggestion actions, even during debounce; stale clickable rows are rejected.
  - Success: maintenancee → explicit maintenance action → normal translations → Return copies/closes.
    Selecting a suggestion never writes clipboard or dismisses. No initial automatic selection; arrows,
    click, footer “Look up …”, empty candidates, narrow/long content and panel height/scroll work together.
    Use AppKit controls with accessible action names. Preserve ordinary selection/copy, copy failure,
    two-stage Escape, clear during work, hide/reopen, restart-empty and existing shortcut behavior.
  - Backpressure: A/B; deterministic delayed-result tests for old normal/suggestion responses, typing
    while a row is selected, activation during pending work, clearing, hiding and reopen. Tests must
    exercise the same confirmation decision AppDelegate consumes; private pasteboard only.
    Atlas on the fresh copied build verifies visible behavior before claiming it works; retain screenshots.

  - Validated 2026-12-11: 89 selected headless tests and Debug build passed; independent review
    found no state/activation issues. Atlas verified keyboard/click lookup, translation copy/close,
    initial no-selection, empty candidates, long rows, retained selection, restart-empty and dark German
    suggestions. Narrow geometry covered headlessly; broader native matrix and timings remain TS-3.
    Evidence: `04_Exports/TypoSuggestions/Wave2/validation-notes.md`, `Checks-3.xcresult`, screenshots,
    `artifact.json`. Fresh app launched after verified normal quit; no commit/push/release.

### Wave 3 — integrated verification and trial

- [x] **TS-3: Verify performance, native interaction and prepare the exact fresh artifact.**
  - Depends on: TS-1 and TS-2 validated. External gates: Atlas ready/shared helper available for UI
    checks; absent helper blocks visual claims/handoff readiness, not independent headless measurements.
  - Owns: `04_Exports/TypoSuggestions/` evidence/builds; new headless Swift benchmark harness under
    `scripts/` if needed. Read existing `04_Exports/UIFollowUp/TypoSpike/` corpus and evidence.
    Fix findings through the owning task and rerun affected checks; do not broaden feature scope.
  - Success: A/B pass. Measure integrated Swift candidate path using the same corpus and DB identity:
    at least 20 eligible queries, connection-cold and warm, recorded hardware/hash and timing boundaries,
    median/p95/max, timeouts and suggestion parity. Count timeouts explicitly so fast discarded queries
    cannot create a misleading pass. Added work target p95 ≤50 ms; ordinary lookup/debounce and
    connection setup measured separately. No production guarantee inferred from Python spike timings.
  - Atlas: maintenance edit variants, German diacritics, ambiguous choices, ordinary-result suppression,
    ineligible/no-candidate/error states, keyboard/click/focus/accessibility, light/dark, narrow/long rows,
    clear during pending work, retained hide/reopen and real helper clipboard copy after activation.
    Clean up helper. Fresh-build handoff uses the standing authorization and newer user limits; record
    full artifact path and verified process identity. Never substitute app-hosted tests on user desktop.
  - Backpressure: A/B, retained benchmark command/raw output and Atlas screenshots/actions. If index
    probing, complete rankings or cancellation cannot meet bounds, stop/replan; do not add a fuzzy
    subsystem or weaken the zero-result gate. TS-E1 remains separate after technical validation.

  - Validated 2026-12-11: real Debug-equivalent Swift benchmark, 26 eligible queries/196 invocations,
    candidate p95 3.511 ms connection-cold and 2.757 ms warm, zero timeouts/parity failures, same DB hash.
    Setup/ordinary/debounce costs recorded separately. Fresh Debug build passed; unchanged binary allows
    reuse of 89 Wave 2 tests. Independent benchmark/harness review passed. Atlas completed real typo,
    suppression, ineligible and clipboard paths plus isolated narrow/error/pending fixtures; cleanup complete.
    Evidence: `04_Exports/TypoSuggestions/Wave3/validation-notes.md`, `Benchmark/`, screenshots and
    `artifact.json`. Exact fresh app running after verified normal quit/launch. TS-E1 trial prepared.

## Typo validation commands

Before running builds/tests, read
`/Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS/34_testing.md` and inspect startup effects.
From `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary`, regenerate with
`xcodegen generate --spec 01_Project/project.yml` after adding source files. Use unique result bundles
and logs under `04_Exports/TypoSuggestions/`; command A ran for TS-1; command B remains for later UI/integration waves.

**A — selected headless suites (SmallDictionaryChecks has no application host):**
```bash
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -configuration Debug -derivedDataPath 04_Exports/TypoSuggestions/DerivedData -only-testing:SmallDictionaryTests/SpellingSuggestionsTests -only-testing:SmallDictionaryTests/DictionaryStoreTests -only-testing:SmallDictionaryTests/FoldTests -only-testing:SmallDictionaryTests/LookupViewModelTests -only-testing:SmallDictionaryTests/LookupPresentationTests -only-testing:SmallDictionaryTests/PanelPresentationTests
```

**B — runnable Debug app:**
```bash
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug -derivedDataPath 04_Exports/TypoSuggestions/DerivedData build
```

## Typo external acceptance

Trial correction (2026-12-11): user screenshots exposed top-aligned suggestion text. Centered
text drawing in SuggestionList; Debug build and Atlas passed. Current artifact is
`04_Exports/TypoSuggestions/AlignmentFix/SmallDictionary.app`; TS-E1 remains open.

- [x] **TS-E1: User accepts the fresh native suggestion trial.** On 2026-12-13 the user confirmed the layout and keyboard flow for maintenancee → maintenance felt right. Copy and close was checked separately in the [prior build trial](docs/sessions/2026-12-12.md#resume-return-key). Depends on TS-3. Requires user
  availability. Gates final product acceptance, not earlier tasks. Verify suggestions are useful and
  explicit, placement readable and ordinary copy-and-close unchanged. E3 was accepted separately
  on 2026-12-16. Awaiting acceptance must not be reported as completed implementation.

## Typo execution log

| Task | Assignment / evidence | Boundary |
|---|---|---|
| Preparation | Inspected current service, model, panel, AppDelegate and test scheme; checked serial dependencies and ownership. Documentation only; no tests/build/Atlas run. | TS-1 ready; execution not yet requested |
| TS-1 | Fresh-context ts1_service; independent ts1_review; coordinator integration. 83 tests passed in Checks-5; Unicode ordering, Swift isolation and test-handshake findings resolved. [Evidence/handoff](docs/sessions/2026-12-11.md#resume-typo-wave-1-complete) | Wave 1 complete; stopped at user boundary. TS-2 ready. No commit/push per scope; no app build/launch. |
| TS-2 | Fresh-context ts2_ui; independent ts2_review; coordinator generation/drawing compile fix and A/B/Atlas. 89 tests passed, Debug build passed, helper screenshots/clipboard/cleanup verified. [Handoff](docs/sessions/2026-12-11.md#resume-typo-wave-2-complete) | Wave 2 complete; stopped at user boundary. TS-3 ready. No commit/push per scope. Fresh app running; TS-E1 remains open. |
| TS-3 | Fresh-context ts3_benchmark and ts3_native_harness in disjoint outputs; independent ts3_review; coordinator A/B evidence reuse/fresh build, Atlas and handoff. Benchmark target passed, native edge checks/cleanup passed. [Handoff](docs/sessions/2026-12-11.md#resume-typo-wave-3-complete) | All 3 technical tasks complete; TS-E1 pending user trial. Plan stays active. No commit/push/release; exact Wave 3 app running. |

---

# Implementation Plan — UI follow-up

**Selected scope (2026-12-11):** user approved execution of all four UI follow-up tasks.
**Progress:** 5/5 tasks complete (including the requested quick-dismiss follow-up); UF-E1/AF-E1 accepted by user; UF-E2 approved for planning on 2026-12-11.
Prior AF-1–AF-3 and AF-E1 remain complete below. E3 was accepted separately on 2026-12-16.

## UI follow-up goal and scope

Refine the approved answer-first panel and retain the current search across hide/show.
Investigate bounded offline spelling suggestions before committing to their implementation.
Source requirements: [user feedback](docs/TASKS.md#next-session-ui-follow-up-2026-12-11-user-feedback)
and [baseline layout spec](docs/specs/answer-first-layout.md).

Approved execution defaults (user requested execution after plan review):
- Replace Copy text in the existing right-hand action positions with a copy symbol in both
  exact and related results; retain target-specific accessibility labels, add tooltips, and
  show a checkmark plus accessible copied confirmation. Keep search focus and hit areas.
- Center the existing bottom action hint in PanelRootView; give the written word Return a
  subtle, slightly darker rectangular keycap. Preserve readable selected-target text and
  confirmation, including long content. No physical Enter-key outline or shortcut glyphs.
- Retain query, accepted results and valid selection in memory while the app runs. No disk
  persistence or history list. Scroll-position persistence is not an acceptance requirement;
  the selected translation must remain reachable. Clear transient copy feedback on hide.
- Escape with any nonempty raw query (including whitespace) clears query/results and keeps
  the search focused; Escape when already empty closes. Hotkey-hide, click-away and opening
  Settings hide without clearing. Restart begins empty. A cleared query cancels pending work;
  hiding may allow the current lookup to finish but must never publish an older query's result.
- Typo proposal to investigate: only after ordinary lookup returns no results, suggest up to
  three existing dictionary headwords at one edit distance (including adjacent transposition),
  without silently replacing input. Restrict the initial investigation to single words of
  4–32 folded characters. No network, new dictionaries, automatic correction or translation edits.
  This is a feasibility proposal, not an approved change to lookup ranking or UI placement.

## UI follow-up schedule and ownership

Source paths below are under `01_Project/SmallDictionary/`; test paths under
`01_Project/SmallDictionaryTests/`. Coordinator owns tracking, project generation and build outputs.

- Wave 1: UF-1 and UF-2 are independent, with disjoint ownership. UF-2 writes only a proposal
  and disposable prototype/evidence, never production sources. Parallel execution is possible
  under the execution procedure; no agents are needed for this planning turn.
- Wave 2: UF-3 follows UF-1 because both own PanelRootView and its layout/state integration.
  It does not depend on the spelling investigation or a spelling design decision.
- Wave 3: UF-4 follows UF-1 and UF-3. It validates the UI/state changes independently of UF-2.
  Completing this plan requires UF-2's recommendation, not implementation of spelling support.
- No cycles or simultaneous shared-file writers. Recheck dirty diffs before execution; preserve
  pre-existing documentation. Do not reconcile historical v1 task mirrors, commit, push or release.
- Execute via `/Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS/commands/execute.md`.
  Execution authorized by “execute please” after plan preparation. Preserve the plan’s
  no-commit/no-push/no-release scope; no new publication is authorized.

## UI follow-up tasks

### Wave 1 — visible polish and independent spelling investigation

- [x] **UF-1: Copy icons and centered Return keycap.**
  - Depends on: none. External gates: none once this proposed plan/placement is accepted.
  - Owns: `Views/ResultsList.swift`, `Views/PanelRootView.swift`,
    `Views/PanelPresentation.swift`; `PanelPresentationTests.swift` only if geometry changes.
  - Existing wiring: ResultsList builds native ResultAction buttons and calls copyTarget;
    PanelRootView derives footerText from selectedTarget and lastCopied. Preserve that contract.
  - Success: icons replace Copy text at the same locations, tooltips/accessibility name the
    exact target, copied feedback is clear, and centered footer remains readable in light/dark
    and with long translations. Use existing AppKit controls, not new SwiftUI buttons.
  - Backpressure: commands A/B below; Atlas screenshots and copy/focus check of the fresh app.

- [x] **UF-2: Establish a bounded offline spelling design.**
  - Depends on: none. External gates: none for investigation; approval of resulting behavior
    and placement gates any future production implementation.
  - Owns: new `docs/specs/offline-typo-suggestions.md`; disposable prototype and measurements
    under `04_Exports/UIFollowUp/TypoSpike/`. Read-only access to the bundled dictionary.
  - Inspect: `Services/DictionaryStore.swift`, `Services/Fold.swift`, lookup schema/indexes
    and the LookupPage definition in `Services/DictionaryModels.swift`.
  - Limit: compare at most two one-edit candidate strategies against the existing database;
    no schema migration, new production index, database download or general fuzzy-search system.
  - Success: demonstrate maintenancee → maintenance, plus deletion/substitution/transposition,
    German diacritics, ambiguous candidates, short words and ordinary exact/prefix matches.
    Specify deterministic ranking/deduplication, user activation, cancellation and no-suggestion
    behavior. Measure cold/warm candidate cost on the bundled data with recorded hardware and
    at least 20 queries. Provisional target: added suggestion work at most 50 ms at p95.
    If unavailable data or either strategy exceeds scope/budget, record evidence and a stop/replan
    recommendation; a negative feasibility result completes this investigation, not the feature.
  - Backpressure: retain runnable prototype command, dataset identity and measured outputs;
    document recommendation and proposed UI location. No performance claim without measurements.
  - Interface: decision-ready spec for a separately planned implementation task. UF-1/UF-3/UF-4
    do not consume or wait for this proposed interface.

### Wave 2 — retained search and Escape integration

- [x] **UF-3: Retain search across dismissal and unify two-stage Escape.**
  - Depends on: UF-1 (exclusive PanelRootView ownership). External gates: none after plan review.
  - Owns: `App/AppDelegate.swift`, `Panel/LookupPanelController.swift`,
    `Views/PanelRootView.swift`, `Views/SearchField.swift`, `ViewModels/LookupViewModel.swift`,
    `LookupViewModelTests.swift`; controller tests only after reviewing their startup effects.
  - Existing wiring: AppDelegate attaches onDismiss to viewModel.reset(); root Escape calls
    dismiss; the AppKit field editor leaves Escape to the responder chain. Trace all paths
    before replacing reset-on-dismiss with a distinct hide lifecycle and one Escape decision.
  - Success: retained-query rules above pass for hotkey, click-away and Settings; first Escape
    clears exactly once and stays focused, second closes; no stale results/copy feedback after
    clearing during debounce or in-flight lookup. Reopening respects current content height and
    selected-target visibility. Existing Return, arrows, Command-A and Command-Comma still work.
  - Backpressure: command A, including regression cases through the production Escape/state
    decision used by AppDelegate; command B; Atlas journey covering each dismissal route.

### Wave 3 — integrated verification

- [x] **UF-4: Validate and prepare a fresh user trial.**
  - Depends on: UF-1, UF-3. External gates: Atlas ready/shared helper available for visual checks.
  - Owns: `04_Exports/UIFollowUp/` artifacts, execution evidence and session handoff.
  - Success: scoped tests and build pass; Atlas screenshots show exact/related copy controls,
    centered keycap, long content and light/dark readability. Verify actual copy contents,
    focus, all hide/reopen routes, two-stage Escape and rapid-query cancellation. Clean up the
    helper. Fresh-build handoff follows the standing procedure and any newer user limits.
  - Backpressure: A/B and Atlas evidence. Record not-run/blocked checks explicitly. Never claim
    typo support exists from UF-2's prototype. No notarization, publication or website changes.

### Follow-up — quick dismissal (user requested 2026-12-11)

- [x] **UF-5: Copy and close with Return; dismiss on app switching; simplify results/footer.**
  - Depends on: UF-4 baseline. External gates: none for implementation; revised native trial is UF-E1.
  - User feedback: previous changes work, but wants Return to dismiss, no copy icons, Command-Tab
    dismissal, and bold selected translation in the footer. This supersedes UF-1's icon requirement.
  - Owns: AppDelegate, LookupPanelController, LookupViewModel, SearchField/PanelRootView/ResultsList/
    PanelPresentation as needed; focused view-model/geometry tests. Coordinator implemented serially
    because callbacks, copy result and dismissal must agree.
  - Result: Return copies the selected translation and closes on successful copy; with no selection
    it closes immediately. Copy failure keeps the panel open. Mouse clicks select translations.
    App activation and panel key-loss dismiss through the existing retaining hide path. Copy icons
    and reserved action-column geometry removed; footer target is bold and says Copy … and close.
  - Command-Return auto-paste explicitly deferred by user: “Keep copy-and-close only for now”.
    No permission request, input synthesis or new app-paste feature added.
  - Validation: 70 selected headless tests passed, including copy return-value assertions and
    full-width geometry. Debug build passed. Atlas verified Wartung and Wartungskosten copied to
    helper clipboard with window disappearance, empty Return close, Command-Tab close/retention,
    light/dark bold footer, removed icons and long text. Helper cleaned up.
  - Evidence: `04_Exports/QuickDismiss/Final.xcresult`, `tests.log`, `build.log`, screenshots and
    `artifact.json`; [handoff](docs/sessions/2026-12-11.md#resume-quick-dismiss-trial).
  - No commits, push, release or change to offline typo-support scope.

## UI follow-up validation commands

Planned, not run during preparation. From the repository root, inspect selected test setup and
startup effects under the master `34_testing.md` before execution. Use private pasteboards and
fixture databases; exclude PanelControllerTests from desktop runs because they show windows.
Preserve unique result bundles and raw outputs under the task-owned export directory.

**A:**
```bash
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -configuration Debug -derivedDataPath 04_Exports/UIFollowUp/DerivedData -only-testing:SmallDictionaryTests/LookupViewModelTests -only-testing:SmallDictionaryTests/LookupPresentationTests -only-testing:SmallDictionaryTests/PanelPresentationTests -only-testing:SmallDictionaryTests/FoldTests -only-testing:SmallDictionaryTests/DictionaryStoreTests
```

**B:**
```bash
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug -derivedDataPath 04_Exports/UIFollowUp/DerivedData build
```

## UI follow-up external acceptance

- **UF-E1 (passed 2026-12-11):** user replied “pass” after the UF-5 QuickDismiss trial.
  Accepted final icon-free layout, bold footer, Return copy-and-close, app-switch dismissal and
  retained search/two-stage Escape. Earlier icon requirement was superseded by UF-5.
- **UF-E2 (approved 2026-12-11):** user replied “continue” to the behavior/placement approval
  request for implementation planning. TS-1–TS-3 above retain the proposal’s ranking, bounds and
  lifecycle requirements. Production execution remains a separate next action.
- AF-E1 also passed through the combined native trial: earlier “works” feedback followed by
  explicit “pass” on the final follow-up. Historical E3 final-icon decision is unchanged.

## UI follow-up execution log

Preparation was documentation-only. Execution below was authorized subsequently on 2026-12-11.

| Tasks | Assignment | Evidence | Remaining boundary |
|---|---|---|---|
| — | Planning only | Current code and existing dirty documentation inspected; ownership/dependencies reviewed | User subsequently requested execution |
| UF-1 | Fresh-context polish agent; coordinator validation | 62 headless tests passed, Debug build passed. Atlas caught native cell title overlay; fixed custom symbol drawing and rebuilt. Light/dark, long text, focus, real clipboard Wartung and checkmark screenshots verified | Complete; no commit per selected scope |
| UF-2 | Fresh-context typo_spike agent; coordinator source/evidence review | 40 inputs; 26 eligible queries. Indexed p95 1.184 ms connection-cold / 0.940 ms warm; scan rejected (~145 ms). [Proposal](docs/specs/offline-typo-suggestions.md) | Complete investigation; UF-E2 gates production feature |
| UF-3 | Fresh-context retained_search agent; independent state_review agent; coordinator validation | 8 regression tests added; all 70 selected tests passed. Debug build passed. Independent review: no findings. Atlas confirmed both Escape stages, whitespace clear, focus, hotkey/click-away/Settings retention and selected-scroll visibility | Complete; no commit per selected scope |
| UF-4 | Coordinator owns integration/artifact/helper/handoff | Reused UF-1 visual and 70-test evidence; final light/dark/screenshots, real clipboard copy, restart-empty and helper cleanup verified. [Session evidence](docs/sessions/2026-12-11.md#ui-follow-up-execution) | Fresh artifact launched; prior PID 9288 quit normally and exit confirmed, fresh PID 74136 path/version verified. UF-E1/AF-E1/UF-E2/E3 remain open |
| UF-5 | Coordinator serial follow-up | 70 tests/Debug build/Atlas passed; [session](docs/sessions/2026-12-11.md#quick-dismiss-follow-up) | Prior PID 74136 quit normally; fresh QuickDismiss PID 3221 exact path/version verified; revised UF-E1 trial pending |

---

# Implementation Plan — Answer-first results

**Selected scope (2026-12-11):** approved layout 2; implementation planning requested.
**Progress:** 3/3 tasks complete; AF-E1 passed with final UI follow-up trial on 2026-12-11.
Unchecked tasks are pending unless explicitly marked otherwise. This section owns AF task
state; the v1 plan and its evidence below remain historical, including its open icon gate.

## Answer-first goal and references

Show exact entries prominently with individually selectable/copyable translations, followed
by compact related results. Preserve offline lookup, ranking, keyboard focus and agent behavior.

- Requirements: [Answer-first layout](docs/specs/answer-first-layout.md).
- Existing baseline: [Offline lookup](docs/specs/offline-word-lookup.md); the new spec supersedes
  only result presentation and selection/copy interaction.
- Approved browser reference (local, gitignored):
  `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/design-preview/answer-first-browser.html`.
  Requirements are recorded in the spec so this plan does not depend on that local file surviving.

## Answer-first acceptance

- Exact and related results are visibly separated without dropping either language direction.
- Selection, highlight, Return, Copy and confirmation all identify the same single translation.
- Empty, no-exact, long-content and many-result states remain usable; panel height and scroll
  anchoring reflect the rendered layout.
- Scoped automated validation and Atlas screenshots pass; user trial remains AF-E1 until performed.

## Answer-first execution schedule and ownership

- Execution authorized 2026-12-11. User confirmed the other session is finished and this checkout
  may be used. Coordinator owns Git on `feature/answer-first-layout`; remote preflight was 0 ahead/0 behind.
- Before source edits, re-read status/diffs and coordinate ownership with the other active session;
  a clean worktree is not proof that the other session has stopped. If overlap is unresolved,
  use an isolated checkout and agree integration ownership before merging work.
- Three serial waves: AF-1 establishes the selection/presentation contract; AF-2 integrates that
  contract into the visible app; AF-3 verifies the integrated result. No safe parallel code tasks:
  selection, result rendering and height/scroll behavior are tightly coupled.
- Coordinator owns tracking documents, generation of the Xcode project if needed, build/test
  directories and integration. Source roots below are relative to `01_Project/SmallDictionary/`;
  test roots are relative to `01_Project/SmallDictionaryTests/`.
- Preserve existing v1 records, icon gate, website/release work and other-session changes.
- Execute using `/Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS/commands/execute.md`.

## Answer-first tasks

### AF wave 1 — presentation and selection contract

- [x] **AF-1: Model grouped results and translation-level selection.**
  - Depends on: none. External gates: source-write ownership resolved before editing.
  - Owns: `ViewModels/LookupViewModel.swift`, new `Views/LookupPresentation.swift` if needed,
    `LookupViewModelTests.swift`, new `LookupPresentationTests.swift` if needed.
  - Interface: immutable presentation of the accepted result page (exact groups, related entries,
    flat ordered selectable targets). Target identity is language/headword + translation index;
    no-translation entries have an explicit headword fallback. Keep a compatibility adapter
    for existing row-based callers until AF-2 migrates them.
  - Exact classification uses `Fold.queryVariants` for the query that produced the accepted page
    and `Fold.fold` of the returned headword, not the live in-progress search field. Preserve store
    ordering and both directions; do not relabel an old page against a newer query during debounce.
  - Success: arrow keys traverse every translation in visual order and clamp at boundaries;
    Return copies the selected text to the injected pasteboard; new pages/reset/clear cannot
    retain invalid selection or misleading copy feedback. Query cancellation still wins races.
  - Backpressure: command A below, including fixtures for mixed directions, folded exact matching,
    no exact hit, zero translations, repeated target text, reset and query replacement.

### AF wave 2 — integrated answer-first panel

- [x] **AF-2: Render the approved layout and wire all interactions.**
  - State: implemented and validated with focused tests, builds and Atlas screenshots/interactions.
  - Depends on: AF-1's accepted presentation/target contract. External gates: none beyond shared
    source ownership; visual placement was approved in the browser preview.
  - Owns: `Views/ResultsList.swift`, `Views/PanelPresentation.swift`, `Views/PanelRootView.swift`,
    result control wrappers under `Views/`, `ViewModels/LookupViewModel.swift` (adapter removal),
    `PanelPresentationTests.swift`; touch `Views/SearchField.swift` or
    `Panel/LookupPanelController.swift` only where integrated sizing/focus wiring requires it.
  - Interface: existing root → search callbacks → view model flow stays intact; grouped result
    layout and height calculation share metrics; scroll anchors use individual target identities.
  - Placement: replace the body/row components of ResultsList; put the compact action footer
    below results in PanelRootView; keep the existing search and settings row at the top.
  - Success: exact answer has a headword/direction heading and distinct translation rows with
    visible Copy actions. Related entries retain aligned columns. No empty section headers.
    Selection changes on translation activation; Copy/Return copies only that translation and
    confirms it. Search remains ready for typing. Use AppKit-backed controls, semantic colors,
    accessible labels and spelled-out shortcut names. No decorative preview labels/dot grid.
  - Start from the approved 640-point-wide reference, adapt height to content/screen, and retain
    idle collapse. Long text must remain recoverable and must never overlap actions/footer;
    avoid arbitrary ellipses that conceal differences between translations.
  - Remove the temporary row-selection adapters only after all callers/tests migrate. Whole-entry
    copy may remain an internal API; no ambiguous whole-entry Copy action in this layout.
  - Backpressure: commands A and B below, plus inspect fresh app via Atlas before claiming visual
    correctness. Final screenshot/journey evidence belongs to AF-3.

### AF wave 3 — integrated verification and handoff

- [x] **AF-3: Verify behavior, visual states and produce a trial artifact.**
  - State: validated. User authorized helper-global summon; subsequent actions targeted the exact
    panel window. Six screenshots preserved in `04_Exports/AnswerFirst/`. Helper cleanup complete;
    fresh user-desktop artifact launched and path/version verified. User acceptance remains AF-E1.
  - Depends on: AF-2. External gates: Atlas ready and shared helper available for visual evidence.
  - Owns: validation evidence under `04_Exports/AnswerFirst/`, execution log and handoff notes;
    fixes return to their source owner and invalidate only affected checks.
  - Success: commands A/B pass with actual logs; scoped regression checks cover ranking/folding
    and changed selection/geometry; Atlas verifies exact/related layout, long/many results,
    selection/copy feedback, focus, light/dark readability and panel bounds. Preserve the fresh
    app path/identity and screenshot evidence, close the helper app, then hand off under the
    authorized fresh-build procedure (respect newer keep-running/no-control limits).
  - Do not run all tests blindly: `PanelControllerTests` summons real windows. The inspected
    `SmallDictionaryChecks` target is unhosted, but that alone does not make every test headless.
    Use private pasteboards, fixture DBs and explicitly selected headless suites; inspect setup
    before adding any suite. No user's desktop clicks/keys/clipboard changes.
  - Backpressure: A/B plus Atlas screenshot and observable copy/focus evidence; log passes,
    failures, blocked states and not-run cases separately. No release/notarization/upload in scope.

### Planned validation commands (not run during planning)

Run from `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary` after rechecking startup effects
per the master's `34_testing.md`. Use a task-owned derived-data directory; never clean another run.

**A — selected headless behavior/geometry suites** (include LookupPresentationTests if introduced):

```bash
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -configuration Debug -derivedDataPath 04_Exports/AnswerFirst/DerivedData -only-testing:SmallDictionaryTests/LookupViewModelTests -only-testing:SmallDictionaryTests/PanelPresentationTests -only-testing:SmallDictionaryTests/FoldTests -only-testing:SmallDictionaryTests/DictionaryStoreTests
```

**B — runnable Debug app:**

```bash
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug -derivedDataPath 04_Exports/AnswerFirst/DerivedData build
```

If the generated project lacks newly added files, coordinator regenerates from
`01_Project/project.yml` after reconciling its current diff. Retain raw output/exit status and
use a unique result bundle for each test run. Atlas procedure comes from the installed atlas skill.

## Answer-first external checks

- [x] **AF-E1: User acceptance of the fresh native panel.**
  - Passed 2026-12-11: user confirmed “works” and then “pass” after final UF-5 follow-up.
    Earlier feedback and evidence below are retained chronologically.
  - Feedback 2026-12-11: user says layout is “better”, supplied screenshots and requested four
    follow-ups logged in [TASKS](docs/TASKS.md#next-session-ui-follow-up-2026-12-11-user-feedback).
    This is positive visual feedback, not explicit confirmation of the entire acceptance journey.
    Keep this gate open; completed AF-1–AF-3 evidence remains valid. No new implementation now.
  - Depends on: AF-3. Requires: user trial; browser-preview approval is not native-app acceptance.
  - Owns: recorded user result. Gates final layout acceptance, not independent code/test work.
  - Finite trial: summon and search maintenance; choose Wartung then Unterhalt with arrow keys;
    Return copies exactly the chosen text; Copy does the same; related translations are individually
    reachable; search a German word and a query with no exact result; clear/retype and dismiss.
    Pass when hierarchy/size are acceptable and these interactions behave as specified.
  - While unavailable: retain validated artifact/evidence and report acceptance pending.

## Answer-first execution log

| Tasks | Assignment / serial reason | Evidence | Commit / exception | Next action |
|---|---|---|---|---|
| Planning | Coordinator; coupled source/selection/geometry changes | Source and test-configuration inspection; no tests/builds run | No commit requested | AF-1 ready after execution request and source-ownership check |
| AF-1 started | Fresh-context agent `af1`; serial dependency contract first | User resolved other-session ownership; selected tests use unhosted support framework/private pasteboards | Feature branch created | Implement then validate AF-1 |
| AF-1 | Agent implementation, coordinator diff review and test run | 56 tests passed, `04_Exports/AnswerFirst/AF1-retry.xcresult`; initial sandbox compiler failure retained in af1-tests.log | Commit grouped with AF-2 integration | AF-2 assigned to fresh-context agent; independent state review in parallel |
| AF-2 / AF-3 | Fresh-context `af2`, independent `af2_review`, coordinator integration | 62 focused tests passed in AF-final.xcresult; final Debug build succeeded; both independent reviews found no actionable defects. Details: `04_Exports/AnswerFirst/validation.md` | Source checkpoint on feature branch; native acceptance not claimed | Helper-only global summon approval pending; helper app closed and cleanup empty. AF-E1 remains open |
| AF-2 / AF-3 resumed | Coordinator after user approved helper summon | Atlas verified light/dark, exact/prefix/mixed directions, wrapping, keyboard scrolling, helper clipboard reads, copy feedback and typing focus. Accessibility names fixed and rechecked. Final build passed. | Initial checkpoint 51da95b; follow-up validation commit | 3/3 tasks; AF-E1 user trial pending. Helper cleaned, prior user instance gracefully quit and fresh artifact running |

---

# Historical implementation plan — SmallDictionary v1

> **Persists across sessions.** Execute using the shared `commands/execute.md` procedure.
> Repair scheduling errors while preserving task IDs, completed evidence and approved scope.
> Task state/evidence is authoritative here; TASKS links here and holds backlog/inbox.

**Progress:** 13/13 — v1.0.0 released 2026-12-10 (notarized DMG with placeholder icon). E1 and E2 met. E3 accepted 2026-12-16 for the next release.
**Task states:** unchecked = pending / implemented-unverified / blocked (name gate);
checked = complete with required evidence.

## Goal
Ship SmallDictionary v1: a LaunchAway-style non-sandboxed macOS 15 agent app where a
user-assignable global hotkey (default Option-Space) opens a small panel for instant,
fully offline German↔English word lookup over a bundled 24.5 MB merged WikDict database.

Journey: user presses hotkey anywhere → types a word → ranked translations appear as they
type → Escape hides the panel; identical behavior with networking disabled; DMG exports
signed and notarized like LaunchAway.

## Acceptance Criteria
From `docs/specs/offline-word-lookup.md` (authoritative):
- [ ] Hotkey (default Option-Space, user-assignable) shows a focused floating panel; no Dock icon.
- [ ] German or English input returns ranked translations (exact → prefix → substring), both directions, no mode switch.
- [ ] "strasse"/"STRASSE" finds "Straße" (fold column); results capped at 50; stale queries cancelled; lookups < 50 ms after keystroke.
- [ ] Escape/hotkey hides panel; app stays resident; zero network calls ever.
- [ ] Copy result with confirmation; empty/no-match/missing-DB states handled.
- [ ] About credits WikDict/Wiktionary CC-BY-SA 4.0.
- [ ] Release DMG Developer-ID signed, notarized, passes `spctl` + `stapler validate`.

## Specs
- `docs/specs/offline-word-lookup.md` — v1 requirements (status: Approved; open questions resolved 2026-12-08)

## Researched interfaces (established before dispatch)

**Fold algorithm** (build time in SQL, runtime in Swift — must produce identical output):
`fold(s) = s.lowercased().folding(.diacriticInsensitive)` then `ß` → `ss` (ä→a, ö→o, ü→u
via diacritic folding). Query side adds a second pass collapsing `ae→a, oe→o, ue→u` in user
input only (never in DB — verified: folding ä→ae in the DB breaks "uber"→"über").

**Bundled database** (verified built at /tmp/dict_lean.sqlite3 by research, 2026-12-08):
```sql
CREATE TABLE lookup (
  lang TEXT NOT NULL,          -- 'de' (from de-en.simple_translation) | 'en' (from en-de)
  written_rep TEXT NOT NULL,   -- display headword
  fold TEXT NOT NULL,          -- folded key
  trans_list TEXT NOT NULL,    -- pipe-separated translations
  max_score REAL, rel_importance REAL
);
CREATE INDEX idx_lookup_fold ON lookup(fold, lang, max_score DESC);
```
275,549 rows, 24.5 MB VACUUM'd; no sense table in v1 (is_good filtering not needed —
max_score already ranks); no FTS5 in v1 (early-exit LIKE tier stays under the 50 ms budget;
FTS is a documented later optimization at +13 MB).

**Query tiers** (measured): exact `fold = :q` (0.14 ms) and prefix range
`fold >= :q AND fold < :q || X'FF'` (0.04 ms) every keystroke; substring
`fold LIKE '%'||:q||'%' ORDER BY max_score DESC LIMIT 50` early-exit (typically 3–85 ms)
only when tiers 1–2 return too few results. Do NOT use prefix LIKE (45 ms — BINARY index
can't serve it).

**Hotkey binding:** `HotKeyBinding(keyCode: UInt32, modifiers: UInt32 Carbon masks)`;
default `optionKey + kVK_Space (49)` = Option-Space (free of default system conflicts;
Spotlight is Cmd-Space, input-source switching is Ctrl-Space). Store in UserDefaults
(`hotKeyCode`, `hotKeyModifiers`). Non-sandboxed ⇒ Option-only registration works on
macOS 15 (the Cmd/Ctrl requirement in LaunchAway's `HotKeyService.isValid` exists for
sandboxed apps — relax it; keep status-error surfacing, fallback to default on failure,
silent-conflict caveat documented: `RegisterEventHotKey` returns noErr even when another
app holds the combo).

**LaunchAway patterns to port** (verified macOS-15-safe by research; no `@available` needed):
Carbon `RegisterEventHotKey` with non-capturing `EventHandlerUPP` + `Unmanaged` context box
(`import Carbon.HIToolbox`, not bare `Carbon`); `NSPanel` subclass with
`[.borderless, .nonactivatingPanel]` set at init, `canBecomeKey = true`, `.floating` level,
`[.canJoinAllSpaces, .fullScreenAuxiliary]`; `makeKeyAndOrderFront` without
`NSApp.activate`; click-away dismissal via global mouse monitor; Escape via
`.onKeyPress`; XcodeGen `project.yml` as project source of truth; manual Developer ID
signing + hardened runtime, no sandbox; release chain from LaunchAway `scripts/release.sh`.

**App settings/persistence:** `AppSettings` (`@Observable @MainActor`) singleton mirroring
LaunchAway `Model/AppSettings.swift`, `onHotKeyChange` callback → rebind.

## Execution schedule and ownership
- Execution scope/limits: plan approved 2026-12-08; execution not yet requested. No
  publishing, App Store, Sparkle, or design-system work in v1.
- Coordinator-owned files/resources: `01_Project/project.yml`, Xcode project generation,
  `App/AppDelegate.swift` graph wiring, build/test runs, git, shared `Resources/`.
- Interfaces to establish before dispatch: fold spec, DB schema, query tiers,
  `HotKeyBinding`, `PanelController.summon()/dismiss()`, `DictionaryStore.lookup(_:) async -> LookupPage`, all specified above and in each task's contract.

## Tasks

### Wave 1 — project scaffold (coordinator; single task: creates the shared build resource every later task compiles against)

- [x] **1.1**: XcodeGen scaffold → `01_Project/project.yml`, `01_Project/SmallDictionary/App/AppDelegate.swift`, `Resources/Info.plist`
  - Depends on / external gates: none
  - Owns: `01_Project/project.yml`, `App/`, `Resources/Info.plist` (LSUIElement true, `NSApp.setActivationPolicy(.accessory)`)
  - Interface: targets `SmallDictionary` (app) + `SmallDictionaryTests`; Debug/Release; macOS 15.0; Swift 6; `DEVELOPMENT_TEAM = FDMSRXXN73`; hardened runtime; no sandbox; bundle id `com.lucesumbrarum.SmallDictionary`; source folders `App/ HotKey/ Panel/ Model/ Services/ ViewModels/ Views/ Settings/ Resources/`
  - Success: `xcodegen generate` then `xcodebuild -scheme SmallDictionary -configuration Debug build` succeeds; app launches with no Dock icon
  - Backpressure: the two commands above, run from `01_Project/`
  - **Complete 2026-12-08:** xcodegen 2.46 generated `SmallDictionary.xcodeproj` (targets: SmallDictionary, SmallDictionaryTestSupport, SmallDictionaryTests; schemes: SmallDictionary, SmallDictionaryChecks). Debug build succeeded; `SmallDictionaryChecks` test suite passed (ScaffoldSmokeTests 1/1); Release build succeeded (`CODE_SIGNING_ALLOWED=NO` pending release credentials — full Developer ID signing exercised in 5.2). Built Info.plist verified: `LSUIElement=true`, `CFBundleIdentifier=com.lucesumbrarum.SmallDictionary`, `LSMinimumSystemVersion=15.0`. App launched from the fresh artifact, ran with no Dock icon/window, quit cleanly on SIGTERM (PID 44239). Generated `.xcodeproj` gitignored like LaunchAway (`project.yml` is source of truth).

### Wave 2 (parallel — disjoint ownership; all depend on 1.1)

- [ ] **2.1**: Dictionary data pipeline → `scripts/fetch-dictionary.sh`, `scripts/build-dictionary.sql`, `scripts/make-fixture.sh`
  - Depends on: 1.1
  - External gates: none (network at build time only)
  - Owns: `scripts/`, output `Resources/Dictionary.sqlite3` (gitignored) + `SmallDictionaryTests/Fixtures/fixture.sqlite3` (tiny committed fixture, ~50 rows incl. Straße/Haus/house/über)
  - Interface: DB schema + fold spec above; `make-fixture.sh` applies the identical fold SQL to the fixture
  - Success: fetch script downloads both WikDict DBs (pinned URLs, `sqlite/2/`), builds the 24.5 MB merged DB (275,549 rows), VACUUMs, `PRAGMA integrity_check` ok; fixture builds; row counts verified
  - Backpressure: `scripts/fetch-dictionary.sh && sqlite3 Resources/Dictionary.sqlite3 "SELECT COUNT(*) FROM lookup;"` → 275549
  - **Complete 2026-12-08 (agent data-pipeline):** `fetch-dictionary.sh` (idempotent, ~25 s) + `build-dictionary.sql` + `make-fixture.sh` + `scripts/README.md`. Verified: 275,549 rows (147,113 de + 128,436 en), 23.3 MB after VACUUM, `integrity_check` ok. Fixture reuses the import SQL's core block verbatim (schema diff identical); fold cross-checked against an independent implementation over all 275,549 headwords — 0 mismatches. Timings: exact 0.02–0.34 ms, prefix 0.03–0.16 ms, substring 6.2–8.6 ms. Coordinator independently re-verified row count, sanity rows (haus/strasse/house), integrity, fixture (46 rows, Straße present). Data-quality findings: SQLite `lower()` is ASCII-only (explicit capital-diacritic replaces needed); invisible-char debris stripped by fold; WikDict headword noise (HTML/wiki remnants) noted to TASKS Inbox.

- [ ] **2.2**: Hotkey service + app settings + recorder UI → `HotKey/`, `Model/AppSettings.swift`, `Settings/HotKeyRecorderView.swift`
  - Depends on: 1.1
  - External gates: none
  - Owns: `HotKey/HotKeyService.swift`, `HotKey/HotKeyFormatter.swift`, `HotKey/HotKeyError.swift`, `Model/AppSettings.swift`, `Settings/HotKeyRecorderView.swift`, `HotKey/HotKeyServiceTests.swift`
  - Interface: `HotKeyService.register(_:onPress:) throws` with relaxed validation (any modifier incl. option-only; reject no-modifier and function keys), `AppSettings.hotKeyBinding` with `onHotKeyChange`, binding persisted per spec; recorder = local NSEvent keyDown monitor, Esc cancels
  - Success: registration with Option-Space succeeds in a test host; fallback-to-default on failure; unit tests for validation/formatting/persistence
  - Backpressure: `xcodebuild test -only-testing:SmallDictionaryTests/HotKeyServiceTests`
  - **Complete 2026-12-08 (agent hotkey):** Ported LaunchAway's HotKeyService/AppSettings/recorder with required changes: default Option-Space (`optionKey` + kVK_Space 49); validation relaxed for option-only (non-sandboxed) but structural (rejects no-modifier and modifier-key codes); `HotKeyBinding.normalized` strips insignificant masks; spelled-out formatter ("Option-Space") per house rule; AppKit-backed recorder button; defaults-injectable `AppSettings` for tests; signature `'SDct'`. 57 tests (HotKeyService 20, HotKeyBinding 28, AppSettings 9) pass; no real hotkey registered in tests. API for wave 4: `register(_:onTrigger:)`, `rebind(_:onTrigger:)`, `unregister()`, `AppSettings.shared.onHotKeyChange` (see plan interfaces + agent report in session log).

- [ ] **2.3**: Panel shell → `Panel/LookupPanel.swift`, `Panel/LookupPanelController.swift`, `Views/PanelRootView.swift`
  - Depends on: 1.1
  - External gates: none
  - Owns: `Panel/`, `Views/PanelRootView.swift` (placeholder content)
  - Interface: `PanelController.summon()` (position near mouse, top-third like LaunchAway), `dismiss()`, `onDismiss` callback; borderless nonactivating NSPanel per LaunchAway pattern; click-away monitor; `acceptsFirstMouse` hosting view
  - Success: panel shows/hides programmatically in manual run; no activation steal (frontmost app keeps focus when panel opens via test harness)
  - Backpressure: `xcodebuild build` + `SmallDictionaryTests/PanelControllerTests` (summon/dismiss state machine)
  - **Complete 2026-12-08 (agent panel):** `LookupPanel` (borderless nonactivating NSPanel, canBecomeKey, floating, all-Spaces), `LookupPanelController` (summon near-mouse top-third, `makeKeyAndOrderFront`, click-away monitor with deinit safety net, guarded idempotent `dismiss()` firing `onDismiss` once, `toggle()`), `VisualEffectView` backdrop, `PanelRootView` placeholder (480×320). 6 tests pass (no duplicate panel/monitor on re-summon, dismiss/toggle/deinit semantics; monitor-teardown RunLoop pump for the nonisolated-deinit hop). API for wave 4: `summon()`, `dismiss()`, `toggle()`, `isVisible`, `onDismiss`.

### Wave 3 (parallel — disjoint ownership; consume wave 2 interfaces)

- [x] **3.1**: Lookup engine → `Services/Fold.swift`, `Services/DictionaryStore.swift`, `Services/DictionaryModels.swift`
  - Depends on: 2.1 (fixture + schema)
  - External gates: none
  - Owns: `Services/`, `SmallDictionaryTests/FoldTests.swift`, `SmallDictionaryTests/DictionaryStoreTests.swift`
  - Interface: `DictionaryStore` actor, `lookup(_ query: String) async -> LookupPage` with tier results + `lang` labels, cap 50, `LookupResult {lang, headword, translations: [String], maxScore, relImportance}`; opens DB `SQLITE_OPEN_READONLY`
  - Success: FoldTests prove Swift fold ≡ SQL fold (incl. Straße→strasse, STRASSE, Häuser, über/uber, ae/oe/ue second pass); DictionaryStoreTests against fixture cover exact/prefix/substring tiers, both directions, cap, missing-DB error
  - Backpressure: `xcodebuild test -only-testing:SmallDictionaryTests/FoldTests -only-testing:SmallDictionaryTests/DictionaryStoreTests`
  - **Complete 2026-12-08 (agent lookup-engine):** `Fold` (fold ≡ SQL fold over all 46 fixture rows; query variants = plain + digraph-collapsed, so `queue` still exact-matches while `ueber` finds `über`), `DictionaryStore` actor (exact → prefix-range `CAST(?1 || X'FF' AS TEXT)` → substring-only-below-10-hits, both variants deduped, cap 50, `SQLITE_OPEN_READONLY` + schema probe; missing/unreadable/corrupt DB → `.databaseUnavailable(reason)`, never crash/empty). 29 tests (Fold 8, DictionaryStore 21) pass; per-tier failure logged, other tiers answer; cancellation checked between tiers. API for 3.2/4.1: `DictionaryStore(databaseURL:)` / `DictionaryStore()` (bundled), `LookupPage {results, state}`, `LookupState {results, noMatch, databaseUnavailable(reason)}`.

- [ ] **3.2**: Search UI + view model → `ViewModels/LookupViewModel.swift`, `Views/SearchField.swift`, `Views/ResultsList.swift`, `Views/EmptyStateView.swift`
  - Depends on: 3.1, 2.3
  - External gates: none
  - Owns: `ViewModels/`, `Views/SearchField.swift`, `Views/ResultsList.swift`, `Views/EmptyStateView.swift`
  - Interface: `LookupViewModel` (`@MainActor @Observable`): debounce ~50 ms, task cancellation of stale queries, results publishing, copy-to-pasteboard with confirmation, empty/no-match/missing-DB states; `SearchField` = NSTextField wrapper (house rule: AppKit controls), results list display-only SwiftUI
  - Success: typing in the panel shows tiered results; stale-query cancellation proven by unit test (rapid input changes → only final query's results published); copy works
  - Backpressure: `xcodebuild test -only-testing:SmallDictionaryTests/LookupViewModelTests`
  - **Complete 2026-12-08 (agent search-ui):** `LookupViewModel` (`@MainActor @Observable`): injectable 50 ms debounce sleep, per-keystroke task cancellation with a synchronous main-actor guard so a stale page can never land after cancellation, phases idle/results/noMatch/databaseUnavailable, copy-to-injectable-pasteboard with "Copied" feedback (self-fading), `reset()` for re-summon. `SearchField` (NSTextField wrapper, live typing, no Escape interception, external-reset sync), `ResultsList` (display-only rows, per-translation + whole-result copy via click targets that never steal first responder), `EmptyStateView` (3 states, DB error never shown as "no results"). 13 tests pass with a scripted sleeper (no real-sleep flakiness) and private `NSPasteboard.withUniqueName()` (user clipboard never touched); stale-cancellation proof pins the in-flight interleaving. `LookupResult` now `Identifiable`. Composition contract for 4.1 in agent report.

- [ ] **3.3**: Settings + About → `Views/SettingsView.swift`, `Views/AboutView.swift`, `Settings/SettingsWindowController.swift`
  - Depends on: 2.2 (recorder)
  - External gates: none
  - Owns: `Views/SettingsView.swift`, `Views/AboutView.swift`, `Settings/SettingsWindowController.swift`
  - Interface: gear button in panel opens standard window with hotkey recorder (from 2.2) + About with WikDict/Wiktionary CC-BY-SA 4.0 attribution (link to license + wikdict.com); controls via AppKit wrappers
  - Success: recorder rebinding changes the live hotkey; attribution visible
  - Backpressure: manual verification step in 5.1 covers it (no unit tests for window UI)
  - **Complete 2026-12-08 (agent settings-about):** `SettingsWindowController` (single reused NSWindow, `isReleasedWhenClosed = false`, idempotent `show()` with `NSApp.activate()` so the LSUIElement app can key the window, `hide()`/`toggle()`, Escape → `performClose`), `SettingsView` ("Lookup shortcut" with `HotKeyRecorderView` as-is + AppKit-backed "Reset to Default (Option-Space)"), `AboutView` (version from bundle; WikDict/Wiktionary CC-BY-SA 4.0 attribution prose + links to license and wikdict.com; links only open on click, no network). App target builds clean (zero warnings in new code); test-support framework compiles the files (build-for-testing). Live-rebind wiring (recorder → `AppSettings.shared.hotKeyBinding` → `onHotKeyChange` → AppDelegate) is task 4.1; manual window verification in 5.1.

### Wave 4 (serial integration — coordinator)

- [ ] **4.1**: App graph integration → `App/AppDelegate.swift`, `Views/PanelRootView.swift`
  - Depends on: 2.2, 2.3, 3.1, 3.2, 3.3
  - External gates: none
  - Owns: `App/AppDelegate.swift`, `Views/PanelRootView.swift`, `Panel/LookupPanelController.swift` (final wiring only)
  - Interface: hotkey → summon → LookupViewModel reset; Escape/hotkey toggle; click-away dismiss; settings window from panel; missing-DB banner path; teardown in `applicationWillTerminate` (nonisolated deinit rule from LaunchAway)
  - Success: full journey works: hotkey → type → results → copy → Escape → hotkey again; app keeps running, no Dock icon
  - Backpressure: `xcodebuild build` + full test suite + manual journey in 5.1
  - **Complete 2026-12-08 (coordinator, per plan):** `AppDelegate` owns the lazy runtime graph: `LookupViewModel(store: DictionaryStore())` → `PanelRootView(viewModel:onEscape:onOpenSettings:)` → `LookupPanelController(content:)`; `onDismiss = viewModel.reset()` (fresh state per summon); hotkey registered from `AppSettings.shared.hotKeyBinding` with logged fallback to Option-Space on failure, `onHotKeyChange` re-registers; panel gear button → `SettingsWindowController.show()` + panel dismiss; Escape via `.onKeyPress(.escape)` at panel-root level; `applicationWillTerminate` unregisters the Carbon hotkey + dismisses panel. `PanelRootView` keeps parameterless construction (default args) so `LookupPanelController()` and the panel tests are unchanged. Full suite 106/106 green; Debug + Release builds clean. **Manual journey verification deferred to 5.1 per plan (backpressure); real Carbon registration and focus behavior unverified by tests by design.**

- [ ] **4.2**: Placeholder app icon → `Resources/Assets.xcassets/AppIcon.appiconset`
  - Depends on: 1.1 (asset catalog) only
  - External gates: E3 (final branding decision replaces it)
  - Owns: `Resources/Assets.xcassets/AppIcon.appiconset`
  - Success: app shows a distinctive placeholder icon (not blank/generic); DMG looks intentional
  - Backpressure: `xcodebuild build` + visual check in 5.1
  - **Complete 2026-12-08 (coordinator, per plan):** Generated headlessly (CoreGraphics script): indigo→teal gradient squircle with white "a" + teal umlaut dots (nod to the diacritic-fold feature). Full legacy 10-size set (16→512 @1x/@2x, LaunchAway-style Contents.json — this toolchain rejects the single-size `universal`/`macos` format with "unassigned child" warnings). AppIcon warning gone from Debug + Release builds; compiled `AppIcon.icns` verified in the bundle (full iconset via `iconutil`). Visual check in 5.1. E3 still gates the final branding.
  - **Reworked 2026-12-10:** the wave-4 icon rendered its glyph upside down and clipped (never visually checked). Replaced by `scripts/make-icon.swift` (committed, reproducible): macOS-grid 824 pt rounded tile with shadow, indigo→teal gradient, white SF Pro Rounded "ä" centered on ink bounds; all 10 sizes regenerated and checked by eye (256 and 32 px).

### Wave 5 (verification + release)

- [x] **5.1**: Full verification pass
  - Depends on: 4.1, 4.2
  - External gates: none
  - Owns: verification evidence in `docs/sessions/`
  - Success: clean Debug + Release builds; all tests green; **offline check**: Mac networking disabled, full journey (hotkey, both directions, "strasse"→Straße, copy, settings persistence across relaunch) passes; lookup latency feels instant (spot-check 20 queries); no network APIs anywhere (grep for network frameworks = none, no `Network`, `URLSession`, `CFNetwork`)
  - Backpressure: documented command outputs + checklist in session log
  - **Automated pass complete 2026-12-08 (coordinator); manual journey handed to user (E1 trial):**
    - `xcodegen generate`; Debug clean build SUCCEEDED; Release clean build SUCCEEDED (`CODE_SIGNING_ALLOWED=NO`, signing exercised in 5.2); full suite **106/106** in 1.45 s (`SmallDictionaryChecks`, headless — `TEST_HOST` empty).
    - Network grep over all Swift sources: **0 matches** (`URLSession|CFNetwork|import Network|NWPath|NSURL…|URLCache`); `otool -L` on the Release binary (both archs): no network framework linked (Foundation/AppKit/Carbon/CoreGraphics/SwiftUI/libsqlite3/swift runtime only).
    - Latency spot check, 20 everyday queries against the bundled 24.5 MB DB with the app's tier SQL: exact+prefix all ≤ 0.36 ms (most < 0.1 ms); substring tier (only reached when tiers 1–2 return < 10 hits) worst case 72 ms (`uber`), 62 ms (`strassenbahn`) — consistent with the plan's documented 3–85 ms substring profile.
    - Fresh Debug artifact preserved at `04_Exports/Wave5-DD/SmallDictionary.app` (25 MB; DB 24.5 MB + AppIcon.icns + Assets.car; version 1.0 build 1; debug-dylib SHA-256 `f2f68cf4…80805`); launched per standing handoff authorization, running executable verified (PID 12444, path = preserved artifact), left running for the user trial.
    - **Pending (user manual, no desktop control in this session):** journey with networking off (hotkey, both directions, strasse→Straße, copy, settings persistence across relaunch), icon visual check. Checklist in the wave-5 session log; these merge into the E1 trial. Task stays unchecked until the user confirms.
    - **User trial confirmed 2026-12-10 (Wave6d build):** journey functional (2026-12-08), restyle look, arrow-key selection, Command-A, Command-Comma (settings) and Command-W (close settings) all confirmed working. Offline guarantee rests on the static evidence above (no network API or framework); the placeholder-icon visual check moves to E3.

- [x] **5.2**: Release pipeline → `scripts/release.sh`
  - Depends on: 5.1
  - External gates: E2 (notarytool keychain profile + Developer ID cert available)
  - Owns: `scripts/release.sh` (adapted from LaunchAway: xcodegen → archive → export Developer ID → codesign verify → DMG → notarytool submit → stapler), no Sparkle
  - Success: unsigned-app `spctl -a -t exec` rejected before signing, accepted after signing+stapling; DMG built
  - Backpressure: `spctl -a -vvv` and `stapler validate` outputs retained
  - **Implemented 2026-12-08 (coordinator); run blocked on E2 + 5.1 manual completion:**
    - `scripts/release.sh` written: trimmed LaunchAway port (no Sparkle/appcast machinery), plus a preflight that the bundled `Dictionary.sqlite3` exists in the exported app. `bash -n` OK; shellcheck not installed. One-time notarytool setup documented in the script header.
    - E2 evidence: Developer ID Application cert present in login keychain (`…FDMSRXXN73`); **no notarytool keychain profile on this Mac** (`LaunchAway` profile missing — profiles are per-Mac; `security dump-keychain` shows no notary items). Needs one-time `xcrun notarytool store-credentials SmallDictionary …` (App Store Connect API key, 99-AUTH).
    - "Before signing" Gatekeeper evidence captured: unsigned Release app `spctl -a -t exec -vvv` → **rejected (exit 3, "no usable signature")**.
    - The archive→notarize run waits for 5.1's manual verification (plan dependency) and the E2 profile.

### Wave 6 (launcher-style panel restyle — user-approved scope, 2026-12-08)

  - **Complete 2026-12-10 (coordinator):** `NOTARY_PROFILE=Manifest BUILD_NUMBER=1 scripts/release.sh 1.0.0` → `04_Exports/SmallDictionary-1.0.0.dmg` (12.8 MB, SHA-256 `dad54f86…88a454`). Notary submission `54fbb10e-211b-4d58-8bb3-65063faf5df2` Accepted, stapled (`stapler validate` OK); `spctl` on DMG and on the mounted app: accepted, Notarized Developer ID; app Hardened Runtime flag set, version 1.0.0 build 1; shipped AppIcon.icns visually checked. First attempt stopped mid-archive (nothing submitted) to fix the placeholder icon (see 4.2).
- [x] **6.1**: LaunchAway-style panel restyle + keyboard navigation
  - Depends on: 4.1 (panel graph)
  - External gates: none (E3 icon/branding unaffected; panel chrome only)
  - Owns: `SearchField.swift`, `PanelRootView.swift`, `ResultsList.swift`, `EmptyStateView.swift`, `LookupPanelController.swift`, `LookupViewModel.swift` (selection state), matching tests
  - Scope (user-confirmed): (a) flat launcher search row — borderless large type, magnifying-glass glyph left, small inline gear, no bezel/focus ring; (b) 1px divider between search row and results; (c) restyled result rows — larger headword, rounded hover + keyboard-selection fill, hidden scrollbars; (d) Spotlight-style panel that grows/shrinks with content (capped, then scrolls), top edge anchored; (e) keyboard navigation — arrow keys move selection, Return copies the selected row's first translation; existing click-a-translation-to-copy behavior preserved.
  - Success: full suite green (updated + new tests: height math, selection move/clamp/reset, confirm-copy, controller resize); clean Debug build; fresh build handed off for user visual acceptance.
  - Backpressure: `xcodebuild build` + full test suite + user visual check of the restyled panel
  - **Complete 2026-12-08 (coordinator, serial wave — all five files interlock, no parallel ownership):**
    - Flat search row: borderless 20pt `NSTextField` (no bezel/fill/ring) between a magnifying-glass glyph and a quiet secondary-tinted gear; idle collapses the panel to the bare 56pt bar. Arrows/Return reach the results selection through the field editor's `doCommandBy:` (`moveUp:`/`moveDown:`/`insertNewline:`) — the reliable AppKit path; Escape unchanged at panel-root level.
    - Rows restyled to fixed `PanelPresentation` metrics (pure height math, new file): rounded accent selection fill, quieter label-color hover fill, hidden scroll indicators, scroll-to-selected on keyboard moves; per-translation click-to-copy and whole-row "Copy" preserved.
    - Controller: content-driven height (new `setContentHeight`, top-edge anchored, clamped to the visible frame — ceiling cap added after the new oversized-panel test caught the two edge clamps fighting); `PanelHeightRelay` buffers the first height report until the controller exists (wired in AppDelegate). noMatch → compact 40pt row; databaseUnavailable → 96pt message block.
    - View model: `selectedIndex` with clamped moves, reset on every new page and on `reset()`; `confirmSelection()` copies the highlighted row's first translation (whole result when it has none).
    - Full suite **121/121** green in 2.13 s (was 106; +15: PanelPresentation 7, controller resize 3, view-model selection 5); clean Debug build, zero warnings; Release build (`CODE_SIGNING_ALLOWED=NO`) green. One test-run bug fixed (selector scope) and one real defect caught by the new tests (oversized-panel clamp).
    - Fresh Debug artifact preserved at `04_Exports/Wave6-DD/SmallDictionary.app` (26 MB; version 1.0 build 1; debug-dylib SHA-256 `abe18c9a…72fb9ac`); per standing handoff authorization the identified Wave-5 instance (PID 12444) was quit gracefully (SIGTERM, confirmed exited), the fresh artifact launched and verified running (PID 27895, path = preserved artifact).
    - **User visual acceptance of the restyle confirmed 2026-12-10** (with the Command-A/Comma/W follow-ups, Wave6d build).

## External checks

- [x] **E1**: User acceptance of the full journey on the user's Mac
  - Depends on: 5.1
  - Requires: fresh build handed off per app-handoff procedure; user trial with networking off
  - Gates: spec acceptance criteria; overall v1 completion
  - Success / verification: user confirms hotkey default comfort, result quality (everyday words), copy behavior
  - While unavailable: plan complete at "implemented, validated"; completion claim withheld
  - **Met 2026-12-10:** user confirmed the restyled Wave6d build end to end (see 5.1).
- [x] **E2**: Notarization credentials/profile available (reuse LaunchAway keychain profile)
  - Depends: 5.2 attempt; gates its completion
  - **Met 2026-12-10 (M1 Max):** account-wide `Manifest` keychain profile verified (`notarytool history` OK); run with `NOTARY_PROFILE=Manifest`.
- [x] **E3**: Final icon/branding decision
  - **Met 2026-12-16.** User selected and accepted [lowercase æsh](docs/sessions/2026-12-16.md#branding-acceptance). Release verification remains separate.
  - Gates: Gumroad-quality release; not internal verification tasks

---

## Operational Learnings
- `RegisterEventHotKey` returns `noErr` even on silent conflicts — hotkey always re-assignable, status errors surfaced (research 2026-12-08).
- Option-only hotkeys are rejected only for sandboxed apps on macOS 15+; SmallDictionary is non-sandboxed like LaunchAway, so Option-Space is valid (research 2026-12-08).
- `LIKE 'x%'` scans (45 ms) on a BINARY index; use range scans for prefix; FTS5 trigram is the +13 MB fallback if substring ever exceeds budget.
- Do not fold ä→ae in the database; "uber"→"über" breaks. Fold diacritics to base letters, ß→ss, and collapse ae/oe/ue on the query side only — against BOTH variants (plain first), because the collapse alone mangles digraph words ("queue"→"quu").
- Prefix upper bound must be `CAST(?1 || X'FF' AS TEXT)`: text||blob compares as BLOB in SQLite, which would silently unbound the range (wave 3, DictionaryStore).
- In Swift source, SQL `ESCAPE '\'` must be written `ESCAPE '\\'` — `'\''` is an escaped quote, leaving an empty escape char that fails every substring prepare (wave 3).
- Actors do not support `convenience init`; use two designated initializers (wave 3).
- Xcode Debug builds here use the debug-dylib layout: the main executable is a stub whose hash is unchanged across waves; hash `SmallDictionary.debug.dylib` for artifact identity (wave 3 handoff).
- A config-scoped `xcodebuild clean` (e.g. `-configuration Release`) can sweep shared product dirs and remove the *other* configuration's `.app` too — rebuild the Debug app before preserving a handoff artifact after cleaning (wave 5).
- Notarytool keychain profiles are per-Mac: LaunchAway's profile does not exist on this Mac even though the Developer ID cert does — E2 needs a local `notarytool store-credentials` (wave 5).

## Blocked Tasks
(none)

---

## Execution Log

| Wave / task IDs | Assignments or serial reason | Validation / evidence | Commits or exception | Remaining gates / next action or stop reason |
|---|---|---|---|---|
| 1 / 1.1 | Coordinator (shared build resource; single task wave per plan) | `xcodegen generate` OK; Debug build SUCCEEDED; test suite passed (ScaffoldSmokeTests 1/1); Release build SUCCEEDED (signing deferred to 5.2); built plist LSUIElement=true, bundle id + 15.0 min verified; launched fresh artifact, ran as agent, quit cleanly (SIGTERM, PID 44239) | `abe7d0e` | Wave 2 ready (2.1, 2.2, 2.3 parallel); execution paused at user wave boundary |
| 2 / 2.1, 2.2, 2.3 | Three parallel fresh-context agents, disjoint ownership (data-pipeline, hotkey, panel); coordinator owned .gitignore fixture exception + integration build | 2.1: scripts green, 275,549 rows, 23.3 MB, integrity ok, timings ≤ 8.6 ms; fixture 46 rows verified. 2.2: 57 tests pass. 2.3: 6 tests pass. Integrated: `xcodegen generate` + Debug build SUCCEEDED, full suite 64/64 in 1.17 s, Release build SUCCEEDED (CODE_SIGNING_ALLOWED=NO); coordinator re-verified DB row count/sanity/integrity independently. Only expected warning: AppIcon unassigned (fixed by 4.2) | `a92c8f5` | Wave 3 ready (3.1 needs 2.1 fixture ✓; 3.2 needs 3.1+2.3; 3.3 needs 2.2 ✓ — 3.1 and 3.3 parallel, then 3.2); execution paused at user wave boundary |
| 3 / 3.1, 3.3, then 3.2 | Parallel fresh-context agents (lookup-engine, settings-about), then search-ui after 3.1's frozen interface; coordinator owned generation/build/git | 3.1: 29 tests (Fold 8 + DictionaryStore 21) pass; fold ≡ SQL over all fixture rows; variants keep `queue` and `ueber`→`über` both working. 3.3: app target BUILD SUCCEEDED, zero warnings in new code; Checks scheme is build-for-testing only (used `build-for-testing`, green). 3.2: 13 tests pass, stale-cancellation proof + private pasteboards. Integrated (coordinator): `xcodegen generate` + full suite **106/106** in 1.45 s, Debug + Release builds SUCCEEDED (CODE_SIGNING_ALLOWED=NO); only expected AppIcon warning (4.2). Coordinator re-read all diffs vs task criteria | `bd244c9` | Wave 4 ready (4.1 needs 2.2 ✓ 2.3 ✓ 3.1 ✓ 3.2 ✓ 3.3 ✓; 4.2 needs only 1.1 ✓ but gated by E3 branding — placeholder icon still due in 4.2); execution paused at user wave boundary |
| 4 / 4.1, 4.2 | Coordinator-owned serial wave per plan (coupled integration wiring); no delegation | 4.1: full graph wired (hotkey→panel→VM→settings, reset-on-dismiss, Escape, teardown); full suite **106/106** green; Debug + Release builds clean, AppIcon warning GONE. 4.2: legacy 10-size icon set; `AppIcon.icns` verified in bundle via `iconutil`. Artifact preserved at `04_Exports/Wave4-DD/…/SmallDictionary.app` (bundled DB 23 MB + icon; debug-dylib SHA `15b456da…`); no SmallDictionary process running (ps comm check + negative check). Manual journey + visual icon check deferred to 5.1 per plan; real hotkey registration unverified by tests by design | `b7d114a` | Wave 5 ready (5.1 full verification pass — incl. manual journey, offline check, icon visual check; 5.2 release pipeline needs E2 notarization credentials); execution paused at user wave boundary |
| 5 / 5.1, 5.2 | Coordinator (verification wave; no parallelizable code work — 5.1 is evidence collection, 5.2 blocked from its run by the 5.1 dependency + E2) | 5.1 automated: Debug + Release clean builds SUCCEEDED; full suite **106/106** in 1.45 s; network grep 0 matches + `otool -L` no network framework; 20-query latency spot check exact/prefix ≤ 0.36 ms, substring worst 72 ms; fresh artifact preserved + launched (PID 12444, path verified) and left running for the trial. 5.2: `scripts/release.sh` written (`bash -n` OK); unsigned `spctl` rejection captured (exit 3); Developer ID cert present, **notarytool profile missing on this Mac → E2 open**. Manual journey/offline/icon checklist handed to user (merges into E1) | `763201a` (wave work; docs follow at close) | 5.1 unchecked pending user manual trial (= E1: journey with networking off, icon visual); 5.2 unchecked pending 5.1 + E2 (one-time `notarytool store-credentials` needed, then `BUILD_NUMBER=1 scripts/release.sh 1.0.0`); wave paused at user-input boundary |
| 6 / 6.1 | Coordinator-owned serial wave (all five touched files interlock: field → root → list → controller → view model); no delegation | Full suite **121/121** in 2.13 s (+15 new: height math 7, controller resize 3, selection 5); clean Debug build zero warnings; Release green; one real defect caught+fixed by the new tests (oversized-panel clamp conflict). Fresh artifact at `04_Exports/Wave6-DD/SmallDictionary.app` (debug-dylib `abe18c9a…`); graceful quit of Wave-5 instance (PID 12444, exit confirmed), fresh launch verified (PID 27895, path = artifact). User's E1 journey feedback: works functionally; design spawned this wave, visual check of restyle pending | wave commit (see git log) | 6.1 complete (visual acceptance folds into E1); 5.1 trial checklist superseded by restyle trial — user re-trials the restyled panel; 5.2 still blocked on E2; next: user visual check → E2 setup → 5.2 release run |
<!-- Updated by /execute as waves complete; do not prefill completions. |

---
*Keep active while required work or acceptance is incomplete. On completion, archive with
execution evidence and update incoming links before retiring the active copy.*
