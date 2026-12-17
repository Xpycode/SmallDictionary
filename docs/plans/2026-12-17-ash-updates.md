# Implementation plan for æsh in-app updates (Sparkle)

December 17, 2026 · Plan 2 of 2 · **Deferred** · 0/7 complete · Not ready: see entry conditions.

## Goal and scope

Add Sparkle 2 in-app updates to æsh: a manual **Check for Updates…**, an opt-in
**Automatically check for updates** checkbox (off by default), installation only after the user
chooses it, and a visible reminder in Settings for scheduled finds. Spec:
[updates, feedback and tips](../specs/updates-feedback-tips.md), phase 2 and acceptance cases 1–3
and 5. Feedback, tip and release-notes links are in [Plan 1](2026-12-17-ash-support-links.md).
No publication, deployment, key creation, merge or push is authorized by this plan.

**Rewritten December 17** after a five-reviewer review (plan quality, code fit, Sparkle research,
LaunchAway and website reuse, red team). Task IDs UP1–UP7 are kept but their content changed:
the old UP2 and the links parts of UP5/UP6 moved to Plan 1; the old UP3 was split into UP2
(fixture checks) and UP5 (pinned Sparkle tools); policy edits left UP4 and became UP3.

## Entry conditions (all required before Wave 1)

1. **Plan 1 integrated** (SL4 passed), so Settings already has the button row this plan extends.
2. **Gate A2 approved** (the network exception and defaults below).
3. **LaunchAway proves the pattern.** LaunchAway’s updater (`feature/updates-feedback-tip`, HEAD
   `0fa691c`) is unmerged and its signed install test E2
   (`LaunchAway/docs/research/updates-feedback-tip-acceptance.md`) is open. Its working tree on
   December 17 had Syncthing conflicts (missing `App/UpdateController.swift`, `sync-conflict`
   copies of `AppDelegate.swift` and `scripts/release.sh`). Wait until E2 passes there, and port
   only from committed files, never from that working tree.

## Facts every task relies on

Paths start in `01_Project/SmallDictionary`; tests are in `01_Project/SmallDictionaryTests`.
Verified against Sparkle 2.11.0 sources and docs on December 17, 2026.

- **Version.** Pin `exactVersion: 2.11.0` (released 2026-12-13, macOS 12+). Everything up to
  2.10.1 is affected by GHSA-rw5q-p75w-q253 (high); 2.11 also mitigates GHSA-gcjm-h3jh-p2vc.
  LaunchAway’s 2.10.1 pin must not be copied. The generated `.xcodeproj` (and its
  `Package.resolved`) is gitignored, so `project.yml`’s exact version is the pin.
- **Test framework boundary.** `SmallDictionaryTestSupport` (`project.yml:67-74`) compiles
  everything except `App/` and `Resources/`. Anything that imports Sparkle goes in `App/`;
  protocols, the model and fakes go in `Updates/`.
- **One source of truth for the preference.** Sparkle stores `automaticallyChecksForUpdates`
  under `SUEnableAutomaticChecks` in the app’s standard defaults. Do not add an `AppSettings`
  key. User choices survive later Info.plist default changes. Debug test profiles
  (`AppSettings.swift:69-83`) use a separate suite that Sparkle ignores, so tests use fakes.
- **Info.plist (via `project.yml` `info.properties`):** `SUEnableAutomaticChecks=NO` (off, and no
  second-launch permission prompt), `SUAutomaticallyUpdate=NO`, `SUAllowsAutomaticUpdates=NO`,
  `SUEnableSystemProfiling=NO`, `SUVerifyUpdateBeforeExtraction=YES`, `SURequireSignedFeed=YES`,
  `SURequireFeedBundleIdentifier=YES`, `SUFeedURL=$(ASH_UPDATE_FEED_URL)`,
  `SUPublicEDKey=$(ASH_UPDATE_PUBLIC_KEY)`. Both build settings are empty in the repo and injected
  by `release.sh`. Never set the XPC enable keys (app is not sandboxed). Never copy another app’s
  feed or key.
- **Agent app behavior.** Without gentle reminders a scheduled alert opens behind other windows
  where nobody finds it. `SPUStandardUserDriverDelegate` is not main-actor annotated, so adopt it
  with `@preconcurrency`. After installing, Sparkle relaunches the app invisibly.
- **Signing.** Never sign with `--deep`. Re-sign inside-out with `--options runtime --timestamp`:
  `Installer.xpc`, `Downloader.xpc` (keep its entitlements), `Autoupdate`, `Updater.app`,
  `Sparkle.framework`, then the app. Optionally strip `Sparkle.framework/Versions/B/XPCServices`
  in release packaging only, then re-sign the framework. Current re-sign is at `release.sh:171-178`.
