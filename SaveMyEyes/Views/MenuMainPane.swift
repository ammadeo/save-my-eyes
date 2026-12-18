// The menu's first pane: next-break status (or the pause in effect, whatever its source), the
// calendar access warning when needed, the long-break shortcut, stop protection / settings rows
// and Quit. Port of ContentMenu.vue.

import SwiftUI

private enum T {
    static let breakNext = L("Next", "Następna")
    static let breakIn = L("in", "za")
    static let breakIsNow = L("is still going", "trwa")
    static let heldForMeeting = L("Moved to after your meeting", "Przesunięta na czas po spotkaniu")
    static let paused = L("Breaks are paused", "Przerwy wstrzymane")
    static let pausedUntil = L("until {time}", "do {time}")
    static let ignoreEvent = L("Ignore this event", "Ignoruj to wydarzenie")
    static let ignoreEventHint = L(
        "Breaks come back now, until this event ends. Other events with the same name still pause them",
        "Przerwy wrócą od razu, aż do końca tego wydarzenia. Inne wydarzenia o tej nazwie nadal je wstrzymają")
    static let startLongBreak = L("Start a long break now", "Rozpocznij teraz długą przerwę")
    static let stopProtection = L("Stop protection", "Wstrzymaj ochronę")
    static let settings = L("Settings", "Ustawienia")
    static let quit = L("Quit Save My Eyes", "Zakończ Save My Eyes")
}

struct MenuMainPane: View {
    let model: AppModel
    let open: (MenuPane) -> Void

    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                status(now: context.date)
            }

            if model.calendarStatus.needsAccess {
                GlassGroup { MenuCalendarAccessWarning(model: model) }
            }

            Button {
                model.startLongBreakNow()
                model.windows?.closeMenu()
            } label: {
                IconLabel(text: model.t(T.startLongBreak), icon: "play.fill", leading: true)
            }
            .glassButton(.primary, size: .large, fullWidth: true)

            GlassGroup {
                GlassRowButton(title: model.t(T.stopProtection), icon: "pause.fill", trailing: .chevron) {
                    open(.stopProtection)
                }
                GroupDivider(inset: 40)
                GlassRowButton(title: model.t(T.settings), icon: "gearshape.fill", trailing: .chevron) {
                    open(.settings)
                }
            }

            GlassGroup {
                GlassRowButton(title: model.t(T.quit), icon: "power", destructive: true, trailing: .shortcut("⌘Q")) {
                    model.quit()
                }
                .keyboardShortcut("q", modifiers: .command)
            }
        }
        // The popover builds a fresh pane each time it opens: re-read calendar access (never
        // prompts) so a grant just given in System Settings clears the warning, and which
        // devices are in use.
        .task { await model.refreshSources() }
    }

    // MARK: Status

    @ViewBuilder private func status(now: Date) -> some View {
        if let pause = model.pause(now: now) {
            pausedStatus(pause, now: now)
        } else {
            let state = model.breakState
            breakStatus(state: state, isBreakNow: state.isBreakNow(now), now: now)
        }
    }

    private func breakStatus(state: BreakState, isBreakNow: Bool, now: Date) -> some View {
        let name = model.t(state.isLong ? Strings.breakLong : Strings.breakShort)
        let label = isBreakNow ? "\(name) \(model.t(T.breakIsNow))" : "\(model.t(T.breakNext)) \(name) \(model.t(T.breakIn))"
        // Polish reads "za 1 minutę": the accusative after "za".
        let value = state.scheduledAt.map { HumanDuration.accusative(HumanDuration.between(now, $0, lang: model.lang), lang: model.lang) } ?? "—"
        return VStack(alignment: .leading, spacing: 0) {
            Text(label.capitalizedFirst)
                .foregroundStyle(Theme.labelSecondary)
            if !isBreakNow {
                Text(value)
                    .font(.system(size: 26, weight: .medium))
                    .monospacedDigit()
                    .padding(.top, 2)
                if state.heldForMeeting {
                    Text(model.t(T.heldForMeeting))
                        .font(.smeFootnote)
                        .foregroundStyle(Theme.labelSecondary)
                        .padding(.top, 4)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .statusPadding()
    }

    /// Breaks are on hold: what for (and until when, if known), then what happens next, and
    /// "Ignore this event" when a calendar event holds them. The same for every `PauseSource`;
    /// no countdown, since a pause with no known end keeps re-arming the break a few seconds ahead.
    private func pausedStatus(_ pause: Pause, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            pauseDescription(pause, now: now)
            if let event = pause.event {
                Button(model.t(T.ignoreEvent)) { model.ignoreEvent(event) }
                    .glassButton(.quiet)
                    .accessibilityHint(model.t(T.ignoreEventHint))
                    .padding(.top, 10)
            }
        }
        .statusPadding()
    }

    private func pauseDescription(_ pause: Pause, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: pause.symbol)
                    .font(.system(size: 12))
                    .accessibilityHidden(true)
                Text(model.t(pause.label))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let endsAt = pause.endsAt {
                    // A pause that ends on another day (a holiday) says which day.
                    let style = Calendar.current.isDate(endsAt, inSameDayAs: now)
                        ? Date.FormatStyle(date: .omitted, time: .shortened) : .dateTime.day().month(.abbreviated).hour().minute()
                    let time = endsAt.formatted(style.locale(model.lang.locale))
                    Text("· \(model.t(T.pausedUntil).replacingOccurrences(of: "{time}", with: time))")
                        .fixedSize()
                }
            }
            .foregroundStyle(Theme.labelSecondary)
            Text(model.t(T.paused))
                .font(.smeTitle2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            Text(model.t(pause.next))
                .font(.smeFootnote)
                .foregroundStyle(Theme.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    /// The status group: 12/14/14 padding inside a glass group.
    func statusPadding() -> some View {
        GlassGroup {
            self
                .padding(.top, 12)
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
