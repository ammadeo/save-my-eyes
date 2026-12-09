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

    func testEveryLineFitsOneLineOfTheCard() {
        // Measured in the card's body font, so the card never changes height.
        let font = NSFont.systemFont(ofSize: 13)
        func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        for line in all {
            XCTAssertLessThanOrEqual(width(line.en), BeforeBreakWaitingCopy.maxWidth, line.en)
            XCTAssertLessThanOrEqual(width(line.pl), BeforeBreakWaitingCopy.maxWidth, line.pl)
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
