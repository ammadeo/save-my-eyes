// Notification-style card that opens top-right of the primary display (port of
// `open_before_break_window` + `macos::style_panel`): borderless non-activating panel on
// every Space, glass with an 18 pt radius, sized to the SwiftUI content, never steals focus.
// The user can drag it anywhere; each new card opens top-right again.
//
// The glow (`BeforeBreakGlow`) is a second, click-through window: the card's frame grown by
// `glowMargin` on every side, ordered just below the card. It is on screen only while it
// glows and is put in place by `placeGlow()` right before, and again whenever the card moves
// or resizes meanwhile. It is not a child window: AppKit moves those on its own when the
// parent resizes, which left the glow off the card.
//
// The cursor says what a press would do: a pointing hand over a button, an open hand over
// the rest of the card (it can be grabbed), a closed hand while dragging. The app is rarely
// the active one while the card is up, so this cannot use cursor rects (key window only):
// an always-active tracking area sets the cursor on every mouse move, and
// `BackgroundCursor` makes macOS accept it from an app in the background.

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
    let chrome: BeforeBreakChrome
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
        chrome.onGlowChanged = { [weak self] glowing in self?.glowChanged(glowing) }
        _ = BackgroundCursor.allowed
        contentView?.addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
            owner: self
        ))
    }

    private static func makeGlowWindow(chrome: BeforeBreakChrome) -> NSPanel {
        let glow = GlowWindow(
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
        // Fill the window exactly: no sizing of its own, no safe-area inset under the menu bar.
        view.sizingOptions = []
        view.safeAreaRegions = []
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
    }

    // MARK: Glow

    /// Where the glow's window is, and whether it is showing (for the tests).
    var glowFrame: NSRect { glow.frame }
    var glowIsOnScreen: Bool { glow.isVisible }

    /// The glow window on screen for as long as the glow lasts, exactly around the card.
    private func glowChanged(_ glowing: Bool) {
        guard glowing else { return glow.orderOut(nil) }
        placeGlow()
        glow.order(.below, relativeTo: windowNumber)
        Log.info("windows", "glow at \(glow.frame) around the card at \(frame)")
    }

    private func placeGlow() {
        let target = frame.insetBy(dx: -Self.glowMargin, dy: -Self.glowMargin)
        if glow.frame != target { glow.setFrame(target, display: true) }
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
        placeGlow()
    }

    private func dragEnded() {
        dragStart = nil
        // Never leave the card under the menu bar or off every display.
        let visible = NSScreen.screens.contains { $0.visibleFrame.intersects(frame.insetBy(dx: 40, dy: 20)) }
        let target: NSRect? = visible ? constrainFrameRect(frame, to: screen) : anchoredFrame(height: frame.height)
        if let target, target != frame { setFrame(target, display: true) }
        if !visible { movedByUser = false }
        placeGlow()
        updateCursor()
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
        chrome.onGlowChanged = nil
        glow.close()
        super.close()
        callback?()
    }
}

/// The glow's window goes exactly where the card puts it, also under the menu bar, and never
/// takes part in focus.
private final class GlowWindow: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
