---
name: testing-without-the-mouse
description: Check a change to Save My Eyes fast on a Mac that someone is using, without ever moving or clicking their mouse. Use when testing, verifying or screenshotting app behaviour (windows, drags, presses, hovers, glows, card states, timings, copy that must fit), when about to run make test, and whenever a check seems to need a click, a drag or a synthetic mouse event.
---

# Testing without the mouse

The Mac this runs on is usually someone's desk, in use. **A check never moves or clicks the real pointer**: no `CGEvent` posting, no `CGWarpMouseCursorPosition`, no `cliclick`, no AppleScript clicks, no XCUITest. The owner stopped a session for doing this. Everything below gets its answer another way.

## Pick the cheapest check that answers the question

| You want to know | Use | Takes |
| --- | --- | --- |
| Is a rule right? (timings, limits, copy fits one line) | 1. A unit test on the pure type, with the time passed in | seconds |
| Is a window in the right place or the right size? | 2. A panel test on the real window | seconds |
| Does a drag, press or glow do the right thing? | 2. A panel test that calls the hook the gesture calls | seconds |
| What does every state look like? | 3. A dev tour plus region screenshots | under a minute |
| Did something happen in the running app, and when? | 4. The log | live |
| Does it feel right in the hand? | 5. The person, by hand | their call |

```
pure rules ──▶ real windows, driven by hooks ──▶ dev tour + screenshots ──▶ by hand
 (most checks live here)                                              (only the feel)
```

A bug found by hand becomes a test of kind 1 or 2 before it is fixed.

## 1. Pure rules, with time passed in

Behaviour that depends on time or geometry lives in small types with no clock and no window, so a test can ask about any moment at once. New behaviour of this kind goes into such a type first, and the view only draws it. Examples to copy:

- `WaitEscalation` (what the before-break card does after 0 s, 60 s, 10 minutes): `WaitEscalationTests`
- `CardDragRules` and `SpringBack` (how far the card may go, how it resists, how it settles): `CardDragRulesTests`
- `BeforeBreakWaitingCopy` (each message measured against the card's text column, so it never wraps): `BeforeBreakWaitingCopyTests`

For checks on the model itself, build `AppModel(settingsURL:calendar:devices:)` with a temporary settings file and the fakes in `PauseTestSupport.swift`.

## 2. Real windows, driven by hooks

`BeforeBreakPanelTests` opens the real card on the real screen and reads `panel.frame` back. Nothing is clicked. The test calls what the gesture would have called:

```swift
panel.show(on: screen)
RunLoop.main.run(until: Date().addingTimeInterval(0.3))        // let SwiftUI lay it out
panel.chrome.setGlowing(true)                                   // the 1-minute glow
panel.notePress(at: pointInWindow)                              // a mouse down, here
panel.chrome.onDragChanged?(CGSize(width: 4, height: -3))       // the drag moved this far
panel.chrome.onDragEnded?()                                     // let go
XCTAssertEqual(panel.frame.origin, origin)
```

- Throw `XCTSkip("no display")` when `NSScreen.main` is nil.
- If a gesture has no hook, add a small internal one to the window and test that. Do not post an event.

## 3. Dev tour and region screenshots

The debug build walks through its own states, so nobody presses anything:

```bash
SME_DEV_CARD=tour make run
```

- `SME_DEV_CARD=waiting` opens the long-break card and presses Wait by itself after a second.
- `SME_DEV_CARD=tour` then shows every waiting message, one waiting minute every 3 seconds, the countdown at 10 minutes and the quiet state after: all 13 states in well under a minute.
- `SME_DEV_WAIT_SECS=20` shortens the real timings instead (glow after 20 s of waiting, countdown again after 200 s).

Capture only the card's rectangle, silently, then compare the pictures (same height in every state, nothing cut off or wrapped):

```bash
screencapture -x -R 1100,40,440,200 state.png
```

To look at one view without starting the app, render it to a PNG from a temporary test (`NSHostingView` and `cacheDisplay(in:to:)`), look at the file, then delete the test.

A state that is slow to reach gets a dev aid like these (in `#if DEBUG`, see the `building-and-running` skill), not a script that clicks its way there.

## 4. The log

The app logs what it does with windows, for example `glow at (…) around the card at (…)`. Debug builds also print these lines to stderr.

```bash
log stream --level info --predicate 'subsystem == "com.ammadeo.savemyeyes"'
```

Add a `Log.info` line when a check needs a fact that cannot be seen (a frame, a moment), then read it here.

## 5. By hand

How a drag follows the pointer, how the spring back feels and whether a hover highlight is strong enough are for a person to judge. Say what to try and what to expect, and start a build for them only when they ask for one.

## Gotchas

- **`make run` and `make test` never at the same time.** The tests run inside the app, and `make run` quits every running copy first, so it kills a test run halfway ("Restarting after unexpected exit, crash, or test timeout"). A full `make test` takes about 30 seconds. If it reports a crash or timeout, read `build/Logs/Test/*.xcresult` and the log before retrying, and retry at most once.
- **Never leave `SME_DEV_CARD=long` running unattended.** Nobody presses Wait, so 5 seconds later a real long break covers the screen. Use `waiting` or `tour`.
- **`make run` quits the installed app too.** Open `/Applications/Save My Eyes.app` again when the testing is over.
- **The app is not the active one while its card is up.** SwiftUI's `onHover` does not fire and `NSCursor.set()` is ignored there, so a hover or cursor check done from a test host that is active proves nothing about the real app.
- **Stop what you started.** One test build at most, and no log streams or capture loops left behind.
- **Work in a separate git worktree outside Documents**, so the main checkout stays as it is and macOS does not ask for access to the Documents folder after every rebuild.
