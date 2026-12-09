// The before-break card, opening top-right of the primary display (the user can drag it
// anywhere): "short break will start in 5 seconds" with a progress bar, Wait, then Skip /
// Start. Auto-starts after 5 s unless the user waits (long breaks only: a short break offers
// just Skip); waiting escalates (`WaitEscalation`):
// a light around the card after 1 minute, the countdown again after 10. No background: the
// window paints the glass with 18 pt corners, and the light is a window behind it.

import AppKit
import Observation
import SwiftUI

private enum T {
    // Polish is kept short: both buttons must fit the 360 pt card side by side.
    static let start = L("start this break", "zacznij przerwę")
    static let wait = L("wait", "zaczekaj")
    static let skip = L("skip this break", "pomiń przerwę")
    static let base = L("will start", "zacznie się")
    static let statusWaiting = L("when you're ready", "wtedy, kiedy zechcesz")
    static let statusIn = L("in", "za")
    static let waitingPrefix = L("You've been waiting for", "Czekasz już")
    static let autoStart = L("Time until the break starts", "Czas do rozpoczęcia przerwy")
}

/// What the card shares with its window: whether the light around it is on, and the drag
/// that moves it. The panel owns it; the view writes `glowing` and calls the drag hooks.
@MainActor
@Observable
final class BeforeBreakChrome {
    var glowing = false
    @ObservationIgnored var onDragChanged: (() -> Void)?
    @ObservationIgnored var onDragEnded: (() -> Void)?
}

struct BeforeBreakView: View {
    let model: AppModel
    let chrome: BeforeBreakChrome
    var autoStartSecs: TimeInterval = 5

    @State private var escalation: WaitEscalation
    @State private var started = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel, chrome: BeforeBreakChrome, autoStartSecs: TimeInterval = 5) {
        self.model = model
        self.chrome = chrome
        self.autoStartSecs = autoStartSecs
        _escalation = State(initialValue: WaitEscalation(shownAt: Date(), autoStartSecs: autoStartSecs))
    }

    var body: some View {
        TimelineView(.periodic(from: escalation.shownAt, by: 0.25)) { context in
            card(now: context.date)
                .onChange(of: escalation.glows(at: context.date), initial: true) { _, glows in
                    chrome.glowing = glows
                }
        }
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        // The whole card is a handle: drag it anywhere (the buttons still click).
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { _ in chrome.onDragChanged?() }
                .onEnded { _ in chrome.onDragEnded?() }
        )
        .task(id: escalation.autoStartAt) {
            // Each countdown starts the break when it runs out, unless Wait moved it on.
            guard let at = escalation.autoStartAt else { return }
            try? await Task.sleep(for: .seconds(max(0, at.timeIntervalSinceNow)))
            guard !Task.isCancelled, escalation.autoStartAt == at else { return }
            start()
        }
    }

    private func card(now: Date) -> some View {
        let isLong = model.breakState.isLong
        let counting = escalation.stage(at: now).isCountdown
        let name = model.t(isLong ? Strings.breakLong : Strings.breakShort)
        let secsLeft = escalation.countdownSecsLeft(at: now) ?? Int(autoStartSecs)
        let tail = counting
            ? "\(model.t(T.statusIn)) \(HumanDuration.accusative(HumanDuration.formatted(seconds: secsLeft, lang: model.lang), lang: model.lang))"
            : model.t(T.statusWaiting)
        let status = "\(name) \(model.t(T.base)) \(tail)".capitalizedFirst

        return HStack(alignment: .top, spacing: 12) {
            AppIconImage()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.t(Strings.title))
                    .font(.smeHeadline)
                    .accessibilityAddTraits(.isHeader)
                Text(status)
                    .padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
                if let info = waitingInfo(now: now) {
                    (Text("\(model.t(T.waitingPrefix)) ") + Text(info).fontWeight(.medium))
                        .foregroundStyle(Theme.labelSecondary)
                        .padding(.top, 2)
                }
                if let line = BeforeBreakWaitingCopy.line(for: escalation.stage(at: now), waitedSecs: escalation.waitedSecs(at: now)) {
                    Text(model.t(line))
                        .padding(.top, 6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if let fraction = escalation.countdownFraction(at: now) {
                        GlassProgressBar(fraction: fraction, height: 4, label: model.t(T.autoStart), animated: !reduceMotion)
                            .frame(maxWidth: .infinity)
                    } else {
                        Spacer(minLength: 0)
                        Button { model.skipBreak() } label: { Text(model.t(T.skip).capitalizedFirst) }
                            .glassButton(.quiet)
                    }
                    if counting && !isLong {
                        // A short break is over in seconds: waiting for it makes no sense, so its
                        // countdown offers only Skip and never escalates.
                        Button { model.skipBreak() } label: { Text(model.t(T.skip).capitalizedFirst) }
                            .glassButton(.quiet)
                    } else {
                        Button { onPrimary(counting: counting) } label: {
                            Text((counting ? model.t(T.wait) : model.t(T.start)).capitalizedFirst)
                        }
                        .glassButton(counting ? .quiet : .primary)
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.top, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.smeBody)
        .foregroundStyle(Theme.label)
        .padding(14)
    }

    /// "2 minutes" once at least a minute has passed; refreshed by the minute.
    private func waitingInfo(now: Date) -> String? {
        guard let secs = escalation.waitedSecs(at: now), secs >= 60 else { return nil }
        let info = HumanDuration.formatted(seconds: secs / 60 * 60, lang: model.lang)
        // "Czekasz już minutę", not "1 minuta"; "1 godzinę", not "1 godzina".
        if model.lang == .pl, info.hasPrefix("1 minuta") { return "minutę" }
        return HumanDuration.accusative(info, lang: model.lang)
    }

    private func onPrimary(counting: Bool) {
        guard counting else { return start() }
        escalation.wait(at: Date())
    }

    private func start() {
        guard !started else { return }
        started = true
        model.startBreak()
    }
}

/// The app icon from the bundle (`Images/app-icon.png`), else the running app's icon.
struct AppIconImage: View {
    var body: some View {
        let image = BundleImage.load("app-icon", "png") ?? NSApp.applicationIconImage ?? NSImage()
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
    }
}
