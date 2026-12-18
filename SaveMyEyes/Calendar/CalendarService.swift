// Calendar-aware breaks: a cached list of busy intervals read from the macOS calendar store
// (EventKit). Google, iCloud and Exchange calendars are in that store once the account is
// added in System Settings → Internet Accounts.
//
// The cache is re-read every minute, when the store changes, and right before a break fires
// (`Scheduler` devices `refresh()`), so a meeting added a moment ago still holds the break. No
// access, a failed read or a stale cache all mean "not busy": a calendar problem never stops
// breaks.
//
// macOS is asked for access only from `requestAccess()`, in answer to a click (the switch, or
// "re-enable" in the warning). Nothing here asks at launch or on a timer: a switch that is on
// without access shows as `CalendarStatus.needsAccess` and the views warn about it.
//
// Events the user ignored (`IgnoredEvents`) are kept in the cache and left out when deciding
// the pause, so ignoring one or taking that back applies at once, without a re-read.

import AppKit
import EventKit
import Foundation

@MainActor
final class CalendarService: CalendarServicing {
    /// Reading the local calendar store is cheap; a minute keeps the menu's meeting line fresh.
    static let refreshEvery: TimeInterval = 60
    /// A cache older than this is ignored (refresh loop stalled, Mac asleep).
    static let staleAfter: TimeInterval = 30 * 60
    static let lookBack: TimeInterval = 12 * 3600
    static let lookAhead: TimeInterval = 12 * 3600

    var enabled = false
    var graceSecs = 60
    var onStatusChanged: ((CalendarStatus) -> Void)?
    var onPauseChanged: (() -> Void)?

    private var busy: [Busy] = []
    private var ignored: [EventOccurrence]
    private let ignoredURL: URL
    private var fetchedAt: Date?
    private var store = EKEventStore()
    private var timer: Timer?
    private var storeObserver: NSObjectProtocol?
    /// Access at the last refresh, to notice a grant given in System Settings.
    private var lastAccess: CalendarAccess?

    private var grace: TimeInterval { TimeInterval(graceSecs) }

    init(ignoredURL: URL = IgnoredEvents.defaultURL) {
        self.ignoredURL = ignoredURL
        ignored = IgnoredEvents.load(from: ignoredURL)
    }

    var status: CalendarStatus {
        CalendarStatus(enabled: enabled, access: Self.access(), meeting: meetingNow(Date()), syncedAt: fetchedAt, ignored: ignored)
    }

    /// A meeting going on holds breaks until it ends, then the pause after a meeting follows.
    func pause(now: Date) -> Pause? {
        freshBusy(now).flatMap { CalendarRules.pause(busy: $0, now: now, grace: grace) }
    }

    func ignore(_ event: EventOccurrence) {
        guard !ignored.contains(event) else { return }
        Log.info("calendar", "ignoring \"\(event.title)\" until \(Self.iso(event.end))")
        setIgnored(ignored + [event])
    }

    func stopIgnoring(_ event: EventOccurrence) {
        Log.info("calendar", "no longer ignoring \"\(event.title)\"")
        setIgnored(ignored.filter { $0 != event })
    }

    /// Re-read busy events into the cache (cleared when disabled or unreadable) and publish
    /// the new status.
    func refresh() async {
        var fetched: [Busy]?
        let access = Self.access()
        if access == .granted, let lastAccess, lastAccess != .granted {
            // Granted in System Settings since the last look: a store created before the
            // grant can keep returning nothing.
            Log.info("calendar", "access granted since the last refresh, reopening the store")
            store = EKEventStore()
            observeStore()
        }
        lastAccess = access
        if enabled {
            switch access {
            case .granted:
                let now = Date()
                let (from, to) = (now.addingTimeInterval(-Self.lookBack), now.addingTimeInterval(Self.lookAhead))
                let reader = StoreReader(store: store)
                let events = await Task.detached(priority: .utility) { reader.events(from: from, to: to) }.value
                fetched = CalendarRules.busyEvents(events)
            case let access:
                Log.warn("calendar", "no calendar access (\(access.rawValue)), breaks are not held")
            }
            #if DEBUG
            if let dev = Self.devMeeting { fetched = (fetched ?? []) + [dev] }
            #endif
        }
        if let fetched {
            Log.info("calendar", "\(fetched.count) busy event(s) around now")
            #if DEBUG
            for b in fetched {
                Log.info("calendar", "busy \(Self.iso(b.interval.start)) – \(Self.iso(b.interval.end)) \"\(b.title)\"")
            }
            #endif
            busy = fetched
            fetchedAt = Date()
        } else {
            busy = []
            fetchedAt = nil
        }
        let kept = CalendarRules.stillIgnored(ignored, busy: busy, now: Date())
        if kept != ignored { setIgnored(kept, notify: false) }
        onStatusChanged?(status)
        onPauseChanged?()
    }

