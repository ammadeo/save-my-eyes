// Lets the app change the mouse cursor while another app is the active one.
//
// The before-break card never takes focus, so the user's own app stays active while the
// mouse is over the card. macOS then ignores `NSCursor.set()` from this app: the cursor
// belongs to the active app, and it stays an arrow over the card. There is no public API to
// change that. The window server has a per-app switch for it, "SetsCursorInBackground",
// reached through two functions that are not in the SDK headers. They are looked up by name
// at run time, so if a future macOS drops them, the cursor simply stays an arrow and nothing
// else breaks.

import AppKit

enum BackgroundCursor {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    /// Whether the switch was found and accepted. Asked for once, the first time it is read.
    @MainActor
    static let allowed: Bool = {
        // RTLD_DEFAULT: search everything already loaded (AppKit brings these in).
        let loaded = UnsafeMutableRawPointer(bitPattern: -2)
        guard let connection = dlsym(loaded, "_CGSDefaultConnection") ?? dlsym(loaded, "CGSMainConnectionID"),
              let setProperty = dlsym(loaded, "CGSSetConnectionProperty")
        else {
            Log.warn("windows", "background cursor: switch not found, the cursor stays an arrow over the card")
            return false
        }
        let id = unsafeBitCast(connection, to: Connection.self)()
        let error = unsafeBitCast(setProperty, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        Log.info("windows", "background cursor: switch \(error == 0 ? "on" : "refused (\(error))")")
        return error == 0
    }()
}
