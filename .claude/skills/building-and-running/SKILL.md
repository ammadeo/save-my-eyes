---
name: building-and-running
description: Build, run, test and release Save My Eyes (native macOS app in Swift) with make, and jump a debug build straight into a state with the SME_DEV_* dev aids. Use when building or starting the app, reaching a specific state quickly (a break, the open menu, the before-break card, a paused state), adding a Swift file or a new dev aid, or making and installing a release.
---

# Building and running

Needs Xcode 26 or later and xcodegen (`brew install xcodegen`). The app only builds on a Mac: on any other machine, stop and ask for the build to be run on one.

## Commands

| Command | Does |
| --- | --- |
| `make build` | Debug build |
| `make test` | All XCTest tests; prints only failures and the `Executed N tests` summary |
| `make run` | Quits every running copy, then starts the debug build with the dev aids below |
| `make release` | Release build of `Save My Eyes.app` |
| `make dist` | Universal DMG in `dist/`; signed and notarized by itself when a Developer ID certificate is on the Mac (setup in the README) |
| `make install` | `make dist`, then replaces the app in `/Applications` and starts it |

Every target regenerates `SaveMyEyes.xcodeproj` from `project.yml` first. The project file is not committed: change `project.yml`, never the project.

## Dev aids: start in the state you need

Set them in front of `make run`. They exist only in debug builds.

```bash
SME_DEV_EVERY_SECS=8 SME_DEV_OPEN_MENU=1 make run
```

| Variable | Effect |
| --- | --- |
| `SME_DEV_EVERY_SECS=8` | Every break delay becomes 8 seconds, so the first break fires after 8 s |
| `SME_DEV_OPEN_MENU=1` | Opens the menu at startup; `settings` or `stop-protection` opens that pane |
| `SME_DEV_MICROPHONE=20` | The microphone reads as in use for the first 20 s (paused state, pause bars in the menu-bar icon). Needs "Pause breaks while camera or microphone is on" switched on |
| `SME_DEV_MEETING=30` | A calendar event "Holiday" started a minute before launch and lasts 30 min (paused state with "Ignore this event"). Needs "Pause breaks during calendar events" switched on; works without calendar access. Each launch makes a new one, so one ignored before shows again |
| `SME_DEV_SUN=up` | The sun reads as up (`down` for down), for the day or night break ideas |
| `SME_DEV_CARD=long` | A long break is due at startup, so the before-break card opens at once |
| `SME_DEV_CARD=waiting` | As `long`, and the card presses Wait by itself after a second |
| `SME_DEV_CARD=tour` | As `waiting`, then every waiting message, one waiting minute every 3 s |
| `SME_DEV_WAIT_SECS=20` | The card glows after 20 s of waiting and counts down again after 200 s (instead of 1 and 10 minutes) |
| `SME_DEV_AUTOSTART=1` | Lets a debug build register itself as a login item (release builds always do) |

### Adding a dev aid

When a state takes clicks or minutes to reach, add an aid instead of scripting the clicks:

1. Read the variable with `ProcessInfo.processInfo.environment[...]` inside `#if DEBUG`, next to the code it changes, and log what it did with `Log.info("startup", ...)`.
2. Add it to the `open ... --env` line of the `run` target in the `Makefile`, in the same form as the others, and to the comment above that target.
3. Add a row to the table above.

## Where things are

- Code: `SaveMyEyes/<group>/<File>.swift`. Groups: `Core` (settings, scheduler, break state, model, pure rules), `Calendar` and `Devices` (the meeting pause sources), `Ideas` (break idea sets, sun rules), `Windows` (AppKit windows and panels), `Views` (SwiftUI), `App` (entry, login item, notification), `Resources`.
- Tests: `SaveMyEyesTests/` (XCTest). A new `.swift` file in either folder is picked up by the next `make` target.
- A view used by only one parent carries the parent's name as a prefix: `BreakView` → `BreakCountdownClock`, `BreakIdeaCard`.
- Settings: `~/Library/Application Support/com.ammadeo.savemyeyes/settings.json`; debug builds use `settings-dev.json` beside it, so a test build never changes the real settings.

## Gotchas

- **`make run` passes only the variables listed in the Makefile.** It starts the app with `open --env`, which does not inherit the shell's environment. An aid that is missing from that line is silently ignored. `SME_DEV_AUTOSTART` is not on that line today.
- **`make run` quits the installed app.** It runs `pkill -x "Save My Eyes"`, and so does `make install`. Open `/Applications/Save My Eyes.app` again after testing. It also kills a `make test` run in progress, because the tests run inside the app.
- **Under XCTest the app skips its own startup** (`AppDelegate.isRunningTests`), so tests build the model and windows they need themselves.
- **With the repo under Documents, Desktop or Downloads, `make test` makes macOS ask for folder access after every rebuild.** Use a worktree elsewhere, or `make test DERIVED=<a folder outside Documents>`.
- **The before-break card counts down 5 seconds and then starts a real break that covers the screen**, unless Wait is pressed. Do not leave `SME_DEV_CARD=long` running unattended; `waiting` and `tour` press Wait themselves.
- Before checking behaviour in a running build, read the `testing-without-the-mouse` skill: a check never moves or clicks the real pointer.
