// The extra line the before-break card shows while the user waits, picked by how many whole
// minutes they have waited (`WaitEscalation`). One file for the copy so it can be rewritten
// without touching the card: fill the lists below and the card shows them.
//
// - `firstMinute`: from pressing Wait until a minute has passed. Shown only once.
// - `cycle`: one entry a minute from minute 1 on, in order, then from the top again for as
//   long as the card stays open.
//
// So no line in `cycle` may mention a moment in time ("in 5 minutes", "soon"): it comes back.
// Keep each line short: the card is 360 pt wide.

import Foundation

enum BeforeBreakWaitingCopy {
    // Written for people deep in focus who ignore plain reminders. The lines never tell the
    // reader what to do and never treat working as a fault: they give room and ask how the
    // body is doing. Each minute says something new, so the line is worth a glance. Only long
    // breaks offer Wait, so nothing here may imply a short break. Every line must fit on one
    // line of the card in both languages (the tests measure it), so the card keeps its height.

    /// Minute 0: right after Wait.
    static let firstMinute = L("No rush, this can wait for you", "Bez pośpiechu, to może poczekać")
    /// Minute 1 on, one a minute, round and round.
    static let cycle: [L] = [
        L("Would you like to start the long break now?", "Chcesz zacząć teraz długą przerwę?"),
        L("How are your shoulders doing?", "Jak się mają twoje ramiona?"),
        L("Your eyes have been working hard too", "Twoje oczy też ciężko pracują"),
        L("Your work will be here after the break", "Praca poczeka tu na ciebie po przerwie"),
        L("The break is here whenever you want it", "Przerwa czeka, kiedy tylko zechcesz"),
        L("A stretch and some water might feel good", "Ruch i łyk wody mogą dobrze zrobić"),
        L("How's your energy right now?", "Ile masz teraz energii?"),
        L("Rest is part of the work, too", "Odpoczynek to też część pracy"),
        L("How are your hands and wrists feeling?", "Jak się czują twoje dłonie i nadgarstki?"),
    ]

    /// Every line, for the tests.
    static var all: [L] { [firstMinute] + cycle }

    /// The line for this moment, if any.
    static func line(for stage: WaitEscalation.Stage, waitedSecs: Int?) -> L? {
        guard stage == .waiting, let waitedSecs else { return nil }
        let minute = waitedSecs / 60
        guard minute > 0 else { return firstMinute }
        return cycle.isEmpty ? nil : cycle[(minute - 1) % cycle.count]
    }
}
