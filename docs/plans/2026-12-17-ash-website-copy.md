# æsh website copy requirements

Date: December 17, 2026

Requirements for a later, separately authorized edit of the website source at
`/Users/sim/ProgrammingProjects/3-Websites/App-Websites/APPS/apps.lucesumbrarum.com`.
Nothing here has been applied. Button labels are PROPOSED and pending gate A1
("Release Notes…" recommended; alternative "Check for Updates…").

## 1. Display name

Change the display name SmallDictionary to æsh. The slug `smalldictionary` must stay.

- `public/apps.json:469` — `"name": "SmallDictionary"` (slug at line 468).
- `scripts/lib/app-navigation.cjs:34` — `['smalldictionary', 'SmallDictionary'],`.
- Related pages that still say SmallDictionary and need review in the same pass:
  `public/smalldictionary/changelog.html` (title, h1 at line 41, nav label) and
  `public/apps/smalldictionary.html` (title line 6).

## 2. Privacy sentence

Existing wording to keep consistent: `public/apps/smalldictionary.html:126`
("Everything stays on your Mac. No accounts, no network, no telemetry.") and the
`NETWORK: none` line at `public/apps/smalldictionary.html:88`.

Add: "The app makes no network requests. The Send Feedback, Leave a Tip and Release Notes
buttons open your browser, and the link passes only the product slug and, for feedback,
the version."

## 3. Changelog entry for 1.1.0

File: `public/smalldictionary/changelog.html`. Format: releases are `<section aria-labelledby="v1-0-0">`
blocks (lines 51-62) with `<h2 class="sec" id="v1-0-0"><span class="no">01</span> <span>1.0.0 ·
<time datetime="2026-12-11">11 December 2026</time></span></h2>` and a `<ul>` of `<li>` items.
Add a newest-first `v1-1-0` section above it and renumber. Also update the LATEST version
(line 43), the release record paragraph (line 49) and the RELEASED date once 1.1.0 ships.

Content:

- Settings gains Send Feedback…, Leave a Tip and Release Notes… buttons that open your browser.
- Still fully offline: the app itself makes no network requests.
- Upgrading from SmallDictionary 1.0.0: install æsh.app, then delete SmallDictionary.app.
  Both share a bundle ID and would fight over the hotkey and login item.

## 4. Gate C checks

Verify without submitting the feedback form or paying:

- The feedback form opens with æsh and the version preselected.
- The tip page shows æsh.
- The changelog page loads with the 1.1.0 entry.
