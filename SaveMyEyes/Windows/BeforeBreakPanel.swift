// Notification-style card that opens top-right of the primary display (port of
// `open_before_break_window` + `macos::style_panel`): borderless non-activating panel on
// every Space, glass with an 18 pt radius, sized to the SwiftUI content, never steals focus.
// The user can drag it anywhere; each new card opens top-right again. Behind it, a
// click-through child window holds the glow (`BeforeBreakGlow`) and moves with it.
//
// The cursor says what a press would do: a pointing hand over a button, an open hand over
// the rest of the card (it can be grabbed), a closed hand while dragging. The app is rarely
// the active one while the card is up, so this cannot use cursor rects (key window only):
// an always-active tracking area sets the cursor on every mouse move instead. macOS ignores
// a cursor set by an app in the background unless the app opts in with the WindowServer's
// "SetsCursorInBackground" connection property (private, the only way; see `BackgroundCursor`).

import AppKit
import SwiftUI

@MainActor
final class BeforeBreakPanel: NSPanel {
    static let width: CGFloat = 360
    static let margin: CGFloat = 12
    static let cornerRadius: CGFloat = 18

    /// Fired once when the panel closes, for any reason.
    var onClose: (() -> Void)?

    /// Room around the card for the glow to fade out in, well past where it ends
    /// (`BeforeBreakGlow.reach`), so the glow window's straight edge never cuts it.
    static let glowMargin: CGFloat = 40

    private let host: NSHostingController<BeforeBreakView>
    private let chrome: BeforeBreakChrome
    private let glow: NSPanel
    private var sizeObservation: NSKeyValueObservation?
    private var anchorScreen: NSScreen?
    /// Set once the user dragged the card: from then on it keeps its top-left corner where
    /// they left it and grows downwards from there.
    private var movedByUser = false
    /// Mouse location and window origin when the current drag began.
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?

