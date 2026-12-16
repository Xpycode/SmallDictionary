# æsh

Offline German↔English word lookup for macOS. Press a hotkey anywhere, type a word in either
language, and translations appear as you type. The dictionary ships inside the app, so it works
without a network connection.

<!-- SCREENSHOT PENDING (app redesign in progress). Planned: 03_Screenshots/panel.png
![The æsh lookup panel showing translations for a German word](03_Screenshots/panel.png)
-->

## Features

- **One hotkey.** Option-Space opens a small panel over whatever you're doing; Escape closes it.
  The app has no Dock or menu-bar icon. Change the shortcut in Settings (Command-Comma while the
  panel is open).
- **Both directions, no switch.** Type German or English; the language is detected for you.
- **Ranked results.** Exact matches first, then words that start with your text, then words that
  contain it.
- **Forgiving spelling.** Case and accents are ignored, and `strasse` finds *Straße*.
- **Follow or copy a word.** Select a translation or synonym with the arrow keys. Press Return
  to look it up or Command-Return to copy it and close the panel. To swap these shortcuts,
  open Settings with Command-Comma and change **Return key**.
- **Fully offline.** About 275,000 entries from WikDict are bundled. The app makes no network
  connections at all.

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

The Xcode project and scheme retain the name `SmallDictionary` and produce `æsh.app`.

Requires Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and network access to
`download.wikdict.com` for the one-time data download.

```sh
./scripts/fetch-dictionary.sh          # downloads WikDict data, builds Resources/Dictionary.sqlite3
cd 01_Project && xcodegen generate     # project.yml is the source of truth
xcodebuild -project SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug build
xcodebuild test -project SmallDictionary.xcodeproj -scheme SmallDictionary
```

The dictionary database is a build-time download and is never committed. See
[`scripts/README.md`](scripts/README.md) for the data pipeline and the release script.

## Dictionary data

Dictionary data is provided by [WikDict](https://wikdict.com/), derived from
[Wiktionary](https://www.wiktionary.org/), and licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The credit also appears in the
app's About window.

<!-- LICENSE for the app code: not chosen yet (TASKS Inbox). Add a section here once LICENSE exists. -->

---

Made by [Luces Umbrarum](https://apps.lucesumbrarum.com/).
