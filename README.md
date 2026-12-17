# æsh

Offline German↔English word lookup for macOS. Press a hotkey anywhere, type a word in either
language, and translations appear as you type. The dictionary ships inside the app, so it works
without a network connection.

<!-- SCREENSHOT PENDING (app redesign in progress). Planned: 03_Screenshots/panel.png
![The æsh lookup panel showing translations for a German word](03_Screenshots/panel.png)
-->

## Features in æsh

- **One hotkey.** The welcome window shows your shortcut once. Option-Space opens the
  lookup panel by default. Escape clears your search. If the
  field is already empty, Escape closes the panel. The app has no Dock or menu-bar icon.
- **Settings.** Press Command-Comma in the panel to change the lookup shortcut or theme,
  or turn on Launch at Login.
- **Offline Help.** Press Command-Shift-Question Mark in the panel or Settings, or click
  Help in Settings to search keyboard commands and troubleshooting tips.
- **Both directions, no switch.** Type German or English and æsh detects the language.
- **Ranked results.** Exact matches first, then words that start with your text, then words that
  contain it.
- **Forgiving spelling.** Case and accents are ignored, and `strasse` finds *Straße*.
- **Follow or copy a word.** Select a translation or synonym with the arrow keys. Press Return
  to look it up or Command-Return to copy it and close the panel. To swap these shortcuts,
  open Settings with Command-Comma and change **Return key**.
- **Fully offline.** About 275,000 entries from WikDict are bundled. The app makes no network
  connections at all.

## Feedback, tips and release notes

Settings has **Send Feedback…**, **Leave a Tip** and **Release Notes…** buttons. Each opens a page
in your default browser. The feedback form is public only after you tick the consent box and
submit it, and tipping is optional. The link carries only the product name, plus the version for
feedback. æsh itself still makes no network requests. æsh 1.1 has no automatic updates, so
upgrading means installing the new version yourself.

## Download

The [current download](https://apps.lucesumbrarum.com/apps/smalldictionary.html) is
SmallDictionary 1.0.0, a free, Developer ID signed and notarized DMG.
Builds from this source use the new name **æsh**.

Requires macOS 15 or later (Apple silicon and Intel).

## Upgrading from SmallDictionary

The new app has a different filename, so copying it into Applications can leave both apps
installed. Quit SmallDictionary first. If your version has no Quit button in Settings, open
Activity Monitor, select SmallDictionary, click Stop and choose Quit. Wait for it to exit.
Open `æsh.app` in `/Applications`. If æsh already opened with a warning about SmallDictionary,
click Restart in æsh Settings once the old app has exited. Use only æsh from then on.
If you added SmallDictionary to Login Items, remove that entry so it won't start again.

Try your saved shortcut. It should open one lookup panel. Version 1.0.0 saved only the shortcut.
Newer previews also saved the theme and Return key action. If the shortcut is unavailable,
open æsh again in Finder to bring up Settings and choose a working shortcut. A temporary
Option-Space fallback leaves your saved choice intact.

## Build from source

Use Xcode 16 or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and Python 3.11 or
later. Run the commands from the repository root.

### Prepare the data

On a fresh checkout, build **both** databases before running XcodeGen so it includes
`Dictionary.sqlite3` and `WordInfo.sqlite3` in the app. Git ignores both files. The first
build needs network access and room for about 3.1 GB of source archives plus build outputs.

The [WordInfo manifest](scripts/wordinfo/sources.json) pins the WikDict database and the
OpenThesaurus, Open English Wordnet and Kaikki archives by SHA-256. Skip the first command
if you already have the matching WikDict database. Omit `--fetch` to use local archives.

```sh
./scripts/fetch-dictionary.sh
python3 scripts/wordinfo/sources.py --fetch
python3 scripts/build-wordinfo.py --manifest scripts/wordinfo/sources.json --verify-sample
```

Download URLs can change to newer snapshots. If a checksum fails, stop and restore the
matching data from a trusted copy. See the [data and release guide](scripts/README.md)
for cache locations and snapshot updates.

### Build the app

The `SmallDictionary` scheme builds `æsh.app`.

```sh
(cd 01_Project && xcodegen generate) &&
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug build
```

### Run the tests

The hostless `SmallDictionaryChecks` scheme runs tests without launching æsh or registering
its global shortcut. For routine checks, exclude the tests that display real windows.

```sh
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks \
  -skip-testing:SmallDictionaryTests/PanelControllerTests
```

**Interactive tests only.** Run these separately in a graphical macOS session where it's
safe to show and hide panels and monitor clicks outside them.

```sh
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionaryChecks \
  -only-testing:SmallDictionaryTests/PanelControllerTests
```

## Dictionary data

Translations are provided by [WikDict](https://wikdict.com/), derived from
[Wiktionary](https://www.wiktionary.org/), and licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The credit also appears in the
app's About window. The [WordInfo credits](01_Project/SmallDictionary/Resources/WordInfoCredits.txt)
cover the additional sources and licenses for synonyms, related words and word origins.

<!-- LICENSE for the app code: not chosen yet (TASKS Inbox). Add a section here once LICENSE exists. -->

---

Made by [Luces Umbrarum](https://apps.lucesumbrarum.com/).
