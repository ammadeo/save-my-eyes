// Notification-style card that opens top-right of the primary display (port of
// `open_before_break_window` + `macos::style_panel`): borderless non-activating panel on
// every Space, glass with an 18 pt radius, sized to the SwiftUI content, never steals focus.
// The user can drag it anywhere; each new card opens top-right again. Behind it, a
// click-through child window holds the glow (`BeforeBreakGlow`) and moves with it.

import AppKit
import SwiftUI

@MainActor
final class BeforeBreakPanel: NSPanel {
    static let width: CGFloat = 360
    static let margin: CGFloat = 12
    static let cornerRadius: CGFloat = 18

    /// Fired once when the panel closes, for any reason.
    var onClose: (() -> Void)?

    /// Room around the card for the glow to spread into.
    static let glowMargin: CGFloat = 28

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
    }

    private static func makeGlowWindow(chrome: BeforeBreakChrome) -> NSPanel {
        let glow = NSPanel(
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

    // MARK: Dragging

    private func dragMoved() {
        let mouse = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (mouse, frame.origin) }
        guard let start = dragStart else { return }
        movedByUser = true
        setFrameOrigin(NSPoint(x: start.origin.x + mouse.x - start.mouse.x, y: start.origin.y + mouse.y - start.mouse.y))
    }

    private func dragEnded() {
        dragStart = nil
        // Never leave the card under the menu bar or off every display.
        let visible = NSScreen.screens.contains { $0.visibleFrame.intersects(frame.insetBy(dx: 40, dy: 20)) }
        let target: NSRect? = visible ? constrainFrameRect(frame, to: screen) : anchoredFrame(height: frame.height)
        if let target, target != frame { setFrame(target, display: true, animate: true) }
        if !visible { movedByUser = false }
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
