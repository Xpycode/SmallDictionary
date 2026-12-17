# Implementation plan for æsh usability follow-ups

Requested December 17 after the 11/11 ship audit of eeb903c. Archived December 17, 2026. All 7/7 tasks passed. See [integrated verification](../sessions/2026-12-17.md#integrated-usability-verification).
Support offline lookup and the six should-fix items in [Tasks](../TASKS.md).
Preserve shortcut recovery, recorder behavior, the existing signed candidate and earlier plans.
No merge, push, signing, publication or live profile changes. Settings Tab stays deferred.

## Schedule and acceptance

Wave 1 has no prerequisites. The coordinator owns integration, project generation, Git, logs and
the single build directory. New placements need UI confirmation before implementation. Each task
uses the shared checks below unless otherwise noted. No other external gates for source changes.

- [x] **SF1** Coordinator owns AppDelegate and first-run policy with isolated tests. On the first
  successful registration teach the active binding once. Prioritize recovery and avoid duplicate windows.
- [x] **SF2** Help author owns Resources/Help content and manifest. Coordinator owns vendored
  appHELP subset, Help window, routing and Settings button. Open searchable offline commands via
  Command-Shift-Question Mark from lookup and Settings. Validate JSON, topic files and bundled output.
- [x] **SF3** Login author owns Services/LaunchAtLogin.swift and LaunchAtLoginTests.swift.
  Provide an injectable actor reading macOS status after each explicit change including denial.
  Coordinator owns checkbox in Settings and refresh on activation. No automatic registration.
- [x] **SF4** Coordinator owns DictionaryStore, EmptyStateView and related tests. Keep database
  details in diagnostics. Show a short recovery action for missing or corrupt databases.
- [x] **SF5** Coordinator owns AboutView and version formatting test. Use bundle version and build.
- [x] **SF6** Documentation author owns README.md. Verify WordInfo generation before XcodeGen,
  SmallDictionaryChecks and separation of interactive tests against scripts, scheme and build logs.

Wave 2 depends on SF1–SF6 implementation. Shared Settings, window, project wiring and testing are serial.
- [x] **SF7** Coordinator integrates and validates with independent review. Generate using
  `cd 01_Project && xcodegen generate`. From root run `xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug build` and
  `xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks -skip-testing:SmallDictionaryTests/PanelControllerTests`
  with isolated derived data. Inspect the built resources. Test welcome, repeat launch, Help, Settings,
  login control (isolated service), version, unavailable database and regular lookup in Atlas.
  An actual user login and retesting a newly signed package are outside this development pass.

## Execution log

- Wave 1 selected. Parallel SF2 content, SF3 service and SF6 documentation. Coordinator serializes
  shared views and launch routing. Baseline clean at ef9bb5b on fix/ash-shortcut-upgrade.

- SF4 · fad81c0. Atlas showed recovery without diagnostics using a Debug missing-database
  fixture. Missing, unreadable and corrupt database tests passed.
- SF5 and SF6 · 6dd3698. Verified version and build in Atlas, checked README steps against
  scripts, generated schemes and the isolated test command. No fresh data download.
- SF1–SF3 partial. Login service by login, Help manifest and four articles by help_text,
  build instructions by readme. Coordinator adapted appHELP models without the network image
  provider, added packaging checks and shortcut matching, plus a one-time registration policy.
  205 hostless Swift tests and 18 offline Python tests passed. No live login item changes.
  [Validation](../sessions/2026-12-17.md#usability-follow-ups) covers the intermediate build.
- Independent partial review by review found Help matching and login status issues. Fixed with
  regression coverage and tightened packaging and welcome checks. SF1–SF3 edits remain local
  and uncommitted until new UI placements are confirmed and the features are integrated.
  SF7 awaits that integration. No change to the signed release.

- User confirmed all three placements on December 17. SF1–SF3 and the SF7 integration
  fixes share 7a7f87b because the startup and Settings wiring depends on all three.
  The coordinator handled SF1, launch policy, routing, integration, resources and README.
  Fresh agents helpwindow (SF2 window and views) and logincontrol (SF3 checkbox, model
  and tests) owned separate files in parallel. Shared generation, builds and Atlas ran serially.
- SF7 · Independent reviewer review found that recording the Help shortcut could prevent
  access to Help. Rejected that combination for new recordings while preserving saved bindings.
  Atlas also exposed delayed search focus and leftover heading markup in snippets. Fixed
  both. The final Debug build, 209 hostless Swift tests, 18 Python tests, resource checks
  and [Atlas checks](../sessions/2026-12-17.md#integrated-usability-verification) passed.
  No development gates remain. Review the Debug app before preparing a new signed candidate.
