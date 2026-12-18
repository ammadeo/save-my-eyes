// Pure rules for calendar-aware breaks (port of the pure half of `calendar.rs`): which
// events count as busy, which of them the user ignored, and which busy block covers "now".
// No EventKit here; unit tested in `CalendarRulesTests`.

import Foundation

private enum T {
    static let next = L("Your next break starts after this event ends", "Następna przerwa zacznie się po tym wydarzeniu")
}

struct Interval: Equatable, Sendable {
    var start: Date
    var end: Date
}

/// One busy calendar event.
struct Busy: Equatable, Sendable {
    var interval: Interval
    var title: String
    /// EventKit's event identifier (see `EventOccurrence.id`).
    var id = ""
}

/// What EventKit tells us about one event, reduced to what decides "busy".
struct EventInfo: Equatable, Sendable {
    var interval: Interval
    var title: String
    var allDay: Bool
    /// Availability set to "free" (Google: "Show as available").
    var free: Bool
    var canceled: Bool
    /// The current user is an attendee and declined.
    var declined: Bool
    /// EventKit's event identifier (see `EventOccurrence.id`).
    var id = ""
}

enum CalendarRules {
    /// Timed, busy, not canceled and not declined, with a positive length. Everything else
    /// is ignored.
    static func busyEvents(_ events: [EventInfo]) -> [Busy] {
        events
            .filter { !$0.allDay && !$0.free && !$0.canceled && !$0.declined }
            .filter { $0.interval.end > $0.interval.start }
            .map { Busy(interval: $0.interval, title: $0.title, id: $0.id) }
    }

    /// The earliest-started meeting covering `now`, with the end of its busy block: meetings
    /// that start within `grace` of the previous one ending are merged (a break that would
    /// fire in that gap would only be held again), overlapping ones take the latest end, and
    /// a real gap ends the block. `nil` when free.
    static func currentMeeting(busy: [Busy], now: Date, grace: TimeInterval) -> Meeting? {
        currentBlock(busy: busy, now: now, grace: grace).map { Meeting(title: $0.first.title, until: $0.until) }
    }

    /// `currentMeeting`, keeping the whole event that started the block.
    private static func currentBlock(busy: [Busy], now: Date, grace: TimeInterval) -> (first: Busy, until: Date)? {
        // Stable sort by start, like Rust's `sort_by_key`, so equal starts keep input order.
        let upcoming = busy.enumerated()
            .filter { $0.element.interval.end > now }
            .sorted { ($0.element.interval.start, $0.offset) < ($1.element.interval.start, $1.offset) }
            .map(\.element)
        var block: (first: Busy, until: Date)?
        for b in upcoming {
            let i = b.interval
            if let current = block {
                guard i.start <= current.until.addingTimeInterval(grace) else { break }
                block?.until = max(current.until, i.end)
            } else {
                guard i.start <= now else { break }
                block = (b, i.end)
            }
        }
        return block
    }

    /// When the last meeting before `now` ended, if any: the start of the pause after it.
    static func lastMeetingEnd(busy: [Busy], now: Date) -> Date? {
        busy.map(\.interval.end).filter { $0 <= now }.max()
    }

    /// The pause in effect at `now`: the meeting going on (held until it ends plus `grace`,
    /// shown under its title, and offered to be ignored), else the shared pause after the last one.
    static func pause(busy: [Busy], now: Date, grace: TimeInterval) -> Pause? {
        if let block = currentBlock(busy: busy, now: now, grace: grace) {
            let event = EventOccurrence(block.first)
            return Pause(holdsUntil: block.until.addingTimeInterval(grace), endsAt: block.until, symbol: "calendar",
                         label: event.label, next: T.next, event: event)
        }
        return lastMeetingEnd(busy: busy, now: now).flatMap { Pause.afterMeeting(endedAt: $0, grace: grace, now: now) }
    }

    // MARK: Ignored events

    /// The busy events left once the ignored occurrences are taken out. An ignored event does
    /// not pause breaks, and no pause after a meeting follows it either.
    static func notIgnored(_ busy: [Busy], ignored: [EventOccurrence]) -> [Busy] {
        guard !ignored.isEmpty else { return busy }
        let matched = ignored.flatMap { $0.occurrences(in: busy) }
        return busy.filter { !matched.contains($0) }
    }

    /// The ignored occurrences worth remembering at `now`: those not over yet, and those the
    /// calendar shows still going (moved to end later).
    static func stillIgnored(_ ignored: [EventOccurrence], busy: [Busy], now: Date) -> [EventOccurrence] {
        ignored.filter { i in i.end > now || i.occurrences(in: busy).contains { $0.interval.end > now } }
    }
}
