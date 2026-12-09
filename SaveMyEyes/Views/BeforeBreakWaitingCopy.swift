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
    // Written for people deep in focus who ignore plain reminders. The lines never tell the
    // reader what to do and never treat working as a fault: they give room, ask how the body
    // is doing, and say plainly what the card will do next (minutes 5 and 9). Each minute says
    // something new, so the line is worth a glance. After the second Wait the card goes quiet.
    // Only long breaks offer Wait, so nothing here may imply a short break. Every line must fit
    // on one line of the card in both languages (the tests measure it), so the card keeps its height.

    /// Minutes 0 to 9 of waiting, in order. Fewer than ten entries leave the rest blank.
    static let byMinute: [L] = [
        L("No rush, this can wait for you", "Bez pośpiechu, to może poczekać"),
        // Minute 1 comes with the one glow: the moment to notice a minute has gone by, so it asks.
        L("Would you like to start the long break now?", "Chcesz zacząć teraz długą przerwę?"),
        L("How are your shoulders doing?", "Jak się mają twoje ramiona?"),
        L("Your eyes have been working hard too", "Twoje oczy też ciężko pracują"),
        L("Your work will be here after the break", "Praca poczeka tu na ciebie po przerwie"),
        L("We'll check in again in 5 minutes", "Odezwiemy się znowu za 5 minut"),
        L("A stretch and some water might feel good", "Ruch i łyk wody mogą dobrze zrobić"),
        L("How's your energy right now?", "Ile masz teraz energii?"),
        L("Rest is part of the work, too", "Odpoczynek to też część pracy"),
        L("We'll try to start your break in a minute", "Za minutę spróbujemy zacząć przerwę"),
    ]
    /// The countdown at 10 minutes.
    static let countdownAgain: L? = L("It's been 10 minutes. How about a break?", "Minęło 10 minut. Może teraz przerwa?")
    /// Everything after the second Wait.
    static let afterTen: L? = L("We'll stay quiet. The break is here for you", "Już nie przeszkadzamy. Przerwa poczeka")

    /// The line for this moment, if any.
    static func line(for stage: WaitEscalation.Stage, waitedSecs: Int?) -> L? {
        switch stage {
        case .countdown(_, again: false): nil
        case .countdown(_, again: true): countdownAgain
        case .counting: afterTen
        case .waiting:
            waitedSecs.flatMap { secs in
                let minute = secs / 60
                return byMinute.indices.contains(minute) ? byMinute[minute] : nil
            }
        }
    }
}
