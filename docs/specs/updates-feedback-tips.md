# Updates, feedback and tips for æsh 1.1

Draft for review · December 17, 2026 · Split into two phases after review the same day

## Problem

Someone using æsh has to revisit the website to discover a fix, report a problem or tip
the developer. Build 1101 has no controls for these actions. The user chose to plan all
three, including automatic updates. Keep the existing app and reuse the publisher’s
update tools and web pages. Reconsider the approach if it requires a new server, an
account, payment handling or access to dictionary activity.

## Proposed solution

**Phase 1 (æsh 1.1, [Plan 1](../plans/2026-12-17-ash-support-links.md)).** Browser actions only:
**Send Feedback…**, **Leave a Tip** and a release-notes action that opens the æsh changelog.
The app stays fully offline. **Phase 2 ([Plan 2](../plans/2026-12-17-ash-updates.md), deferred)**
replaces the release-notes action with Sparkle’s **Check for Updates…** and adds
**Automatically check for updates**. Phase 2 waits for approval of the network exception and
for LaunchAway to pass its own signed update test.

Open Settings from the lookup panel. In the About section, under the version and above
the translation credits, offer the actions; phase 2 places **Automatically check for updates**
directly below them. Keep the lookup panel, credits and bottom row unchanged. A row between
About and the bottom row is the alternative. Confirm placement before adding controls.

| Action | What the user sees | What leaves the Mac |
|---|---|---|
| Check for Updates… | A result now, including a retryable error when offline. An available update offers release notes, installation or deferral. | A request for the æsh update feed. A download starts only after the user chooses it. |
| Automatically check for updates | Off initially. Once enabled, the setting persists. A scheduled check can flag an available update in Settings without interrupting typing. Turning it off stops future checks. | The same update requests, on Sparkle’s schedule. No system profiling or telemetry. |
| Send Feedback… | The browser opens the publisher’s form with æsh and its version preselected. The user sees the public posting notice and decides whether to submit. | The browser receives the product slug and version (at most 20 characters, the form’s limit). Opening the form submits no report. |
| Leave a Tip | The browser opens the æsh support page. Closing it returns to normal use with no payment or change to the app. | The browser receives only the product slug in the link. If the user continues to Ko-fi, the site passes the slug along. |
| Release notes (phase 1) | The browser opens the æsh changelog so the user can compare versions. | The browser receives the page address only. |

These are proposed defaults. Automatic checking with an installation prompt follows
LaunchAway. Unattended downloads and silent installation are outside this proposal.

## Privacy and compatibility

The [original spec](offline-word-lookup.md) and repository instructions currently
prohibit all in-app networking. Approval must cover a narrow exception for Sparkle
update checks, release information and approved downloads. Until then, keep that
rule in force. Limit update destinations to the approved HTTPS feed and artifact hosts.
Document normal web request metadata. Never include queries, results, history,
clipboard contents, local paths, logs or device identifiers in outgoing data.
The dictionary, suggestions, synonyms, origins, settings and Help work without a connection.

Prefer the existing browser form over an in-app submission client to limit the exception.
The local website source uses the stable slug `smalldictionary` for both pages and
still displays SmallDictionary. Preserve the slug and existing links. Verify the public
display name changes to æsh before acceptance. Proposed destinations on
`https://apps.lucesumbrarum.com` are `/feedback.html?app=smalldictionary&v=<version>`
and `/donate.html?app=smalldictionary`. Construct the links with URL components.
Verify both destinations without posting a report or making a payment.

## Acceptance

Phase 1 covers cases 1, 4 and 5 (case 1 with no update control at all). Phase 2 covers all five.

1. With checking off, launching, looking up Haus and opening Help produce no app
   network requests. With the network blocked, house still translates back to Haus.
   A failed update check leaves lookup, shortcuts and Settings responsive.
2. With checking on, a scheduled newer build gives a visible reminder when Settings
   opens. Deferral leaves the current app running. A manual check works when automatic
   checking is off. Repeated clicks cannot create overlapping sessions.
3. Given two update-capable signed test builds, choosing Install replaces the first
   with the newer one. Verify one running agent, its version, saved shortcut, theme,
   Return behavior, working lookup and offline Help after relaunch. Equal, older,
   invalidly signed or modified packages cannot replace the installed app.
4. With a browser available, each support action opens only the intended page and
   correct product. If macOS cannot open the link, the user sees a recovery action.
   No browser opens on startup. The app never reports a submission or payment as successful.
5. At minimum Settings size and in light and dark appearances, labels remain readable,
   keyboard and accessibility actions work, and the Help, Restart and Quit buttons and
   attribution remain accessible. Check interaction with the known shortcut recorder
   Tab issue separately. A failure to reach a new control needs review.

## Distribution and limits

Use the [Sparkle distribution guide](https://sparkle-project.org/documentation/) and
[settings reference](https://sparkle-project.org/documentation/customization/).
Keep the bundle identifier and macOS 15 minimum. Existing SmallDictionary 1.0.0 and
æsh build 1101 lack an updater. Their first upgrade remains a manual install.
Never advertise those builds as capable of receiving an automatic update.

No separate dictionary updates, account, analytics, custom scheduler, embedded payment
UI or silent installs. Feed location, signing key custody, consent defaults, browser
feedback and layout remain proposals for approval. See [Plan 1](../plans/2026-12-17-ash-support-links.md) and [Plan 2](../plans/2026-12-17-ash-updates.md).
