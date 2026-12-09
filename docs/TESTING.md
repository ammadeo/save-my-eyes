# Testing the app fast, without touching the mouse

The Mac this runs on is usually someone's desk, in use. **A check never moves or clicks the real pointer**: no `CGEvent` posting, no `CGWarpMouseCursorPosition`, no `cliclick`, no AppleScript clicks, no XCUITest. Everything below gets its answer another way. What only a hand can judge (how a drag or a hover feels) is left to the person, who tries it when they choose.

## Pick the cheapest check that answers the question

| You want to know | Use | Takes |
| --- | --- | --- |
| Is a rule right? (timings, limits, copy fits one line) | A unit test on the pure type, with the time passed in | seconds |
| Is a window in the right place or the right size? | A panel test on the real window | seconds |
| Does a drag, press or glow do the right thing? | A panel test that calls the same hook the gesture calls | seconds |
| What does every state look like? | A dev tour plus region screenshots | under a minute |
| Did something happen in the running app, and when? | The log | live |
| Does it feel right in the hand? | The person, by hand | their call |

```
pure rules ──▶ real windows, driven by hooks ──▶ dev tour + screenshots ──▶ by hand
 (most checks live here)                                              (only the feel)
```

## 1. Pure rules, with time passed in

Behaviour that depends on time or geometry lives in small types with no clock and no window, so a test can ask about any moment at once:

- `WaitEscalation` (what the before-break card does after 0 s, 60 s, 10 minutes): `WaitEscalationTests`
- `CardDragRules` and `SpringBack` (how far the card may go, how it resists, how it settles): `CardDragRulesTests`
- `BeforeBreakWaitingCopy` (one message per minute, both languages, each measured against the card's text column so it never wraps): `BeforeBreakWaitingCopyTests`

New behaviour of this kind goes into such a type first, and the view only draws it. For checks on the model itself, build `AppModel(settingsURL:calendar:devices:)` with a temporary settings file and the fakes in `PauseTestSupport.swift`.

## 2. Real windows, driven by hooks

`BeforeBreakPanelTests` opens the real card on the real screen and reads `panel.frame` back. Nothing is clicked. The test calls what the gesture would have called:

```swift
panel.chrome.setGlowing(true)                                   // the 1-minute glow
panel.notePress(at: pointInWindow)                              // a mouse down, here
panel.chrome.onDragChanged?(CGSize(width: 4, height: -3))       // the drag moved this far
panel.chrome.onDragEnded?()                                     // let go
```

Give SwiftUI a moment to lay the window out first (`RunLoop.main.run(until: Date().addingTimeInterval(0.3))`), and throw `XCTSkip("no display")` when `NSScreen.main` is nil. When a gesture needs testing, give the window a small internal hook like these and test the hook. A bug found by hand becomes one of these tests before it is fixed.

## 3. Dev tour and region screenshots

The debug build can walk through its own states, so nobody has to press anything:

```bash
SME_DEV_CARD=tour make run
```

- `SME_DEV_CARD=waiting` opens the long-break card and presses Wait by itself after a second.
- `SME_DEV_CARD=tour` then shows every waiting message, one waiting minute every 3 seconds, the countdown at 10 minutes and the quiet state after: all 13 states in well under a minute.
- `SME_DEV_WAIT_SECS=20` shortens the real timings instead (glow after 20 s of waiting, countdown again after 200 s).

Capture only the card's rectangle, silently, and compare the pictures (same height in every state, nothing cut off or wrapped):

```bash
screencapture -x -R 1100,40,440,200 state.png
```

To look at one view without starting the app at all, render it to a PNG from a temporary test (`NSHostingView` and `cacheDisplay(in:to:)`), look at the file, then delete the test.

A new state that is slow to reach gets a dev aid like these (in `#if DEBUG`), not a script that clicks its way there.

## 4. The log

The app logs what it does with windows, for example `glow at (…) around the card at (…)`. Read it while the app runs:

```bash
log stream --level info --predicate 'subsystem == "com.ammadeo.savemyeyes"'
```

Add a log line when a check needs a fact that cannot be seen (a frame, a moment), then read it here.

## 5. By hand

How a drag follows the pointer, how the spring back feels and whether a hover highlight is strong enough are for a person to judge. Say what to try and what to expect, and leave the build for them to start.

## Things that bite

- **`make run` and `make test` never at the same time.** The tests run inside the app, and `make run` quits every running copy first, so it kills a test run halfway ("Restarting after unexpected exit, crash, or test timeout"). A full `make test` takes about 30 seconds. If it reports a crash or timeout, read `build/Logs/Test/*.xcresult` and the log before retrying, and retry at most once.
- **`make run` quits the installed app too.** Open the normal one again when the testing is over.
- **Never leave `SME_DEV_CARD=long` running unattended.** Nobody presses Wait, so 5 seconds later a real long break covers the screen. Use `waiting` or `tour`.
- **Stop what you started.** One test build at most, and no log streams or capture loops left behind.
- **Work in a separate git worktree**, so the main checkout stays as it is.
