// The before-break card's two steps for a long break (a short break's countdown offers Skip
// instead):
//
//   countdown ──Wait──▶ waiting (until Start, Skip or the card closes)
//       │
//       └── 5 s ──▶ break starts
//
// - countdown: "starts in 5 seconds" with a progress bar; the break starts when it runs out.
// - waiting: Skip / Start, a gentle message that changes every minute
//   (`BeforeBreakWaitingCopy`), and "You've been waiting for …" once a minute has passed.
//   The card never starts the break by itself from here.
//
// Pure, so the steps can be unit-tested; `BeforeBreakView` shows them.

import Foundation

struct WaitEscalation: Equatable {
    enum Stage: Equatable {
        /// The progress bar runs from `from` to the break.
        case countdown(from: Date)
        case waiting

        var isCountdown: Bool {
            if case .countdown = self { return true }
            return false
        }
    }

    let shownAt: Date
    var autoStartSecs: TimeInterval = 5
    /// The Wait press.
    private(set) var waitedAt: Date?

    init(shownAt: Date, autoStartSecs: TimeInterval = 5) {
        self.shownAt = shownAt
        self.autoStartSecs = autoStartSecs
    }

    func stage(at now: Date) -> Stage {
        waitedAt == nil ? .countdown(from: shownAt) : .waiting
    }

    /// When the break starts by itself, if nobody presses anything; `nil` once it never will.
    var autoStartAt: Date? {
        waitedAt == nil ? shownAt.addingTimeInterval(autoStartSecs) : nil
    }

    /// The bar's progress from 0 to 1, during the countdown.
    func countdownFraction(at now: Date) -> Double? {
        guard case let .countdown(from) = stage(at: now) else { return nil }
        return min(1, max(0, now.timeIntervalSince(from) / autoStartSecs))
    }

    /// Whole seconds left on the countdown, at least 1.
    func countdownSecsLeft(at now: Date) -> Int? {
        guard case let .countdown(from) = stage(at: now) else { return nil }
        return max(1, Int((autoStartSecs - now.timeIntervalSince(from)).rounded(.up)))
    }

    /// Seconds since Wait (the "You've been waiting for …" line and the message's minute).
    func waitedSecs(at now: Date) -> Int? {
        waitedAt.map { max(0, Int(now.timeIntervalSince($0))) }
    }

    #if DEBUG
    /// Dev aid (`SME_DEV_CARD=tour`): as if `secs` more seconds of waiting had passed.
    mutating func skipAhead(_ secs: TimeInterval) {
        waitedAt = waitedAt?.addingTimeInterval(-secs)
    }
    #endif

    /// The Wait button: during the countdown it moves on to waiting; otherwise it does nothing.
    mutating func wait(at now: Date) {
        guard waitedAt == nil else { return }
        waitedAt = now
    }
}
