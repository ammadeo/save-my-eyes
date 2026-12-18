import XCTest
@testable import SaveMyEyes

/// The before-break card's steps: the countdown, then waiting for as long as the user likes.
final class WaitEscalationTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    private func make() -> WaitEscalation { WaitEscalation(shownAt: t0, autoStartSecs: 5) }

    private func at(_ secs: TimeInterval) -> Date { t0.addingTimeInterval(secs) }

    func testCountdownStartsTheBreakAfterFiveSeconds() {
        let e = make()
        XCTAssertEqual(e.stage(at: at(0)), .countdown(from: t0))
        XCTAssertEqual(e.autoStartAt, at(5))
        XCTAssertEqual(e.countdownSecsLeft(at: at(0)), 5)
        XCTAssertEqual(e.countdownSecsLeft(at: at(4.5)), 1)
        XCTAssertEqual(e.countdownFraction(at: at(2.5)), 0.5)
        XCTAssertNil(e.waitedSecs(at: at(3)))
    }

    func testWaitingNeverStartsTheBreakByItself() {
        var e = make()
        e.wait(at: at(2))
        XCTAssertNil(e.autoStartAt)
        // Past the old 10-minute mark and far beyond, still just waiting.
        for secs in [2.0, 62, 601, 602, 607, 3_600, 86_400] {
            XCTAssertEqual(e.stage(at: at(secs)), .waiting)
            XCTAssertNil(e.countdownFraction(at: at(secs)))
            XCTAssertNil(e.countdownSecsLeft(at: at(secs)))
        }
        XCTAssertEqual(e.waitedSecs(at: at(122)), 120)
        XCTAssertEqual(e.waitedSecs(at: at(1_202)), 1_200)
    }

    func testWaitWhileWaitingDoesNothing() {
        var e = make()
        e.wait(at: at(2))
        let waiting = e
        // Pressing Wait while waiting (the button is Start there) changes nothing.
        e.wait(at: at(30))
        e.wait(at: at(900))
        XCTAssertEqual(e, waiting)
        XCTAssertNil(e.autoStartAt)
    }
}

/// Which waiting line the card asks `BeforeBreakWaitingCopy` for at each step.
final class WaitingCopyHookTests: XCTestCase {
    private let copy = BeforeBreakWaitingCopy.self

    func testCountdownHasNoLine() {
        XCTAssertNil(copy.line(for: .countdown(from: Date()), waitedSecs: nil))
    }

    func testFirstMinuteHasItsOwnLine() {
        XCTAssertEqual(copy.line(for: .waiting, waitedSecs: 0), copy.firstMinute)
        XCTAssertEqual(copy.line(for: .waiting, waitedSecs: 59), copy.firstMinute)
    }

    func testEachLaterMinuteGetsTheNextCycleLine() {
        for (i, expected) in copy.cycle.enumerated() {
            XCTAssertEqual(copy.line(for: .waiting, waitedSecs: (i + 1) * 60 + 30), expected)
        }
    }

    func testTheCycleKeepsGoingAfterTenMinutesWithoutTheFirstMinuteLine() {
        let n = copy.cycle.count
        // One minute after the last cycle line, the cycle starts over.
        XCTAssertEqual(copy.line(for: .waiting, waitedSecs: (n + 1) * 60), copy.cycle[0])
        for minute in 10...200 {
            let line = copy.line(for: .waiting, waitedSecs: minute * 60)
            XCTAssertEqual(line, copy.cycle[(minute - 1) % n])
            XCTAssertNotEqual(line, copy.firstMinute)
        }
    }
}
