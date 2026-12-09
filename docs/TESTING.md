# Testing without the cursor

Check a change on a Mac someone is working on without moving their mouse, clicking, or covering their screen. Run the check as an XCTest inside the test host, then run `make test` once. A full run takes about 30 seconds.

## Rules

- **Never send synthetic input.** No `CGEvent` posting, `CGWarpMouseCursorPosition`, cliclick, AppleScript clicks or XCUITest. They take the real cursor away from the person at the Mac.
- **Call the code a gesture would reach.** A click, drag or press ends up in a method or closure. Call that from the test instead of making the event.
- **One `make test` at a time, and no `make run` while it runs.** The test host is the app itself. `make run` quits every running "Save My Eyes" first, so it kills a test run partway through ("Restarting after unexpected exit, crash, or test timeout").
- **Leave no dev build running.** A debug build left running can start a real break that covers the screen. When you finish checking, run `pkill -x "Save My Eyes"`. Start a build for the person to try by hand only when they ask for one.

## How

1. **Model and rules.** Build `AppModel(settingsURL:calendar:devices:)` with a temporary settings file and the fakes in `PauseTestSupport.swift`. Then call methods and assert on state. Time-based rules take a `now:` or clock argument, so nothing has to wait.
2. **Real windows.** Create the panel or window and `show(on: NSScreen.main)`. Give SwiftUI time to lay it out with `RunLoop.main.run(until: Date().addingTimeInterval(0.3))`, then assert on `frame`, the child windows and the subviews. If `NSScreen.main` is nil, throw `XCTSkip("no display")`.
3. **Gestures.** Drive the hooks the view exposes, in the order a real gesture fires them. For example, a drag that starts on a button:

   ```swift
   panel.notePress(at: buttonPoint)                    // mouse down
   panel.chrome.onDragChanged?(CGSize(width: 4, height: -3))
   panel.chrome.onDragEnded?()                          // let go
   XCTAssertEqual(panel.frame.origin, origin)
   ```

   If a gesture has no such hook, add a small internal one. Don't post an event.
4. **Looks.** To see a pane, render it to a PNG from a temporary XCTest (`NSHostingView` + `cacheDisplay(in:to:)`), look at the file, then delete the test. Text that has to fit gets a test that measures it, as the one-line width test for the waiting messages does.
5. **Run once, read the result.**

   ```bash
   make test
   ```

   The summary line counts every test (`Executed N tests, with 0 failures`) and ends in `TEST SUCCEEDED`. If it reports a crash or timeout, read `build/Logs/Test/*.xcresult` and the log before you retry, and retry at most once.
