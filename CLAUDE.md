# SmallDictionary

## Quick Start

No Xcode project exists yet — it is created in `01_Project/` during the first
implementation wave (see `docs/PROJECT_STATE.md` → Next). Once created:

```bash
# Build
xcodebuild -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary -configuration Debug build

# Run tests
xcodebuild test -project 01_Project/SmallDictionary.xcodeproj -scheme SmallDictionary
```

## Tech Stack

- Swift 6.0 / SwiftUI + AppKit — minimal macOS agent app (LSUIElement: no Dock/menu-bar icon)
- Minimum deployment: per-app, see `14_project-identity.md` (proposal: macOS 15.0 — open in spec)
- Architecture: MVVM with Actors
- Data: bundled WikDict SQLite (de-en + en-de, CC-BY-SA 4.0) — fully offline
- Distribution: direct, Developer ID signed + notarized (Gumroad/site), like LaunchAway

## Project Structure

```
01_Project/        # ALL Xcode/code
02_Design/         # Design sources, icon
03_Screenshots/    # Screenshots for release
04_Exports/        # Builds, DMGs (gitignored)
docs/              # Directions: PROJECT_STATE, spec, decisions, sessions
```

```
Models/            # Pure data structs (Codable, Sendable)
Services/          # Business logic (actors), e.g. DictionaryStore over SQLite
ViewModels/        # UI state (@MainActor, @Observable)
Views/             # SwiftUI components (hotkey panel, results)
Resources/         # Assets, bundled SQLite databases
```

## Rules

### Threading
- ViewModels: Always `@MainActor`
- Services: Always `actor`
- Never access shared state from multiple threads without synchronization

### Error Handling
- Never use `try?` to swallow errors
- Log errors with context
- Show user-facing errors appropriately (e.g. missing database banner)

### State Management
- Use `@Observable` for view models
- Reassign parent when mutating nested structs
- Use `@State` only for view-local state

### Data
- WikDict SQLite files are build-time downloads (script), gitignored, never committed.
- WikDict/Wiktionary attribution (CC-BY-SA 4.0) must appear in the About UI.

## Current Focus

Setup + spec complete. Resolve spec open questions, then `make-plan` → first
implementation wave. See `docs/PROJECT_STATE.md`.