    /// Refresh every minute and whenever the calendar store changes. Does not ask for access:
    /// when the feature is on but the grant is missing (e.g. a rebuilt, re-signed dev app lost
    /// it), the status says so and the views show the warning.
    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: Self.refreshEvery, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        observeStore()
        Task { @MainActor in await refresh() }
    }

    /// Ask macOS for calendar access if it was never asked; resolves once the user answers.
    func requestAccess() async -> CalendarAccess {
        guard Self.access() == .notDetermined else { return Self.access() }
        do {
            let granted = try await store.requestFullAccessToEvents()
            Log.info("calendar", "access request answered: granted=\(granted)")
        } catch {
            Log.warn("calendar", "access request failed: \(error)")
        }
        let access = Self.access()
        if access == .granted {
            // A store created before the grant can keep returning nothing.
            store = EKEventStore()
            observeStore()
        }
        lastAccess = access
        onStatusChanged?(status)
        onPauseChanged?()
        return access
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Internals

    /// The cached busy events that are not ignored, when the feature is on and the cache is fresh.
    private func freshBusy(_ now: Date) -> [Busy]? {
        guard enabled, let at = fetchedAt, now.timeIntervalSince(at) <= Self.staleAfter else { return nil }
        return CalendarRules.notIgnored(busy, ignored: ignored)
    }

    /// Remember the new list (a failed write is logged: it then lasts until the app quits).
    private func setIgnored(_ next: [EventOccurrence], notify: Bool = true) {
        ignored = next
        do {
            try IgnoredEvents.save(next, to: ignoredURL)
        } catch {
            Log.error("calendar", "saving \(ignoredURL.path): \(error)")
        }
        guard notify else { return }
        onStatusChanged?(status)
        onPauseChanged?()
    }

    /// The meeting going on at `now` per a fresh cache, if the feature is on.
    private func meetingNow(_ now: Date) -> Meeting? {
        freshBusy(now).flatMap { CalendarRules.currentMeeting(busy: $0, now: now, grace: grace) }
    }

    private func observeStore() {
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.enabled else { return }
                await self.refresh()
            }
        }
    }

    private static func access() -> CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        // Denied, and write-only access cannot read events.
        default: return .denied
        }
    }

    private static func iso(_ date: Date) -> String {
        date.formatted(.iso8601)
    }

    #if DEBUG
    /// Dev aid `SME_DEV_MEETING=<minutes>`: a busy event that started a minute before launch
    /// and lasts that many minutes, read along with the calendar while the switch is on (even
    /// without calendar access), to see the paused state and "Ignore this event".
    private static let devMeeting: Busy? = {
        guard let raw = ProcessInfo.processInfo.environment["SME_DEV_MEETING"], let minutes = Double(raw), minutes > 0 else { return nil }
        let start = Date().addingTimeInterval(-60)
        let meeting = Busy(interval: Interval(start: start, end: start.addingTimeInterval(minutes * 60)), title: "Holiday", id: "sme-dev-meeting")
        Log.info("startup", "dev meeting \"Holiday\" for \(raw) min")
        return meeting
    }()
    #endif
}

/// Reads events off the main actor. EKEventStore is not annotated Sendable, but fetching
/// from a background queue is the documented way to use it; the service never mutates the
/// store while a read is in flight (it only replaces its own reference).
private struct StoreReader: @unchecked Sendable {
    let store: EKEventStore

    func events(from: Date, to: Date) -> [EventInfo] {
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: nil)
        return store.events(matching: predicate).compactMap { e in
            guard let start = e.startDate, let end = e.endDate else { return nil }
            let declined = e.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
            return EventInfo(
                interval: Interval(start: start, end: end),
                title: e.title ?? "",
                allDay: e.isAllDay,
                free: e.availability == .free,
                canceled: e.status == .canceled,
                declined: declined,
                id: e.eventIdentifier ?? ""
            )
        }
    }
}
