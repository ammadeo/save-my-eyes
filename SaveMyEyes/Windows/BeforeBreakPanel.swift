// Notification-style card that opens top-right of the primary display (port of
// `open_before_break_window` + `macos::style_panel`): borderless non-activating panel on
// every Space, glass with an 18 pt radius, sized to the SwiftUI content, never steals focus.
// The user can drag it anywhere; each new card opens top-right again.
//
// Dragging follows `CardDragRules`: the card resists being pulled past 12 pt from the edge
// of the work area and springs back there on release, staying where the user left it
// otherwise. The cursor stays the system arrow, as over any floating window of an app in
// the background. Buttons light up under the mouse instead: the app is rarely the active
// one while the card is up, so an always-active tracking area tells the card which button
// the mouse is over (`BeforeBreakChrome.hoveredButton`).

import AppKit
import SwiftUI

@MainActor
final class BeforeBreakPanel: NSPanel {
    static let width: CGFloat = 360
    static let margin: CGFloat = 12
    static let cornerRadius: CGFloat = 18

    /// Fired once when the panel closes, for any reason.
    var onClose: (() -> Void)?

    private let host: NSHostingController<BeforeBreakView>
    let chrome: BeforeBreakChrome
    private var sizeObservation: NSKeyValueObservation?
    private var anchorScreen: NSScreen?
    /// Set once the user dragged the card: from then on it keeps its top-left corner where
    /// they left it and grows downwards from there.
    private var movedByUser = false
    /// Mouse location and window origin when the current drag began.
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    /// The last press landed on a button: it is a click, whatever the mouse does before release.
    private var pressedOnButton = false
    /// Runs the settle after a drag that ended past the limits.
    private var springTimer: Timer?

    init(model: AppModel) {
        let chrome = BeforeBreakChrome()
        self.chrome = chrome
        host = NSHostingController(rootView: BeforeBreakView(model: model, chrome: chrome))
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
        chrome.onDragChanged = { [weak self] in self?.dragMoved($0) }
        chrome.onDragEnded = { [weak self] in self?.dragEnded() }
        chrome.onButtonFramesChanged = { [weak self] in self?.updateHover() }
        contentView?.addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
            owner: self
        ))
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// The card goes exactly where `fit()` and the drag put it. AppKit would otherwise keep
    /// it below the menu bar on its own, which would fight the rubber band at the top edge.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Order front at the top-right of `screen`'s work area without taking focus.
    func show(on screen: NSScreen?) {
        anchorScreen = screen
        fit()
        orderFrontRegardless()
    }

    // MARK: Hover

    override func mouseEntered(with event: NSEvent) { updateHover() }
    override func mouseMoved(with event: NSEvent) { updateHover() }
    override func mouseExited(with event: NSEvent) { chrome.hoveredButton = nil }

    /// Which button the mouse is over, if any. None while the card is being dragged.
    private func updateHover() {
        // The card's coordinates start top-left; the window's start bottom-left.
        let mouse = mouseLocationOutsideOfEventStream
        let inCard = CGPoint(x: mouse.x, y: frame.height - mouse.y)
        let hovered = dragStart == nil ? chrome.buttonFrames.first(where: { $0.value.contains(inCard) })?.key : nil
        if chrome.hoveredButton != hovered { chrome.hoveredButton = hovered }
    }

    // MARK: Dragging

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { notePress(at: event.locationInWindow) }
        super.sendEvent(event)
    }

    /// Remember whether a press (in window coordinates) landed on a button. Letting go of a
    /// button after moving the mouse hands the card's drag gesture one last step, which must
    /// not move the card.
    func notePress(at point: NSPoint) {
        let inCard = CGPoint(x: point.x, y: frame.height - point.y)
        pressedOnButton = chrome.buttonFrames.values.contains { $0.contains(inCard) }
    }

    private func dragMoved(_ translation: CGSize) {
        guard !pressedOnButton else { return }
        let mouse = NSEvent.mouseLocation
        if dragStart == nil {
            stopSpring()
            // SwiftUI reports a drag only once it has gone a few points, so work back to where
            // the press began, or the card would trail the pointer by that much. The window has
            // not moved yet, so the translation is still true. SwiftUI's y points down, AppKit's up.
            let pressed = NSPoint(x: mouse.x - translation.width, y: mouse.y + translation.height)
            dragStart = (pressed, frame.origin)
            chrome.hoveredButton = nil
        }
        guard let start = dragStart else { return }
        movedByUser = true
        let asked = NSPoint(x: start.origin.x + mouse.x - start.mouse.x, y: start.origin.y + mouse.y - start.mouse.y)
        // Past the limits the card follows less and less.
        setFrameOrigin(dragLimits(at: mouse).map { CardDragRules.rubberBanded(asked, in: $0) } ?? asked)
    }

    private func dragEnded() {
        guard !pressedOnButton else { return }
        let limits = dragLimits(at: NSEvent.mouseLocation)
        dragStart = nil
        // Back inside the limits, at the spot nearest to where it was let go.
        if let limits { settle(at: CardDragRules.clamped(frame.origin, to: limits)) }
        updateHover()
    }

    /// Where the card may rest on the display the mouse is on (else the card's own).
    private func dragLimits(at mouse: NSPoint) -> CGRect? {
        let display = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? screen ?? anchorScreen ?? NSScreen.main
        guard let area = display?.visibleFrame else { return nil }
        return CardDragRules.limits(for: frame.size, in: area, margin: Self.margin)
    }

    /// Move to `target` on a short spring (`SpringBack`); at once with Reduce Motion.
    private func settle(at target: NSPoint) {
        stopSpring()
        guard target != frame.origin else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            return setFrameOrigin(target)
        }
        let spring = SpringBack(from: frame.origin, to: target)
        let began = Date()
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let t = Date().timeIntervalSince(began)
                self.setFrameOrigin(t < spring.duration ? spring.position(at: t) : target)
                if t >= spring.duration { self.stopSpring() }
            }
        }
        springTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopSpring() {
        springTimer?.invalidate()
        springTimer = nil
    }

    private func fit() {
        var height = host.preferredContentSize.height
        if height <= 0 { height = host.view.fittingSize.height }
        guard height > 0 else { return }
        height = ceil(height)
        let next = movedByUser ? movedFrame(height: height) : anchoredFrame(height: height)
        guard let next, next != frame else { return }
        setFrame(next, display: true)
        invalidateShadow()
    }

    /// Where the user left it: the same top-left corner, growing downwards, kept inside the
    /// limits of its display.
    private func movedFrame(height: CGFloat) -> NSRect? {
        let size = NSSize(width: Self.width, height: height)
        var origin = NSPoint(x: frame.minX, y: frame.maxY - height)
        if let area = (screen ?? anchorScreen)?.visibleFrame {
            origin = CardDragRules.clamped(origin, to: CardDragRules.limits(for: size, in: area, margin: Self.margin))
        }
        return NSRect(origin: origin, size: size)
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
        chrome.onButtonFramesChanged = nil
        stopSpring()
        super.close()
        callback?()
    }
}