- **Archive order.** Notarize and staple the DMG first, then sign it for Sparkle (stapling changes
  the bytes), then `sign_update --verify`, then never touch the DMG again. `generate_appcast` merges
  into an existing `appcast.xml`, so generate into an empty folder. Use an ASCII update file name
  (`aesh-<version>-<build>.dmg`) so feed URLs need no percent-encoding.
- **Feed host.** House pattern: `https://apps.lucesumbrarum.com/smalldictionary/appcast.xml`.
- **Rollback.** Sparkle never downgrades. A bad release is withdrawn by removing its feed item and
  shipping a higher build. A wrong key or feed URL in a shipped build strands its users.
- Project rules: view models `@MainActor @Observable`; the Sparkle wrapper is main-thread
  (documented exception to “services are actors”); no `try?`; `os.Logger`, category `updates`,
  never logging URLs beyond the host.

### Wave 1 — independent preparation (parallel)

- [ ] **UP1** Update model. Dependencies: entry conditions. Gates: none beyond A2.
  - **Owns:** new `Updates/UpdateBackend.swift` (protocol), `Updates/UpdateModel.swift`,
    `Updates/FakeUpdateBackend.swift`, `UpdateModelTests.swift`.
  - `@MainActor protocol UpdateBackend`: `start()`, `checkForUpdates()`, `canCheck`,
    `automaticallyChecks { get set }`, callbacks for update-available and session-finished.
  - `@MainActor @Observable final class UpdateModel` mirrors the backend; states: `idle`,
    `checking`, `updateAvailable(version)`, `unavailable(reason)`. Template:
    `LaunchAtLoginModel` (`Views/LaunchAtLoginView.swift:33-62`).
  - **Tests (one each):** `testStartTwiceStartsBackendOnce`, `testNewInstallReportsAutomaticOff`,
    `testToggleWritesThroughToBackend`, `testEmptyFeedOrKeyIsUnavailableWithMessage`,
    `testRapidChecksCallBackendOnce`, `testScheduledFindSetsBadge`,
    `testAttentionOrSessionEndClearsBadge`.
- [ ] **UP2** Release tooling, fixture-only. Dependencies: entry conditions. Gates: none.
  - **Owns:** `scripts/release.sh`, new `scripts/tests/test_update_package.py`, `scripts/README.md`.
  - Replace the “no embedded frameworks” and “no Sparkle appcast” assumptions
    (`release.sh:12-14`, `:172-174`). Add the inside-out re-sign above. Extend the hardened-runtime
    check (`:186-196`) to every nested Sparkle item: runtime flag, timestamp, Team ID `FDMSRXXN73`.
  - New `--stage-feed` mode, separate from building and never publishing: requires an HTTPS feed URL
    ending in `/appcast.xml`, a build number above the highest in the current feed, refuses a feed
    that already lists the build, and records the DMG’s SHA-256 at signing and refuses to stage if
    it changed. Inject `ASH_UPDATE_FEED_URL` and `ASH_UPDATE_PUBLIC_KEY` and verify them in the
    exported Info.plist.
  - **Tests (one each, fixtures only):** `test_rejects_http_feed`, `test_rejects_non_increasing_build`,
    `test_rejects_duplicate_build`, `test_rejects_changed_dmg_hash`, `test_requires_nested_signatures`,
    `test_rejects_deep_signing`, `test_staging_never_publishes`.
  - **Check:** `bash -n scripts/release.sh` and the Python checks.

### Wave 2 — policy, Sparkle wiring and real tooling

- [ ] **UP3** Policy update. Dependencies: A2. Gates: A2.
  - **Owns:** `AGENTS.md`, `CLAUDE.md`, `docs/specs/offline-word-lookup.md`, `docs/decisions.md`,
    `NetworkGuardTests.swift` (allow-list only).
  - Replace “no network calls anywhere” (`AGENTS.md:32`; `CLAUDE.md` Tech Stack “fully offline”)
    with the narrow exception: Sparkle update checks and approved downloads to the approved hosts
    only, never queries, results, history, clipboard, paths, logs or device identifiers. Add a
    decision entry. Allow `App/SparkleBackend.swift` in `NetworkGuardTests` (from Plan 1).
  - **Check:** grep shows the same exception text and hosts in all three documents.
- [ ] **UP4** Sparkle lifecycle. Dependencies: UP1, UP3. Gates: A2. Coordinator-owned.
  - **Owns:** `01_Project/project.yml`, `App/AppDelegate.swift`, new `App/SparkleBackend.swift`.
  - Add the package (app target only) and the Info.plist keys and empty build settings above.
  - `SparkleBackend` wraps `SPUStandardUpdaterController(startingUpdater: false, …)` and conforms
    to `UpdateBackend`. Delegate: `updaterShouldPromptForPermissionToCheck` → false;
    `supportsGentleScheduledUpdateReminders` → true;
    `standardUserDriverShouldHandleShowingScheduledUpdate` → `immediateFocus`; when Sparkle will
    not show it, set the model’s badge; clear on attention and session end. In
    `updaterWillRelaunchApplication` write a defaults marker; on next launch reopen Settings with
    “Updated to <version>” and clear the marker.
  - Store the backend on `AppDelegate` (not lazy, so scheduled checks run without opening Settings)
    and start it in `applicationDidFinishLaunching` after `startShortcut()` (line 129), only when
    the feed and key are valid and `AppSettings.testProfile == nil`; otherwise use the fake.
  - **Check:** Swift checks and Debug build with the package-cache flags below. No real check runs.
