# Implementation plan for æsh feedback, tip and release-notes links

December 17, 2026 · Plan 1 of 2 · **4/5 complete** · SL4 verified. Gates C and D passed. Build 1102 is notarized, signed acceptance pending.

## Goal and scope

Add three browser actions to Settings for æsh 1.1 without any in-app networking:
**Send Feedback…**, **Leave a Tip** and a release-notes action (label decided at gate A1).
Each opens a page on `https://apps.lucesumbrarum.com` in the default browser. The app keeps the
“no network calls anywhere” rule in `AGENTS.md:32` exactly as written; no exception is needed.
In-app updates (Sparkle) moved to [Plan 2](2026-12-17-ash-updates.md), which is deferred.

Spec: [updates, feedback and tips](../specs/updates-feedback-tips.md), phase 1 and acceptance
cases 1, 4 and 5. The [signed baseline](../sessions/2026-12-17.md#build-1101) is build 1101.
The `Resources/Help/help-recovery.md` fix is committed separately, so task diffs stay isolated.
No publication, website edits, deployment, merge or push is authorized by this plan.

**Review basis.** A five-reviewer review on December 17 (plan quality, code fit, Sparkle research,
LaunchAway and website reuse, red team) produced the split and the corrections below.

**Task mapping from the earlier single plan.** UP2 → SL1. UP5 (links part) → SL2. UP6 (links
part) → SL3. New: SL4 Debug verification, SL5 signed candidate. Updater tasks keep their UP IDs
in Plan 2.

**Why not reuse the existing kits.** `zPackages/FeedbackKit` and `AppCitizenshipKit` submit
feedback from inside the app with `URLSession` and are built around menu commands. Both conflict
with the offline rule and the menu-less agent design. Only the `URLComponents` pattern in
`AppCitizenshipKit/Sources/AppCitizenshipKit/CitizenshipConfig.swift:61-69` carries over.

## Facts every task relies on

Paths start in `01_Project/SmallDictionary`; tests are in `01_Project/SmallDictionaryTests`.

- Website facts (checked in the local site source): the roster slug is `smalldictionary`
  (`public/apps.json:468-487`). `public/js/feedback.js:44-46` reads `app` and `v`. The version
  field allows at most 20 characters (`feedback.html:120`, enforced by `feedback-submit.php:97-98`).
  The form already shows a required public-posting consent checkbox (`feedback.html:139-143`).
  `public/donate.html` reads `app` and passes `ref=<slug>` on to Ko-fi.
  `public/smalldictionary/changelog.html` exists.
- `SmallDictionaryTestSupport` compiles everything except `App/` and `Resources/`, so code in
  `Settings/` and `Views/` is unit-testable without a test host.
- `HelpTests.swift:55-57` fails if any Help topic contains `://`. Help copy must name button
  labels, never literal URLs.
- Settings size is fixed in three places: `Views/SettingsView.swift:16` (`minimumSize` 480×615),
  `Settings/SettingsWindowController.swift:167` (initial 520×645) and `:182` (`contentMinSize`),
  plus the preview at `SettingsView.swift:127`. `DataCredits` (`Views/AboutView.swift:40-41`)
  must keep at least 72 pt.
- Reusable controls: `AppKitButton` (`Views/SettingsView.swift:85-120`, internal). Nothing in the
  app opens URLs today; the only link handling is the credits text view (`AboutView.swift:77-79`).
- Project rules: view models `@MainActor @Observable`; no `try?`; log errors with context.

### Wave 1 — independent preparation (parallel, disjoint files)

- [x] **SL1** Support links model. Dependencies: none. Gates: none (website facts above are
  provisional until gate C).
  - **Owns:** new `Settings/SupportLinks.swift`, new `SupportLinksTests.swift`.
  - **Build:** `enum SupportDestination { case feedback, tip, releaseNotes }` and a pure
    `SupportLinks.url(for:version:build:) -> URL` that uses `URLComponents`, scheme `https`,
    host `apps.lucesumbrarum.com`:
    `/feedback.html?app=smalldictionary&v=<version> (<build>)`, `/donate.html?app=smalldictionary`,
    `/smalldictionary/changelog.html`. If `v` would exceed 20 characters, send `<version>` only.
  - A `@MainActor protocol URLOpening { func open(_ url: URL) -> Bool }` with an `NSWorkspace`
    implementation, and a `@MainActor @Observable final class SupportActions` that opens a
    destination, sets `failure: SupportLinkFailure?` when the opener returns false, and exposes
    the failed URL for a Copy Link recovery. Never reports a submission or payment as successful.
  - Log failures with `os.Logger` (subsystem = bundle ID, category `support`), destination case
    only. No query text, results, history, paths or clipboard data in any URL.
  - **Tests (one each):** `testFeedbackURLHasExactHostPathAndFields`,
    `testVersionIsPercentEncoded`, `testLongVersionDropsBuild`, `testTipURLHasOnlySlug`,
    `testReleaseNotesURL`, `testOnlyAllowListedQueryItems`, `testOpenerFailureSetsRecovery`,
    `testNothingOpensOnInit`.
  - **Check:** Swift checks below with `-only-testing:SmallDictionaryTests/SupportLinksTests`.

- [x] **SL2** Help, README and website copy. Dependencies: none. Gates: A1 for final labels
  (draft with the proposed labels, then update after A1).
  - **Owns:** `Resources/Help/help-settings.md`, `README.md`, `HelpTests.swift` (add assertions),
    new `docs/plans/2026-12-17-ash-website-copy.md`.
  - Add a “Feedback, tips and release notes” section to `help-settings.md`: each button opens the
    browser; the feedback page posts publicly once the user ticks consent and submits; tipping is
    optional; the link carries only the product name and version; æsh itself makes no network
    requests. Say plainly that æsh 1.1 has no automatic updates and that upgrading means
    installing the new version manually. No literal URLs.
  - Do not touch `help-recovery.md` or `help-manifest.json` (no new topic file).
  - README: same facts in one short paragraph; keep “fully offline”.
  - Website copy file: required display-name change (SmallDictionary → æsh in `apps.json:469`
    and `scripts/lib/app-navigation.cjs:34`), privacy sentence, changelog entry for 1.1.
    Requirements only; no website edits.
  - **Tests:** extend `HelpTests` with `testSettingsHelpCoversSupportButtons` (labels present,
    search for “feedback” and “tip” finds the Settings topic) and keep the `://` assertion.
  - **Check:** Swift checks with `-only-testing:SmallDictionaryTests/HelpTests`, then
    `bash scripts/release.sh --check-resources` on a fresh Debug build.

### Wave 2 — Settings integration (single task: shared window sizing and wiring)

- [x] **SL3** Wire the buttons into Settings. Dependencies: SL1, SL2. Gates: A1.
  - **First step, before any edit:** post the exact placement (file and line) and a sketch per
    `36_ui-changes-protocol.md`, then wait for confirmation.
  - **Owns:** new `Views/SupportActionsView.swift`, `Views/AboutView.swift` (only if A1 keeps the
    spec placement after the version `HStack` ending at line 32 and before the WikDict credit at
    line 34), `Views/SettingsView.swift`, `Settings/SettingsWindowController.swift`,
    `App/AppDelegate.swift` (lazy wiring at lines 47-50), new `SettingsActionsTests.swift`.
  - Use `AppKitButton` for all three actions. On failure show an inline message with
    **Copy Link** (copies only on that click) and a retry. Keep the shortcut-recovery message,
    the Help/Restart/Quit row and the credits readable.
  - Measure the new layout and update all three size sites plus the preview together. Credits keep
    ≥ 72 pt at the new minimum.
  - **Tests:** `testEachButtonOpensItsDestination`, `testFailureShowsCopyLinkRecovery`,
    `testSettingsMinimumFitsActionsAndCredits` (asserts the measured minimum is mirrored).
  - **Check:** Swift checks, Debug build, then Atlas: spec case 4 (each button with a fake opener
    that fails, and with the real browser in the helper, without submitting or paying) and case 5
    (minimum size, light and dark, keyboard and VoiceOver labels). Save screenshots. Check the known
    shortcut-recorder Tab issue separately and record it, not fix it.

### Wave 3 — verification

- [x] **SL4** Integrated Debug verification and offline proof. Dependencies: SL3. Gates: none.
  - **Owns:** new `NetworkGuardTests.swift`, verification notes in the session log.
  - `NetworkGuardTests` scans `01_Project/SmallDictionary/**/*.swift` and fails on `URLSession`,
    `NSURLConnection`, `import Network` or `CFNetwork`. Plan 2 will add the single allowed file.
  - Spec case 1 in Atlas on the Debug build: run
    `log stream --style compact --predicate 'process == "æsh" AND (subsystem == "com.apple.network" OR subsystem == "com.apple.CFNetwork")'`
    while launching, looking up Haus and opening Help. Pass: zero lines. Then with Wi-Fi off in the
    helper, house still translates back to Haus and no browser opens on startup.
  - Run the full validation list below. Independent review of the whole diff.

- [ ] **SL5** Signed 1.1.0 candidate. Dependencies: SL4. Gates: C, D.
  - **Owns:** isolated `04_Exports` evidence, session log.
  - Use the next unused build number above 1101 (record it in this log before building); never
    reuse or overwrite build 1101. Run the signed checks below and the signed offline and upgrade
    checks from [the release-readiness plan](2026-12-17-ash-release-readiness.md#release-verification).
  - Check the live feedback, tip and changelog pages from the signed app without submitting.
  - The user confirmed they are the only previous user. Omit public migration instructions.

## Validation commands

Run from the repository root with `DD` set to a fresh absolute folder under `04_Exports`.

```bash
(cd 01_Project && xcodegen generate)
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -skip-testing:SmallDictionaryTests/PanelControllerTests -derivedDataPath "$DD"
xcodebuild build -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug -derivedDataPath "$DD"
bash scripts/release.sh --check-resources "$DD/Build/Products/Debug/æsh.app/Contents/Resources"
python3 -B -m unittest discover -s scripts/tests -p 'test_*.py'
grep -rn 'try?' 01_Project/SmallDictionary/Settings/SupportLinks.swift 01_Project/SmallDictionary/Views/SupportActionsView.swift && exit 1 || true
git diff --check
```

Signed checks (SL5), with `APP` and `DMG` set to absolute paths:

```bash
codesign --verify --deep --strict --verbose=2 "$APP"
xcrun stapler validate "$DMG"
spctl -a -vvv -t open --context context:primary-signature "$DMG"
spctl -a -vvv -t execute "$APP"
bash scripts/release.sh --check-resources "$APP/Contents/Resources"
```

## External checks

- **A1 · Product decision — decided December 17, 2026.** The user approved **Release Notes…**
  (Check for Updates… arrives with Plan 2) and a separate Settings row between About and the
  Help/Restart/Quit row, with inline Copy Link / Try Again recovery. SL2 labels stand unchanged.
  Original question:
  - Approve the three browser actions, their destinations and the inline failure recovery.
  - Label for the release-notes action: **Check for Updates…** (opens the changelog, where the user
    compares versions) or **Release Notes…** (recommended: it promises only what it does).
  - Placement: the spec’s spot inside About, under the version and above the credits, or a row in
    `SettingsView` between About and the Help/Restart/Quit row (simpler wiring, credits untouched).
- **C · Website (passed December 17, 2026).** Apply the copy from SL2’s file under separate authorization: display
  name æsh with slug `smalldictionary` kept, changelog lists 1.1.0. Verify the feedback form
  pre-selects æsh and the version, and the tip page shows æsh, without submitting or paying.
- **D · Signing (approved and exercised December 17, 2026).** Scope for one new build number, its notarization submission and
  Gatekeeper checks. Build 1101 remains reproducible and untouched.
- **Separate release issue.** [Launch at Login](../sessions/2026-12-17.md#build-1101) stays
  unavailable in the helper; investigate before release. It does not block SL1–SL4.

## Execution log

### Wave 1 · December 17, 2026 · SL1, SL2 complete

- **Assignment.** Two parallel fresh-context developer agents with disjoint files. The coordinator
  created the two SL1 placeholder files and ran `xcodegen generate` once beforehand, so neither agent
  touched the shared project. Each agent used its own derived-data folder.
- **SL1 → `a3bb451`.** `Settings/SupportLinks.swift` plus `SupportLinksTests` (8 tests). Coordinator
  review added a `nonisolated init()` to `WorkspaceURLOpener` so the default-argument opener is
  unambiguous under Swift 6. The logger subsystem fallback matches the real bundle ID.
- **SL2 → `77aa6ed`.** Help section “Feedback, tips and release notes” in `help-settings.md`, README
  paragraph, `testSettingsHelpCoversSupportButtons`, and
  [website copy requirements](2026-12-17-ash-website-copy.md) with verified site file:line citations.
  Labels are drafts pending A1 (Release Notes… used).
- **Validation (coordinator, fresh `04_Exports/dd-wave1`).** `xcodegen generate`; full
  `SmallDictionaryChecks` minus `PanelControllerTests`: 218 tests, 0 failures; Debug build succeeded;
  `--check-resources` rc 0; `scripts/tests` OK; no `try?` in `SupportLinks.swift`; `git diff --check` clean.
- **Not done.** No Atlas check: the new Help text describes buttons that do not exist until SL3,
  which carries the Atlas verification. No push.
- **Next.** Gate A1 (release-notes label; placement in About or as its own Settings row), then SL3,
  which starts by posting the exact placement and a sketch for confirmation.

### Wave 2 · December 17, 2026 · SL3 complete

- **Gate A1.** Decided by the user: Release Notes…, separate Settings row. Placement and sketch
  confirmed before any edit. Serial, done by the coordinator: one coupled task, approved design in context.
- **SL3 → `b674c8f`.** New `Views/SupportActionsView.swift`; row between `AboutView()` and
  Help/Restart/Quit in `SettingsView`; `SupportActions` gains `retry()` and `copyFailedLink()` with an
  injectable pasteboard; `SettingsWindowController` takes a `@MainActor` factory and creates the
  actions with the window. Sizes are now defined once: `SettingsView.minimumSize` 480×645 and
  `initialSize` 520×675 (window and preview read them). Debug-only
  `SMALLDICTIONARY_TEST_SUPPORT_OPEN_FAILURE=1` forces the recovery for Atlas. The buttons share the
  row width like the bottom row rather than sitting left-aligned as sketched.
- **Measurement.** `SettingsActionsTests` lays out the real view offscreen with the recovery row
  visible. With the content padding enforced it failed at 615, 629, 630 and 642, passed at 643;
  the old 615 had squeezed the bottom margin to 9.5 pt. A 480 pt run proved the check can fail.
- **Validation.** 221 hostless tests, 0 failures, no warnings; Debug build; `--check-resources` rc 0;
  `scripts/tests` rc 0; no `try?`; `git diff --check` clean.
- **Atlas (helper copy, Debug 1.0 build 1, disposable test profile).** Real Safari opened exactly
  the changelog, `feedback.html?app=smalldictionary&v=1.0%20(1)` and `donate.html?app=smalldictionary`;
  pages loaded live, nothing submitted or paid (the tip page still says SmallDictionary: gate C).
  Forced failure at minimum size in light and dark: message wraps, Copy Link and Try Again visible,
  credits and Help/Restart/Quit intact. Copy Link via accessibility put the exact URL on the
  helper's clipboard; Try Again kept the message under the forced failure. Screenshots:
  `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/04_Exports/SL3-Atlas`. Cleanup complete.
- **Not checked.** Tab order: the helper has Full Keyboard Access off (macOS default), where push
  buttons are not in the Tab loop; helper settings were not changed. The shortcut-recorder Tab issue
  stays recorded as before, not re-tested. VoiceOver labels are the button titles (read via accessibility).
- **Next.** SL4: `NetworkGuardTests`, offline proof in Atlas, full validation and an independent review.

### Wave 3 · December 17, 2026 · SL4 in progress (not complete)

- **Assignment.** Two parallel fresh-context agents: a developer for `NetworkGuardTests` and a
  quality reviewer for the Plan 1 diff. The coordinator prepared the project and did Atlas.
- **`NetworkGuardTests` → `6183b06`.** Scans all 40 app Swift files; a synthetic test proves each
  token fails. `allowedFiles` is reserved for Plan 2.
- **Validation (fresh `04_Exports/dd-sl4-validate`).** 223 hostless tests, 0 failures; Debug build;
  `--check-resources` rc 0; `scripts/tests` OK; no `try?`; `git diff --check` clean.
- **Independent review.** No blockers. Should-fix on the minimum height with the failure row was
  refuted by `testSettingsMinimumFitsActionsAndCredits` and the SL3 Atlas evidence. Two nits left as is.
- **Spec case 1 (partial).** Network log stream: zero lines across three helper launches, Welcome,
  Haus → house and opening Settings. A sanity stream saw 608 lines from the same processes. Help is
  not opened yet. The offline run uses `sandbox-exec` denying IP for æsh instead of turning Wi-Fi
  off, which is Mac-wide.
- **Blocked.** An `uncertain` Atlas press needs `atlas restart`, which waits for the session's own
  job to end at 15:16 CET. Details and the exact remaining steps:
  [Resume after SL4 partial](../sessions/2026-12-17.md#resume-after-sl4-partial).
- **Next.** Finish spec case 1 (Help, sandboxed offline lookup, no browser on startup), clean up the
  helper, tick SL4. SL5 waits for gates C and D.


### Wave 3 · SL4 verification complete

One coordinator ran the remaining checks serially against the same helper executable. The filtered log recorded zero events through Help. Under IP denial the lookup returned Haus and the app inventory showed no browser. Atlas screenshot capture was unavailable. Both jobs exited. [Evidence and next action](../sessions/2026-12-17.md#resume-after-offline-verification).

- Website follow-up: the user authorized local edits and testing. The local roster, navigation, overview and upcoming release notes use æsh. Both navigation checks passed. Atlas accessibility confirmed feedback prefill, the tip name and the upcoming changelog heading. Screenshot capture was busy. Gate C still needs publication and live verification.

- Publication approved and verified. Three public files matched staged bytes after upload. The live feedback form preselected æsh and the test version, the tip page identified æsh and the release notes list 1.1.0 as upcoming. Existing unrelated roster changes were preserved. Gate D is the remaining SL5 prerequisite.

- Gate D approved. Reserved 1.1.0 build 1102 in a new isolated candidate directory before archiving.

- Build 1102 accepted, stapled and verified, including Gatekeeper on the mounted app and DMG and a helper launch with executable hash verification. [Receipt and signed acceptance handoff](../sessions/2026-12-17.md#resume-after-notarizing-build-1102).

- December 20 · SL5 remains 4/5 overall. Recovered the original 1102 image and reverified its checksum, signature, staple and Gatekeeper assessment. The Atlas helper was logged out. Signed interactive acceptance is pending. [Current handoff](../sessions/2026-12-20.md#resume-after-dictionary-corrections).
