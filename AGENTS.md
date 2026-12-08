# SmallDictionary — Codex instructions

Read `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/CLAUDE.md` for project facts, build commands and safety constraints;
its host-specific tool mechanics apply only to that host.

Current state: `/Users/sim/ProgrammingProjects/1-macOS/SmallDictionary/docs/PROJECT_STATE.md`. Preserve its plans, gates and handoff pointers.

<!-- DIRECTIONS-PROJECT:START -->
## Shared Directions workflow

- **Local master:** `/Users/sim/ProgrammingProjects/0-DIRECTIONS/__DIRECTIONS`.
- For Directions commands, use the installed Directions skill in Codex or read the master's
  `commands/<name>.md` completely. Slashless forms work too. Approved-plan continuation uses
  `commands/execute.md`; status alone does not authorize execution.
- Resolve shared `reference/...` from that master. Read universal guidance there on demand;
  use the relevant host global template's routing section if global guidance is unavailable.
  Report a missing master instead of using copied universal guides.
- Retained numbered guides in `docs/` are legacy references, not workflow authority. Preserve
  their project-specific additions; consult them only for relevant historical/project evidence.
- Preserve existing state, selected plans, open gates and session history. Legacy task/state
  reconciliation is separate work; never mark a manual gate complete from an old checkbox.
- Before builds/tests, read the master's `34_testing.md` and inspect startup effects. Desktop/app
  control requires explicit user permission; older automatic quit/launch instructions do not grant it.
  Give full absolute paths for user-operated file/app steps. Preserve dirty work and user limits.
<!-- DIRECTIONS-PROJECT:END -->

## Project Rules

- Agent app (LSUIElement): no Dock or menu-bar icon; global hotkey opens the lookup panel.
  Default hotkey must not collide with LaunchAway's Option-Command-Space or the system's
  Command-Control-D.
- Fully offline: no network calls anywhere in the app. WikDict SQLite databases are
  build-time downloads, gitignored, bundled into Resources.
- WikDict/Wiktionary data is CC-BY-SA 4.0: attribution must ship in the About UI.
- Bundle ID `com.lucesumbrarum.SmallDictionary`, team `FDMSRXXN73`, Swift 6, hardened runtime.

## Validation

```bash
# Once the Xcode project exists (first implementation wave):
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug build
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary
```

## Known Gotchas

- WikDict is one-directional per database: `de-en.sqlite3` has German headwords only,
  `en-de.sqlite3` English headwords only. Bidirectional lookup needs both (D-0004).
- `simple_translation` is the fast lookup table; `translation` has per-sense detail.
