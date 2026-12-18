import AppKit
import XCTest
@testable import SaveMyEyes

final class BeforeBreakWaitingCopyTests: XCTestCase {
    private var all: [L] { BeforeBreakWaitingCopy.all }

    func testAMessageForEveryMinuteOfTheFirstTen() {
        // The first minute, then at least nine more before anything repeats.
        XCTAssertGreaterThanOrEqual(BeforeBreakWaitingCopy.cycle.count, 9)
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

    func testCycleLinesNeverMentionAMomentInTime() {
        // They come back round, so "in 5 minutes" or "soon" would stop being true.
        let words = ["minute", "minut", "second", "sekund", "soon", "wkrótce", "again", "znowu"]
        for line in BeforeBreakWaitingCopy.cycle {
            for text in [line.en, line.pl] {
                for word in words { XCTAssertFalse(text.lowercased().contains(word), text) }
            }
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
}