    init(model: AppModel) {
        let chrome = BeforeBreakChrome()
        self.chrome = chrome
        host = NSHostingController(rootView: BeforeBreakView(model: model, chrome: chrome))
        glow = Self.makeGlowWindow(chrome: chrome)
        host.sizingOptions = [.preferredContentSize]
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = "Save My Eyes"
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        // Moved by the drag hooks below, not by AppKit.
        isMovable = false
        hidesOnDeactivate = false
        // Clicks on buttons do not make it key; a control that needs typing still can.
        becomesKeyOnlyIfNeeded = true
        contentView = GlassBacking.wrap(host.view, fallback: .popover, cornerRadius: Self.cornerRadius)
        // Re-fit whenever the SwiftUI content changes height (grows downwards).
        sizeObservation = host.observe(\.preferredContentSize, options: [.new]) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.fit() }
        }
        chrome.onDragChanged = { [weak self] in self?.dragMoved() }
        chrome.onDragEnded = { [weak self] in self?.dragEnded() }
        BackgroundCursor.enable()
        contentView?.addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
            owner: self
        ))
    }

    private static func makeGlowWindow(chrome: BeforeBreakChrome) -> NSPanel {
        let glow = GlowPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        glow.isReleasedWhenClosed = false
        glow.isOpaque = false
        glow.backgroundColor = .clear
        glow.hasShadow = false
        glow.level = .floating
        glow.ignoresMouseEvents = true
        glow.hidesOnDeactivate = false
        glow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let view = NSHostingView(rootView: BeforeBreakGlow(chrome: chrome, margin: glowMargin, cornerRadius: cornerRadius))
        view.sizingOptions = []
        glow.contentView = view
        return glow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Order front at the top-right of `screen`'s work area without taking focus.
    func show(on screen: NSScreen?) {
        anchorScreen = screen
        fit()
        orderFrontRegardless()
        // A child window stays just below the card and moves with it.
        addChildWindow(glow, ordered: .below)
        placeGlow()
    }

    // MARK: Cursor

    override func mouseEntered(with event: NSEvent) { updateCursor() }
    override func mouseMoved(with event: NSEvent) { updateCursor() }
    override func mouseExited(with event: NSEvent) {
        // A drag can outrun the card for a moment; keep the closed hand until it ends.
        if dragStart == nil { NSCursor.arrow.set() }
    }

    private func updateCursor() {
        guard dragStart == nil else { return NSCursor.closedHand.set() }
        // The card's coordinates start top-left; the window's start bottom-left.
        let mouse = mouseLocationOutsideOfEventStream
        let inCard = CGPoint(x: mouse.x, y: frame.height - mouse.y)
        guard CGRect(origin: .zero, size: frame.size).contains(inCard) else { return NSCursor.arrow.set() }
        let overButton = chrome.buttonFrames.contains { $0.contains(inCard) }
        (overButton ? NSCursor.pointingHand : NSCursor.openHand).set()
    }

    // MARK: Dragging

    private func dragMoved() {
        let mouse = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (mouse, frame.origin) }
        guard let start = dragStart else { return }
        movedByUser = true
        NSCursor.closedHand.set()
        setFrameOrigin(NSPoint(x: start.origin.x + mouse.x - start.mouse.x, y: start.origin.y + mouse.y - start.mouse.y))
    }

    private func dragEnded() {
        dragStart = nil
        // Never leave the card under the menu bar or off every display.
        let visible = NSScreen.screens.contains { $0.visibleFrame.intersects(frame.insetBy(dx: 40, dy: 20)) }
        let target: NSRect? = visible ? constrainFrameRect(frame, to: screen) : anchoredFrame(height: frame.height)
        if let target, target != frame { setFrame(target, display: true, animate: true) }
        if !visible { movedByUser = false }
        updateCursor()
    }

    private func placeGlow() {
        glow.setFrame(frame.insetBy(dx: -Self.glowMargin, dy: -Self.glowMargin), display: true)
    }

    private func fit() {
        var height = host.preferredContentSize.height
        if height <= 0 { height = host.view.fittingSize.height }
        guard height > 0 else { return }
        height = ceil(height)
        let next = movedByUser
            ? NSRect(x: frame.minX, y: frame.maxY - height, width: Self.width, height: height)
            : anchoredFrame(height: height)
        guard let next, next != frame else { return }
        setFrame(next, display: true)
        invalidateShadow()
        placeGlow()
    }

    /// Top-right of the anchor screen's work area.
    private func anchoredFrame(height: CGFloat) -> NSRect? {
        guard let area = (anchorScreen ?? screen ?? NSScreen.main)?.visibleFrame else { return nil }
        return NSRect(
            x: area.maxX - Self.width - Self.margin,
            y: area.maxY - Self.margin - height,
            width: Self.width,
            height: height
        )
    }

    override func close() {
        let callback = onClose
        onClose = nil
        sizeObservation = nil
        chrome.onDragChanged = nil
        chrome.onDragEnded = nil
        removeChildWindow(glow)
        glow.close()
        super.close()
        callback?()
    }
}

/// The glow's window. It reaches `glowMargin` past the card on every side, so with the card
/// 12 pt under the menu bar its top sits above the work area. AppKit would push it down
/// (`constrainFrameRect`), leaving the glow off-centre around the card: it stays where it is put.
private final class GlowPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Lets this app set the cursor while another app is active, which the before-break card
/// needs: it floats over whatever the user is working in without taking focus. Private
/// WindowServer API, looked up at run time; if it is missing, the cursor stays an arrow.
@MainActor
enum BackgroundCursor {
    private static var enabled = false

    static func enable() {
        guard !enabled else { return }
        enabled = true
        typealias DefaultConnection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        guard let handle = dlopen(nil, RTLD_NOW),
              let connection = dlsym(handle, "_CGSDefaultConnection"),
              let setProperty = dlsym(handle, "CGSSetConnectionProperty")
        else { return }
        let cid = unsafeBitCast(connection, to: DefaultConnection.self)()
        _ = unsafeBitCast(setProperty, to: SetProperty.self)(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}
