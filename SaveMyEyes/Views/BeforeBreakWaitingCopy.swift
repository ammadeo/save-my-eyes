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
    // Written for people deep in focus who ignore plain reminders: each minute says something
    // new, so the line is worth a glance, and none of it scolds. The arc runs from "sure, finish
    // up" through making the stop easy (a good place to pause, a note to come back to) to a
    // fair warning at minute 9. After the second Wait the card stops asking.

    /// Minutes 0 to 9 of waiting, in order. Fewer than ten entries leave the rest blank.
    static let byMinute: [L] = [
        L("Sure, finish your thought first.", "Jasne, najpierw dokończ myśl."),
        L("Look for a good place to pause.", "Poszukaj dobrego miejsca na pauzę."),
        L("Note your next step so it's easy to come back.", "Zapisz następny krok, żeby łatwo wrócić."),
        L("Your eyes have been on this screen a while.", "Twoje oczy od dłuższej chwili patrzą w ekran."),
        L("Your work will still be here after the break.", "Praca poczeka tu na ciebie po przerwie."),
        L("We'll ask again in 5 minutes.", "Zapytamy znowu za 5 minut."),
        L("A stretch, a sip of water, then back to it.", "Przeciągnij się, napij wody i wracaj do pracy."),
        L("Finish this bit, then give your eyes a rest.", "Skończ ten fragment i daj odpocząć oczom."),
        L("Good time to save and step away.", "Dobry moment, żeby zapisać i wstać od biurka."),
        L("In a minute, we'll try to start your break again.", "Za minutę znów spróbujemy zacząć przerwę."),
    ]
    /// The countdown at 10 minutes.
    static let countdownAgain: L? = L("Ten minutes have passed. Time for that break.", "Minęło 10 minut. Pora na tę przerwę.")
    /// Everything after the second Wait.
    static let afterTen: L? = L("No more nudges. It's your call from here.", "Już nie poganiamy. Decyzja należy do ciebie.")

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