- [ ] **UP5** Real Sparkle tooling. Dependencies: UP2, UP4. Gates: B for real signing.
  - **Owns:** `scripts/release.sh` (feed section), `scripts/README.md`, `scripts/tests`.
  - Use the pinned 2.11.0 `generate_appcast` from the package artifacts with
    `--account smalldictionary --maximum-deltas 0` into an empty folder, sign the feed, then
    `sign_update --verify`. Guard: the Keychain key’s public half must equal `SUPublicEDKey`.
    Write the key-loss and rotation runbook in `scripts/README.md`.
  - **Check:** fixture run with a throwaway test key, never the production key.

### Wave 3 — Settings controls (single task: shared Settings layout)

- [ ] **UP6** Updater controls in Settings. Dependencies: UP1, UP4, Plan 1 SL3. Gates: A2.
  - **First step:** post exact placement and wait for confirmation (`36_ui-changes-protocol.md`).
  - **Owns:** `Views/SupportActionsView.swift`, new `Views/AppKitCheckbox.swift` (generalized from
    the private `LoginCheckbox`, `LaunchAtLoginView.swift:64-93`, which then uses it),
    `Views/SettingsView.swift` (`AppKitButton` gains an enabled state), the three size sites,
    `Resources/Help/help-settings.md`, `README.md`, `SettingsActionsTests.swift`.
  - **Check for Updates…** calls the model (busy state disables it); the checkbox binds to the
    model; the badge shows when Settings opens. Help: what is sent, off by default, manual install
    still needed from 1.0.0 and builds without the updater. No literal URLs. Re-measure sizes.
  - **Check:** Swift checks, Debug build, Atlas with the fake backend for case 2 (badge, deferral,
    repeated clicks) and case 5; and a real Sparkle alert opening in front of Settings and of the
    lookup panel.

### Wave 4 — signed end-to-end (serial: shared helper, signing, build order)

- [ ] **UP7** Signed verification. Dependencies: UP5, UP6. Gates: B, C, D.
  - Two consecutive unused build numbers above the last shipped build (record them here first):
    A = test build, B = release candidate, both Developer ID signed by the same team.
  - In the Atlas helper only: install A, launch it with `-SUFeedURL http://localhost:<port>/appcast.xml`
    (a launch argument, never `defaults write`; not `127.0.0.1`, which ATS blocks). Install B from
    the feed. Verify one running agent (`pgrep -x æsh`), version B, saved shortcut, theme, Return
    behavior, lookup, offline Help, the “Updated to” message and Launch at Login state.
  - Rejections, each served from that feed: same build (“up to date”), one byte changed in the DMG
    (signature failure), feed edited after signing, feed with another bundle ID.
  - Case 1 on B with checking off: the `log stream` network check from Plan 1 SL4 shows zero lines
    and `defaults read com.lucesumbrarum.SmallDictionary SULastCheckTime` is absent.
  - Check B’s real `SUFeedURL` and `SUPublicEDKey` with `plutil` separately from the test setup.
    Record hashes, notarization receipts and Gatekeeper output. Run on macOS 26 (unconfirmed
    Sparkle issue #2880 reported installer cache errors there for apps with no Dock icon).

## Validation commands

As in [Plan 1](2026-12-17-ash-support-links.md#validation-commands), plus a shared package cache
so fresh derived-data folders do not re-download Sparkle. Set `PKG` once to
`04_Exports/SourcePackages` (absolute) and add to every `xcodebuild` call:

```bash
-clonedSourcePackagesDirPath "$PKG"
```

Resolve once with network access when UP4 lands; afterwards add `-disableAutomaticPackageResolution`.

## External checks

- **A2 · Network exception.** Approve: Sparkle-only network exception; checks off by default;
  installation only by consent; no profiling; reminders in Settings rather than a temporary Dock
  icon. Blocks everything in this plan.
- **B · Update infrastructure.** Feed `https://apps.lucesumbrarum.com/smalldictionary/appcast.xml`
  and the download host; a new æsh EdDSA key in the login Keychain (account `smalldictionary`);
  an offline encrypted backup and a named recovery owner, recorded outside the repo. Blocks UP5
  real signing and UP7. Stop if a new service or different trust model is needed.
- **C · Website.** Host the feed and update archives; release notes. Separate authorization.
- **D · Signing.** Scope for builds A and B, their notarization submissions and Gatekeeper checks.

## Execution log

Deferred. No tasks started. Revisit when the entry conditions are met.
