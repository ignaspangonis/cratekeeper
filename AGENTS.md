# Cratekeeper agent rules

## The real library

- The app always opens `~/Music/Music`. Never add a setting or a saved path that changes that.
- Never trash, clone or write state inside `~/Music/Music` during development. Run against it only with `--read-only`, and ask the user before any action that changes files there.
- Never write to rekordbox files.

## Fixtures

- Open a fixture only with `--root <fixture folder>`. A `--root` run uses the `io.github.cratekeeper.dev` settings store, so nothing from it reaches the real app.
- Never save a fixture path, or any other fixture state, to the standard settings store or to the real library.
- After testing with a fixture, quit the app. The user's next plain launch must show `~/Music/Music`.
- Tests build `AppModel` with `musicFolder: nil` and their own `UserDefaults` suite. Keep it that way, or a test run opens the real library.
