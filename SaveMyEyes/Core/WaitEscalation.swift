// How the before-break card escalates while the user keeps pressing Wait (long breaks only:
// a short break's countdown offers Skip instead). People deep in focus ignore a card that
// just sits there, so waiting nudges in steps and then gives up politely:
//
//   countdown ──Wait──▶ waiting ─ ─(glow once at 1 min)─ ─▶ ──10 min──▶ countdown again
//       │                                                                 │       │
//       └── 5 s ──▶ break starts ◀──────────────── 5 s ───────────────────┘     Wait
//                                                                                 ▼
//                                                                             counting
//
// - countdown: "starts in 5 seconds" with a progress bar; the break starts when it runs out.
// - waiting: Skip / Start, and "You've been waiting for …" once a minute has passed. At one
//   minute a light around the card's outside edge breathes once (`glowSecs`), then stays off.
// - countdown again: after 10 minutes of waiting, the 5 s countdown comes back. Wait once
//   more and the card stops escalating for good.
// - counting: Skip / Start and the waiting time counting up until dismissed.
//
// Pure, so the steps can be unit-tested; `BeforeBreakView` shows them.

import Foundation

struct WaitEscalation: Equatable {
    /// How long the one glow lasts, fade in to fade out.
    static let glowSecs: TimeInterval = 3
    /// Seconds of waiting before the card glows, once.
    static var glowAfter: TimeInterval { devSecs ?? 60 }
    /// Seconds of waiting before the countdown comes back.
    static var countdownAgainAfter: TimeInterval { (devSecs ?? 60) * 10 }

    /// `SME_DEV_WAIT_SECS` (dev aid): glow after this many seconds of waiting and count down
    /// again after ten times as many, instead of 1 and 10 minutes.
    private static let devSecs: TimeInterval? =
        ProcessInfo.processInfo.environment["SME_DEV_WAIT_SECS"]
            .flatMap { TimeInterval($0.trimmingCharacters(in: .whitespaces)) }
            .flatMap { $0 > 0 ? $0 : nil }

    enum Stage: Equatable {
        /// The progress bar runs from `from` to the break. `again` after 10 minutes of waiting.
        case countdown(from: Date, again: Bool)
        case waiting
        /// The second Wait: only the waiting time counts up from here on.
        case counting

        var isCountdown: Bool {
            if case .countdown = self { return true }
            return false
        }
    }

    let shownAt: Date
    var autoStartSecs: TimeInterval = 5
    var glowAfter: TimeInterval = WaitEscalation.glowAfter
    var countdownAgainAfter: TimeInterval = WaitEscalation.countdownAgainAfter
    /// The first Wait.
    private(set) var waitedAt: Date?
    /// The Wait on the second countdown.
    private(set) var waitedAgainAt: Date?

    init(shownAt: Date, autoStartSecs: TimeInterval = 5) {
        self.shownAt = shownAt
        self.autoStartSecs = autoStartSecs
    }

    func stage(at now: Date) -> Stage {
        guard let waitedAt else { return .countdown(from: shownAt, again: false) }
        if waitedAgainAt != nil { return .counting }
        let waited = now.timeIntervalSince(waitedAt)
        if waited >= countdownAgainAfter {
            return .countdown(from: waitedAt.addingTimeInterval(countdownAgainAfter), again: true)
        }
        return .waiting
    }

    /// The light around the card: one glow of `glowSecs`, a minute into the first wait.
    func glows(at now: Date) -> Bool {
        guard let waitedAt, waitedAgainAt == nil else { return false }
        let waited = now.timeIntervalSince(waitedAt)
        return waited >= glowAfter && waited < glowAfter + Self.glowSecs
    }

    /// When the break starts by itself, if nobody presses anything; `nil` once it never will.
    var autoStartAt: Date? {
        guard let waitedAt else { return shownAt.addingTimeInterval(autoStartSecs) }
        guard waitedAgainAt == nil else { return nil }
        return waitedAt.addingTimeInterval(countdownAgainAfter + autoStartSecs)
    }

    /// The bar's progress from 0 to 1, during a countdown.
    func countdownFraction(at now: Date) -> Double? {
        guard case let .countdown(from, _) = stage(at: now) else { return nil }
        return min(1, max(0, now.timeIntervalSince(from) / autoStartSecs))
    }

    /// Whole seconds left on a countdown, at least 1.
    func countdownSecsLeft(at now: Date) -> Int? {
        guard case let .countdown(from, _) = stage(at: now) else { return nil }
        return max(1, Int((autoStartSecs - now.timeIntervalSince(from)).rounded(.up)))
    }

    /// Seconds since the first Wait (the "You've been waiting for …" line).
    func waitedSecs(at now: Date) -> Int? {
        waitedAt.map { max(0, Int(now.timeIntervalSince($0))) }
    }

    #if DEBUG
    /// Dev aid (`SME_DEV_CARD=tour`): as if `secs` more seconds of waiting had passed.
    mutating func skipAhead(_ secs: TimeInterval) {
        waitedAt = waitedAt?.addingTimeInterval(-secs)
    }
    #endif

    /// The Wait button: on a countdown it moves to the next stage; otherwise it does nothing.
    mutating func wait(at now: Date) {
        guard case let .countdown(_, again) = stage(at: now) else { return }
        if again { waitedAgainAt = now } else { waitedAt = now }
    }
}
