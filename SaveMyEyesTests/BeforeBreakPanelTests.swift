import AppKit
import XCTest
@testable import SaveMyEyes

/// The before-break card's real windows: where the card opens, and that the glow's window
/// is exactly around it for as long as it glows.
@MainActor
final class BeforeBreakPanelTests: XCTestCase {
    private func makePanel() -> BeforeBreakPanel {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sme-panel-\(UUID().uuidString).json")
        let model = AppModel(settingsURL: url, calendar: FakeCalendar(), devices: FakeDevices())
        return BeforeBreakPanel(model: model)
    }

    /// Let SwiftUI lay the card out and the panel fit itself to it.
    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    }

    func testCardOpensTopRightOfTheScreen() throws {
        guard let screen = NSScreen.main else { throw XCTSkip("no display") }
        let panel = makePanel()
        defer { panel.close() }
        panel.show(on: screen)
        settle()

        let area = screen.visibleFrame
        XCTAssertEqual(panel.frame.width, BeforeBreakPanel.width)
        XCTAssertGreaterThan(panel.frame.height, 40)
        XCTAssertEqual(panel.frame.maxX, area.maxX - BeforeBreakPanel.margin, accuracy: 0.5)
        XCTAssertEqual(panel.frame.maxY, area.maxY - BeforeBreakPanel.margin, accuracy: 0.5)
    }

    func testGlowWindowIsExactlyAroundTheCardWhileItGlows() throws {
        guard let screen = NSScreen.main else { throw XCTSkip("no display") }
        let panel = makePanel()
        defer { panel.close() }
        panel.show(on: screen)
        settle()
        XCTAssertFalse(panel.glowIsOnScreen)

        panel.chrome.setGlowing(true)
        settle()
        let margin = BeforeBreakPanel.glowMargin
        XCTAssertTrue(panel.glowIsOnScreen)
        XCTAssertEqual(panel.glowFrame, panel.frame.insetBy(dx: -margin, dy: -margin))

        panel.chrome.setGlowing(false)
        XCTAssertFalse(panel.glowIsOnScreen)
    }

    func testGlowWindowFollowsTheCardToAnotherSpot() throws {
        guard let screen = NSScreen.main else { throw XCTSkip("no display") }
        let panel = makePanel()
        defer { panel.close() }
        panel.show(on: screen)
        settle()
        // Somewhere in the middle of the screen, as after a drag, then the glow comes on.
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.midX - 180, y: area.midY))
        panel.chrome.setGlowing(true)
        settle()
        let margin = BeforeBreakPanel.glowMargin
        XCTAssertEqual(panel.glowFrame, panel.frame.insetBy(dx: -margin, dy: -margin))
    }

    func testAPressOnAButtonNeverMovesTheCard() throws {
        guard let screen = NSScreen.main else { throw XCTSkip("no display") }
        let panel = makePanel()
        defer { panel.close() }
        panel.show(on: screen)
        settle()
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.midX - 180, y: area.midY))
        let origin = panel.frame.origin
        let button = try XCTUnwrap(panel.chrome.buttonFrames.values.first)

        // Pressed on a button, moved, let go: the drag gesture's last step is ignored.
        panel.notePress(at: NSPoint(x: button.midX, y: panel.frame.height - button.midY))
        panel.chrome.onDragChanged?(CGSize(width: 4, height: -3))
        panel.chrome.onDragEnded?()
        XCTAssertEqual(panel.frame.origin, origin)

        // Pressed on the card itself (its top-left corner): the same step moves it.
        panel.notePress(at: NSPoint(x: 5, y: panel.frame.height - 5))
        panel.chrome.onDragChanged?(CGSize(width: 4, height: -3))
        XCTAssertNotEqual(panel.frame.origin, origin)
        panel.chrome.onDragEnded?()
    }
}
