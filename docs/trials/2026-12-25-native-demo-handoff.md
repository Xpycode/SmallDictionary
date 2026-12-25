# æsh native demo playback · 25 December 2026

**Pickup for the SmallDictionary project.** Prepare one Debug-only trial of “The British apology” through the real lookup panel. The user requested this handoff. Implementation, recording and rollout remain open. No app build or release change is part of this handoff.

## Start here

Work in /Users/sim/ProgrammingProjects/1-macOS/SmallDictionary. Read its AGENTS.md, CLAUDE.md and docs/PROJECT_STATE.md first. Inspect current changes before editing. At handoff, the app was on fix/ash-shortcut-upgrade at 1b64978 with dirty documentation and local screenshots. The signed 1103 candidate awaits manual acceptance. Preserve it, the 1102 comparison build, the active lookup plan and all existing gates. Respect the app project's no-Atlas and desktop limits. No installation, signing, network access or live profile changes.

Use /Users/sim/ProgrammingProjects/8-PublishingMarketing/02_Apps/Aesh/ for the creative material.

- friends.html has 13 ten-second concepts. Select 01 The British apology, Book spine, dark, sign-off on. Use it for pacing, branding and framing only. The user likes the overall composition. The live typography trial failed visual review.
- Scripts/british-apology.json is a proposed input fixture. It has no native consumer yet. Keep scripts in this marketing folder so future changes require no app rebuild.
- stories.md contains the words and jokes. friends.srt belongs to the older Gift pilot. The external reel.swift keyboard driver targets installed 1102 and has never been live-tested. Keep it out of the native playback path.

## Why native

The user’s recording at /Users/sim/Desktop/Screen Recording 2026-12-25 at 20.08.14.mov shows panel height changes around 4.7–5.2 and 6.8–7.9 seconds in an earlier browser version. Keep private desktop material out of exports. Holding the last answer hid live typing. The later fixed-height HTML trial restored live prefixes with a 50 ms delay and a 65 ms crossfade. The user still saw letters resize. HTML uses 20 for related rows and 24 for exact rows. That difference is a likely cause. Do not copy it. Inspect the separate effects of match highlighting, font weight, wrapping and row positions.

## Proposed first slice

1. In Debug Settings, add a Developer section with a folder chooser, script picker, refresh, countdown, play and stop. Read the selected folder when opening or refreshing the picker and reload the chosen file before each run. Include a resettable demo text size and fixed panel height. Keep the existing three themes and appearances. Compile demo controls and runner out of Release.
2. Parse local JSON as data only. Validate version, action names, text lengths, time bounds, increasing non-overlapping steps and one interval per gap between Swift Characters. Reject malformed files before playback. No executable commands, network, automatic execution or arbitrary file actions.
3. Drive the normal query update path on the main actor. Use a cancellable monotonic clock with absolute deadlines. Let æsh perform its own debounce, cancellation, ranking and selection. Avoid synthetic desktop events, pasted input, fabricated answers or a second search engine. Isolate recents, personal entries and preferences. Escape, dismissal, interruption, failure and normal completion must cancel outstanding work and restore ordinary behaviour.
4. Pin the panel top and bottom during the lookup sequence. Use the same font size, weight, baseline and columns for a word as it moves from related to exact. Highlight by colour. Allow clipping or scrolling within a stable viewport. Start with native transitions and measure before adding animation. Keep this presentation scoped to a demo run.
5. Give the user a neutral warm grey backdrop (#DEDDD9) and a countdown outside the ten seconds. The user records a selected region with QuickTime. Keep controls, notifications, personal data and the pointer out of frame. Preserve room above and below for the vertical 9:16 edit. Captions and branding can be added in editing. The optional sign-off is display-only, with results hidden and no query or history write.

## Pilot semantics and review

All times are milliseconds from the end of the countdown. At each step, show the first character at atMs plus any startDelayMs. Each interval advances to the next character. Replace selects the old query and replaces it with the first new character in one edit. Hold until the next deadline. Signoff hides results at 8110, then types the series line and holds through 10000. No extra lookup delay is encoded.

| First key | Completed query | Expected first German translation |
| --- | --- | --- |
| 280 | sorry | Entschuldigung |
| 2868 | excuse me | Entschuldigung |
| 5572 | pardon me | Entschuldigung |

Check the current bundled data before capture. The joke depends on all three answers being identical. Compare “pardon m” and “pardon me” frame by frame. The headword should retain its size while the match changes category. Keep partial matches visible and the footer stationary. Review the first film with the user before converting any others.

Test the parser and clock with deterministic time, including cancellation, Unicode æ, invalid input and a changed file loaded without rebuilding. Verify no demo UI in Release, no recent-query writes and no effect on normal layout after exit. Follow the app's testing rules. Record actual checks separately from the user's visual acceptance.
