import XCTest
@testable import SaveMyEyes

/// The before-break card's steps while the user keeps waiting: countdown, waiting, glowing
/// once at a minute, the countdown again after ten, then quiet counting.
final class WaitEscalationTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    private func make() -> WaitEscalation {
        var e = WaitEscalation(shownAt: t0, autoStartSecs: 5)
        e.glowAfter = 60
        e.countdownAgainAfter = 600
        return e
    }

    private func at(_ secs: TimeInterval) -> Date { t0.addingTimeInterval(secs) }

    func testFirstCountdownStartsTheBreakAfterFiveSeconds() {
        let e = make()
        XCTAssertEqual(e.stage(at: at(0)), .countdown(from: t0, again: false))
        XCTAssertEqual(e.autoStartAt, at(5))
        XCTAssertEqual(e.countdownSecsLeft(at: at(0)), 5)
        XCTAssertEqual(e.countdownSecsLeft(at: at(4.5)), 1)
        XCTAssertEqual(e.countdownFraction(at: at(2.5)), 0.5)
        XCTAssertFalse(e.glows(at: at(3)))
        XCTAssertNil(e.waitedSecs(at: at(3)))
    }

    func testWaitingGlowsOnceAtOneMinute() {
        var e = make()
        e.wait(at: at(2))
        XCTAssertEqual(e.stage(at: at(2)), .waiting)
        XCTAssertFalse(e.glows(at: at(61.9)))
        XCTAssertTrue(e.glows(at: at(62)))
        XCTAssertTrue(e.glows(at: at(62 + WaitEscalation.glowSecs - 0.1)))
        // One glow, then off for the rest of the wait.
        for secs in [62 + WaitEscalation.glowSecs, 120, 300, 601] {
            XCTAssertFalse(e.glows(at: at(secs)))
            XCTAssertEqual(e.stage(at: at(secs)), .waiting)
        }
        XCTAssertNil(e.countdownFraction(at: at(62)))
        XCTAssertEqual(e.waitedSecs(at: at(122)), 120)
    }

    func testCountdownComesBackAfterTenMinutesWithoutGlow() {
        var e = make()
        e.wait(at: at(2))
        let back = at(602)
        XCTAssertEqual(e.stage(at: at(601)), .waiting)
        XCTAssertEqual(e.stage(at: back), .countdown(from: back, again: true))
        XCTAssertFalse(e.glows(at: at(603)))
        XCTAssertEqual(e.countdownSecsLeft(at: at(603)), 4)
        // Nobody answers: the break starts when that countdown runs out.
        XCTAssertEqual(e.autoStartAt, at(607))
        // The waiting time keeps counting through it.
        XCTAssertEqual(e.waitedSecs(at: at(603)), 601)
    }

    func testSecondWaitCountsQuietlyForever() {
        var e = make()
        e.wait(at: at(2))
        e.wait(at: at(604))
        XCTAssertEqual(e.stage(at: at(604)), .counting)
        XCTAssertNil(e.autoStartAt)
        for secs in [604.0, 700, 3_600, 86_400] {
            XCTAssertEqual(e.stage(at: at(secs)), .counting)
            XCTAssertFalse(e.glows(at: at(secs)))
        }
        XCTAssertEqual(e.waitedSecs(at: at(1_202)), 1_200)
    }

    func testWaitOutsideACountdownDoesNothing() {
        var e = make()
        e.wait(at: at(2))
        let waiting = e
        // Pressing Wait while waiting (the button is Start there) changes nothing.
        e.wait(at: at(30))
        e.wait(at: at(300))
        XCTAssertEqual(e, waiting)
        XCTAssertEqual(e.autoStartAt, at(607))
    }
}

/// Which waiting line the card asks `BeforeBreakWaitingCopy` for at each step.
final class WaitingCopyHookTests: XCTestCase {
    func testFirstCountdownHasNoLine() {
        let stage = WaitEscalation.Stage.countdown(from: Date(), again: false)
        XCTAssertNil(BeforeBreakWaitingCopy.line(for: stage, waitedSecs: nil))
    }

    func testEachWaitingMinuteGetsItsOwnEntry() {
        for (minute, expected) in BeforeBreakWaitingCopy.byMinute.enumerated() {
            XCTAssertEqual(BeforeBreakWaitingCopy.line(for: .waiting, waitedSecs: minute * 60 + 30), expected)
        }
        XCTAssertLessThanOrEqual(BeforeBreakWaitingCopy.byMinute.count, 10)
    }

    func testLaterStagesUseTheirOwnLines() {
        let again = WaitEscalation.Stage.countdown(from: Date(), again: true)
        XCTAssertEqual(BeforeBreakWaitingCopy.line(for: again, waitedSecs: 600), BeforeBreakWaitingCopy.countdownAgain)
        XCTAssertEqual(BeforeBreakWaitingCopy.line(for: .counting, waitedSecs: 5_000), BeforeBreakWaitingCopy.afterTen)
    }
}
