<img src="assets/logo.png" alt="Cratekeeper logo" width="128">

# Cratekeeper

Cratekeeper is a Mac app for thinning out a DJ music folder. It shows one track at a time, oldest and biggest first, and you trash, keep or favourite it with one key.

![The Cratekeeper deck showing one track card](assets/deck.png)

- **Deck.** Ranks each track by age and size. Tracks rekordbox has played sink to the bottom. Old folders that rekordbox never played show up as one "whole folder" card.
- **Duplicates.** Finds exact copies (same bytes) and near duplicates (same artist and title). Same-bytes copies in different folders become APFS clones: every file stays at its path, but the copies share disk space.
- **History.** Lists every action. Trash, keep, favourite and send can be undone, also after a restart.

## Safety

- Trash moves files to the macOS Trash. Cratekeeper never deletes a file.
- Cratekeeper only reads rekordbox. It copies `~/Library/Pioneer/rekordbox/master.db` and reads the copy.
- App state lives in `<library>/.cratekeeper/`. In read-only mode it lives in `~/Library/Application Support/Cratekeeper/preview/`, and no file in the library changes.

## Requirements

- macOS 14 or later
- Swift 6 (Xcode 16 or the Swift toolchain)

## Build and run

Build and run from source:

```bash
swift run Cratekeeper
```

Build `build/Cratekeeper.app`:

```bash
scripts/bundle.sh
```

Set `VERSION` to change the app version (default `0.1.0`).

Open read-only:

```bash
open build/Cratekeeper.app --args --read-only
```

## Keys

| Key | Action |
| --- | --- |
| D | Trash |
| K | Keep (hide for 24 months) |
| F | Favourite (clone into `{year} favourites`) |
| 1–9 | Clone into a pinned folder |
| Space | Play from 30% |
| ⌘Z | Undo |
| ⌘1–⌘4 | Deck, Duplicates, History, Settings |
| ? | All keys |

## Print the deck

Print the ranked deck in the terminal, without opening the app or writing any file:

```bash
swift run Cratekeeper --print-deck ~/Music/Music --archive "_FLAC Archive" --limit 50
```

- `--archive <folder>`: leave this folder out of the deck. Repeat for more folders.
- `--limit <n>`: print the first `n` cards.
- `--rekordbox-xml <file>`: read rekordbox from an exported XML file instead of `master.db`.

## Code layout

- `CratekeeperCore`: the library with no UI. It holds scanning, ranking, duplicates, rekordbox, file actions, undo and `DeckState` (the deck and how each action changes it).
- `Cratekeeper`: the SwiftUI app. `AppModel` wires one model per feature: `LibraryModel` (open, rescan, trash, undo), `DeckModel`, `DuplicatesModel`, `TagModel`, `SettingsModel`, and `Feedback` (banner, stamp, confirmations). Each view reads only the models it needs. Deck keys map to a `DeckCommand`, which `AppModel.run` carries out, so tests can drive the deck without a window.

## Test

```bash
swift test
```

- `CratekeeperCoreTests` covers the core on temp files.
- `CratekeeperTests` drives the app models against a temp library, with no UI and no real rekordbox.

GitHub Actions runs `swift test` on every push and pull request.

Cratekeeper always opens `~/Music/Music`. For development, `--root <folder>` opens another folder instead and keeps its settings apart from the real app.

To try the app on real files without risk, make a fixture library. The script clones 260 random tracks from `<music folder>` into `<new folder>` and lays them out with old folders, copies and an archive. It only reads `<music folder>`.

```bash
scripts/make-fixture.sh "<music folder>" "<new folder>"
open build/Cratekeeper.app --args --root "<new folder>"
```

## License

MIT
