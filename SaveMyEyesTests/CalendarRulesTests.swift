// Port of the unit tests in `src-tauri/src/calendar.rs` (the wire-shape test has no Swift
// counterpart: the status is a struct, not JSON).

import XCTest
@testable import SaveMyEyes

final class CalendarRulesTests: XCTestCase {
    private let grace: TimeInterval = 60

    private func at(_ min: Double) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + min * 60)
    }

    private func iv(_ start: Double, _ end: Double) -> Interval {
        Interval(start: at(start), end: at(end))
    }

    private func busy(_ start: Double, _ end: Double, _ title: String) -> Busy {
        Busy(interval: iv(start, end), title: title)
    }

    private func event(_ start: Double, _ end: Double) -> EventInfo {
        EventInfo(interval: iv(start, end), title: "Sync", allDay: false, free: false, canceled: false, declined: false)
    }

    private func until(_ day: [Busy], _ now: Double) -> Date? {
        CalendarRules.currentMeeting(busy: day, now: at(now), grace: grace)?.until
    }

    func testFreeTimeIsNotBusy() {
        XCTAssertNil(until([], 0))
        XCTAssertNil(until([busy(10, 40, "later")], 0))
        XCTAssertNil(until([busy(-40, -10, "over")], 0))
        XCTAssertNil(until([busy(-30, 0, "ends now")], 0))
    }

    func testInsideAMeeting() {
        XCTAssertEqual(
            CalendarRules.currentMeeting(busy: [busy(-10, 20, "Standup")], now: at(0), grace: grace),
            Meeting(title: "Standup", until: at(20))
        )
        XCTAssertEqual(until([busy(0, 30, "starts now")], 0), at(30))
    }

    func testBackToBackMeetingsMerge() throws {
        let day = [busy(30, 60, "c"), busy(-10, 30, "a"), busy(31, 45, "d"), busy(70, 90, "e")]
        let m = try XCTUnwrap(CalendarRules.currentMeeting(busy: day, now: at(0), grace: grace))
        XCTAssertEqual(m.title, "a")
        XCTAssertEqual(m.until, at(60))
    }

    func testTheGraceDecidesWhatCountsAsBackToBack() {
        let day = [busy(-10, 20, "a"), busy(25, 60, "b")]
        // Five minutes apart: one block with a long grace, two blocks with a short one.
        let block = { (grace: TimeInterval) in CalendarRules.currentMeeting(busy: day, now: self.at(0), grace: grace)?.until }
        XCTAssertEqual(block(15 * 60), at(60))
        XCTAssertEqual(block(5 * 60), at(60))
        XCTAssertEqual(block(4 * 60), at(20))
        XCTAssertEqual(block(0), at(20))
        // Zero grace still merges a meeting that starts exactly when the last one ends.
        XCTAssertEqual(
            CalendarRules.currentMeeting(busy: [busy(-10, 20, "a"), busy(20, 40, "b")], now: at(0), grace: 0)?.until,
            at(40)
        )
    }

    func testOverlappingMeetingsTakeTheLatestEnd() throws {
        let m = try XCTUnwrap(CalendarRules.currentMeeting(busy: [busy(-5, 20, "b"), busy(-10, 50, "a")], now: at(0), grace: grace))
        XCTAssertEqual(m.title, "a")
        XCTAssertEqual(m.until, at(50))
    }

    func testARealGapEndsTheBlock() {
        XCTAssertEqual(until([busy(-10, 20, "a"), busy(25, 60, "b")], 0), at(20))
    }

    func testOnlyBusyTimedEventsCount() {
        var allDay = event(-60, 60)
        allDay.allDay = true
        var free = event(-60, 60)
        free.free = true
        var canceled = event(-60, 60)
        canceled.canceled = true
        var declined = event(-60, 60)
        declined.declined = true
        let zero = event(0, 0)
        let found = CalendarRules.busyEvents([allDay, free, canceled, declined, zero, event(-5, 5)])
        XCTAssertEqual(found, [busy(-5, 5, "Sync")])
    }

    func testThePauseDuringAMeeting() throws {
        let pause = try XCTUnwrap(CalendarRules.pause(busy: [busy(0, 30, "  Sync  ")], now: at(10), grace: grace))
        XCTAssertEqual(pause.holdsUntil, at(31), "held through the pause after it")
        XCTAssertEqual(pause.endsAt, at(30), "but shown as ending with the meeting")
        XCTAssertEqual(pause.label, L(verbatim: "Sync"))
        XCTAssertEqual(CalendarRules.pause(busy: [busy(0, 30, " ")], now: at(10), grace: grace)?.label.en, "Busy")
    }

    /// After the meeting the shared pause after a meeting follows, the same one a device gives.
    func testThePauseAfterAMeeting() throws {
        let events = [busy(0, 30, "Sync"), busy(-60, -40, "Earlier")]
        XCTAssertEqual(CalendarRules.lastMeetingEnd(busy: events, now: at(30.5)), at(30))
        XCTAssertNil(CalendarRules.lastMeetingEnd(busy: events, now: at(-70)))
        let pause = try XCTUnwrap(CalendarRules.pause(busy: events, now: at(30.5), grace: grace))
        XCTAssertEqual(pause, Pause.afterMeeting(endedAt: at(30), grace: grace, now: at(30.5)))
        XCTAssertEqual(pause.holdsUntil, at(31))
        XCTAssertNil(CalendarRules.pause(busy: events, now: at(31), grace: grace), "over once the pause has run")
        XCTAssertNil(CalendarRules.pause(busy: [], now: at(0), grace: grace))
    }

    // MARK: Ignored events

    private func busy(_ start: Double, _ end: Double, _ title: String, id: String) -> Busy {
        Busy(interval: iv(start, end), title: title, id: id)
    }

    func testThePauseOffersItsEventToIgnore() throws {
        let holiday = busy(-60, 60, "Holiday", id: "h1")
        let pause = try XCTUnwrap(CalendarRules.pause(busy: [holiday, busy(30, 90, "Later", id: "l1")], now: at(0), grace: grace))
        XCTAssertEqual(pause.event, EventOccurrence(holiday), "the event that started the block")
        XCTAssertNil(Pause.afterMeeting(endedAt: at(0), grace: grace, now: at(0.5))?.event, "nothing to ignore after a meeting")
    }

    func testIgnoringStopsOnlyThatOccurrence() {
        let holiday = busy(-60, 60, "Holiday", id: "h1")
        let ignored = [EventOccurrence(holiday)]
        let sameTitle = busy(-60, 60, "Holiday", id: "h2")
        let nextOccurrence = busy(1380, 1500, "Holiday", id: "h1")
        XCTAssertEqual(CalendarRules.notIgnored([holiday, sameTitle, nextOccurrence], ignored: ignored), [sameTitle, nextOccurrence])
        XCTAssertNil(CalendarRules.pause(busy: CalendarRules.notIgnored([holiday], ignored: ignored), now: at(0), grace: grace),
                     "no pause during it")
        XCTAssertNil(CalendarRules.pause(busy: CalendarRules.notIgnored([holiday], ignored: ignored), now: at(60.5), grace: grace),
                     "and no pause after it")
    }

    func testAnIgnoredEventMovedToEndLaterStaysIgnored() {
        let ignored = [EventOccurrence(busy(-60, 60, "Holiday", id: "h1"))]
        let longer = busy(-60, 120, "Holiday (extended)", id: "h1")
        XCTAssertEqual(CalendarRules.notIgnored([longer], ignored: ignored), [])
        XCTAssertEqual(CalendarRules.stillIgnored(ignored, busy: [longer], now: at(90)), ignored, "kept while it runs on")
        XCTAssertEqual(CalendarRules.notIgnored([busy(-30, 60, "Holiday", id: "h1")], ignored: ignored).count, 1,
                       "moved to start at another time: a different occurrence")
    }

    func testANewIdentifierStillMatchesByTitleAndTime() {
        let ignored = [EventOccurrence(busy(-60, 60, "Holiday", id: "old"))]
        XCTAssertEqual(CalendarRules.notIgnored([busy(-60, 60, "Holiday", id: "new")], ignored: ignored), [])
        XCTAssertEqual(CalendarRules.notIgnored([busy(-60, 60, "Holiday", id: "new"), busy(-60, 60, "Holiday", id: "old")], ignored: ignored).map(\.id),
                       ["new"], "while the remembered identifier is there, only it matches")
        let noID = [EventOccurrence(busy(-60, 60, "Holiday", id: ""))]
        XCTAssertEqual(CalendarRules.notIgnored([busy(-60, 60, "Other", id: "")], ignored: noID).count, 1)
    }

    func testIgnoredEventsAreForgottenOnceOver() {
        let ignored = [EventOccurrence(busy(-60, 60, "Holiday", id: "h1")), EventOccurrence(busy(-60, -10, "Done", id: "d1"))]
        XCTAssertEqual(CalendarRules.stillIgnored(ignored, busy: [], now: at(0)), [ignored[0]])
        XCTAssertEqual(CalendarRules.stillIgnored(ignored, busy: [], now: at(60)), [])
    }
}

/// The ignored events file: kept across restarts, and a broken file ignores nothing.
final class IgnoredEventsTests: XCTestCase {
    private var url: URL!

    override func setUp() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("sme-ignored-\(UUID().uuidString)")
            .appendingPathComponent("ignored-events.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    func testSavedAndLoadedExactly() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000.25)
        let events = [EventOccurrence(id: "h1", title: "Holiday", start: start, end: start.addingTimeInterval(21 * 86400))]
        try IgnoredEvents.save(events, to: url)
        XCTAssertEqual(IgnoredEvents.load(from: url), events)
    }

    func testMissingOrBrokenMeansNoneIgnored() throws {
        XCTAssertEqual(IgnoredEvents.load(from: url), [])
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        XCTAssertEqual(IgnoredEvents.load(from: url), [])
    }
}
