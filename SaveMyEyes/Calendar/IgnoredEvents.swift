// Calendar events the user chose to ignore ("Ignore this event" in the menu while one pauses
// breaks). Only that one occurrence stops pausing breaks, and only until it ends: another event
// with the same title, or the next occurrence of a repeating one, still pauses them. The list is
// kept in a file next to the settings, so a three-week holiday stays ignored across restarts.
// The rules that use it are in `CalendarRules`; `CalendarService` owns the list.

import Foundation

private enum T {
    static let untitled = L("Busy", "Zajęte")
}

/// One occurrence of a calendar event, as remembered to ignore it.
struct EventOccurrence: Codable, Equatable, Sendable {
    /// EventKit's event identifier, shared by every occurrence of a repeating event; empty
    /// when the event has none.
    var id: String
    var title: String
    var start: Date
    var end: Date

    init(id: String, title: String, start: Date, end: Date) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
    }

    init(_ busy: Busy) {
        self.init(id: busy.id, title: busy.title, start: busy.interval.start, end: busy.interval.end)
    }

    /// What the menu and settings call it: its title, or "Busy" when it has none.
    var label: L {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? T.untitled : L(verbatim: trimmed)
    }

    /// Its occurrence among `busy`: the event with the same start and identifier (one moved
    /// to end later stays ignored). Only when no event carries the identifier any more (an
    /// account handed out a new one on sync) does the same title, start and end do, so another
    /// event with the same title and time is never taken for it.
    func occurrences(in busy: [Busy]) -> [Busy] {
        if !id.isEmpty, busy.contains(where: { $0.id == id }) {
            return busy.filter { $0.id == id && $0.interval.start == start }
        }
        return busy.filter { $0.interval.start == start && $0.title == title && $0.interval.end == end }
    }
}

enum IgnoredEvents {
    /// Missing or unreadable means none ignored: a broken file never stops breaks being paused.
    static func load(from url: URL) -> [EventOccurrence] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        do {
            return try JSONDecoder().decode([EventOccurrence].self, from: data)
        } catch {
            Log.warn("calendar", "unreadable ignored events file, ignoring none: \(error)")
            return []
        }
    }

    static func save(_ ignored: [EventOccurrence], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // Dates stay exact numbers (ISO 8601 would drop fractions of a second and break matching).
        try encoder.encode(ignored).write(to: url, options: .atomic)
    }

    /// `ignored-events.json` beside the settings file (`ignored-events-dev.json` in debug builds).
    static var defaultURL: URL {
        #if DEBUG
        let file = "ignored-events-dev.json"
        #else
        let file = "ignored-events.json"
        #endif
        return Settings.defaultURL.deletingLastPathComponent().appendingPathComponent(file)
    }
}
