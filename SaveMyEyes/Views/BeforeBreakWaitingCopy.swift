// The extra line the before-break card shows while the user waits, picked by how many whole
// minutes they have waited (`WaitEscalation`). One file for the copy so it can be rewritten
// without touching the card: fill the lists below and the card shows them.
//
// - `byMinute[n]`: while waiting, from minute n to n+1 (n = 0...9). Minute 9 warns that the
//   countdown is coming back soon.
// - `countdownAgain`: the countdown that comes back at 10 minutes.
// - `afterTen`: after the second Wait, for as long as the card stays open.
//
// A missing entry shows no extra line. Keep each line short: the card is 360 pt wide.

import Foundation

enum BeforeBreakWaitingCopy {
    /// Minutes 0 to 9 of waiting, in order. Fewer than ten entries leave the rest blank.
    static let byMinute: [L] = []
    /// The countdown at 10 minutes.
    static let countdownAgain: L? = nil
    /// Everything after the second Wait.
    static let afterTen: L? = nil

    /// The line for this moment, if any.
    static func line(for stage: WaitEscalation.Stage, waitedSecs: Int?) -> L? {
        switch stage {
        case .countdown(_, again: false): nil
        case .countdown(_, again: true): countdownAgain
        case .counting: afterTen
        case .waiting, .glowing:
            waitedSecs.flatMap { secs in
                let minute = secs / 60
                return byMinute.indices.contains(minute) ? byMinute[minute] : nil
            }
        }
    }
}
