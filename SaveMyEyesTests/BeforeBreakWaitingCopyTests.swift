import AppKit
import XCTest
@testable import SaveMyEyes

final class BeforeBreakWaitingCopyTests: XCTestCase {
    private var all: [L] {
        BeforeBreakWaitingCopy.byMinute + [BeforeBreakWaitingCopy.countdownAgain, BeforeBreakWaitingCopy.afterTen].compactMap { $0 }
    }

    func testOneLinePerMinuteUntilTheCountdownReturns() {
        XCTAssertEqual(BeforeBreakWaitingCopy.byMinute.count, 10)
        XCTAssertNotNil(BeforeBreakWaitingCopy.countdownAgain)
        XCTAssertNotNil(BeforeBreakWaitingCopy.afterTen)
    }

    func testEveryLineIsUniqueAndInBothLanguages() {
        XCTAssertEqual(Set(all.map(\.en)).count, all.count)
        XCTAssertEqual(Set(all.map(\.pl)).count, all.count)
        for line in all {
            XCTAssertFalse(line.en.isEmpty)
            XCTAssertFalse(line.pl.isEmpty)
            XCTAssertNotEqual(line.en, line.pl)
        }
    }

    func testEveryLineFitsOnOneLineOfTheCard() {
        // The card is 360 pt wide with 14 pt padding, a 32 pt icon and 12 pt between icon and text.
        let room: CGFloat = 360 - 2 * 14 - 32 - 12
        let font = NSFont.systemFont(ofSize: 13)
        for line in all {
            for text in [line.en, line.pl] {
                let width = (text as NSString).size(withAttributes: [.font: font]).width
                XCTAssertLessThanOrEqual(width, room, text)
            }
        }
    }

    func testStagesPickTheirLine() {
        let copy = BeforeBreakWaitingCopy.self
        XCTAssertNil(copy.line(for: .countdown(from: Date(), again: false), waitedSecs: nil))
        XCTAssertEqual(copy.line(for: .waiting, waitedSecs: 0), copy.byMinute[0])
        XCTAssertEqual(copy.line(for: .waiting, waitedSecs: 9 * 60 + 59), copy.byMinute[9])
        XCTAssertEqual(copy.line(for: .countdown(from: Date(), again: true), waitedSecs: 600), copy.countdownAgain)
        XCTAssertEqual(copy.line(for: .counting, waitedSecs: 1200), copy.afterTen)
    }
}
