# Implementation Plan — æsh release readiness

## Release blockers

The user approved recording the [December 16 ship audit](../sessions/2026-12-16.md#ship-audit).
Both fixes passed Debug verification. SmallDictionary 1.0.0 is the published version.

- [x] **ASH-1 — Recover when the lookup shortcut cannot register.** Previously, startup
  only logged failures. If the saved shortcut fails, tell the user
  which shortcut works and make Settings reachable. If Option-Space also fails, let the user
  choose a working shortcut without needing the panel. Test both failures with simulated
  registration errors and isolated preferences. Verify that failed attempts preserve the
  saved binding and a successful replacement works after relaunch.
- [x] **ASH-2 — Handle the upgrade from SmallDictionary to æsh.** Follow
  [D-0013](../decisions.md#d-0013--publish-as-æsh-and-keep-the-smalldictionary-bundle-identifier-2026-12-16).
  Document how to switch apps and handle the case where SmallDictionary is still running.
  Keep the existing preferences domain. Verify that only æsh handles the shortcut after the
  upgrade, including after Restart. Reuse ASH-1 recovery if registration fails.

## Release verification

**Complete 5/5 on December 17, 2026.** Both fixes and all three release checks passed.
Keep the [v1.1 backlog](../TASKS.md#backlog) separate.

- [x] **R1 — Package after the final fix.** Record the source revision, build time, new
  version and higher build number, and DMG SHA-256. Verify Developer ID, hardened runtime,
  notarization, staple validation, Gatekeeper acceptance of the DMG and mounted app,
  both databases and credits.
- [x] **R2 — Clean install.** In an isolated test account, install R1 and test offline.
  Option-Space should focus lookup. Verify Haus → house, house → Haus, strasse → Straße,
  keyboard selection, lookup, copy and dismissal. Check the spine and bookmark in light
  and dark appearances and confirm the version and readable credits in About.
- [x] **R3 — Upgrade.** Use separate isolated starting states. From 1.0.0, preserve a custom
  shortcut and expect the new defaults Book spine and Look up. From the SynonymRows preview,
  preserve a custom shortcut, Indigo bookmark and Copy and close. Follow the upgrade guidance
  with the previous app running. Verify the executable path, a single panel per summon,
  saved settings and shortcut ownership before and after Restart. Record results for both paths.

## Release execution log

- **ASH-1 → ASH-2, 2026-12-16, `eeb903c`.** Serial work by the coordinator because both
  tasks change the same startup callback, recovery state, recorder and tests. Independent
  review by `review_ash` caught retry messages hiding recovery status. Fixed and covered by tests.
  193 hostless tests passed. Atlas verified recovery, the temporary fallback, persistence after
  Restart and shortcut ownership across the SynonymRows → æsh transition. The old process kept
  the shortcut until it quit. After Restart only æsh opened a panel. See
  [verification and cleanup](../sessions/2026-12-16.md#shortcut-recovery-and-upgrade).
- **R1–R3, 2026-12-16 to 17.** Coordinator ran packaging then both acceptance cases serially
  because they share the signed artifact and the helper preference domain. [R1 evidence](../sessions/2026-12-16.md#signed-release-candidate)
  covers the user-approved 1.1.0 build 1100 from `eeb903c`. [R2 and R3 evidence](../sessions/2026-12-16.md#signed-app-tests)
  covers clean offline use, light appearance and upgrades from 1.0.0 and SynonymRows.
  R2 remained open for the two dark themes. No additional code commit, push or publication.
- **R2, 2026-12-17.** Coordinator checked the [signed app and helper settings](../sessions/2026-12-17.md#signed-dark-mode-preflight)
  serially because both themes share one app and helper login. Signature and hashes passed.
  Dark appearance was blocked pending an isolated dark session or permission to change
  and restore the shared helper's appearance. No commit for this incomplete check.

- **R2 completed, 2026-12-17.** With permission, the coordinator tested both themes in
  sequence on the same offline signed build. [Dark mode and cleanup](../sessions/2026-12-17.md#signed-dark-mode-verification)
  passed. The earlier clean install and light appearance checks apply to the same executable.
  R1, R2 and R3 verify `eeb903c` without changes to the app. The local documentation commit
  “Archive æsh 1.1.0 release checks after signed dark mode verification” records the results.
  No open acceptance checks. Run `/check ship` before release. No publication authorized.
