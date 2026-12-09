// The before-break card, opening top-right of the primary display (the user can drag it
// anywhere on a display by any part that is not a button). Under the title sits one line of
// text that never wraps: "Short break will start in 5 seconds" during the countdown, and for
// a long break the waiting messages (`BeforeBreakWaitingCopy`) once the user pressed Wait. A
// short break offers Skip. A long break offers Wait, then Skip / Start, and waiting
// escalates (`WaitEscalation`): from 1 minute the waiting time counts up on a second line
// (its space is held from the start, so a long break's card never changes height), one glow
// around the card at 1 minute, the countdown again at 10. Auto-starts when a countdown runs
// out. No background: the window paints the glass with 18 pt corners, and the glow is a
// window behind it.

import AppKit
import Observation
import SwiftUI

private enum T {
    // Polish is kept short: both buttons must fit the 360 pt card side by side.
    static let start = L("start long break", "zacznij długą przerwę")
    static let wait = L("wait", "zaczekaj")
    static let skip = L("skip", "pomiń")
    static let base = L("will start", "zacznie się")
    /// Only while a waiting stage has no message of its own in `BeforeBreakWaitingCopy`.
    static let statusWaiting = L("when you're ready", "wtedy, kiedy zechcesz")
    static let statusIn = L("in", "za")
    static let waitingPrefix = L("You've been waiting for", "Czekasz już")
    static let autoStart = L("Time until the break starts", "Czas do rozpoczęcia przerwy")
}

/// The card's buttons, for telling which one the mouse is over.
enum BeforeBreakButton: Hashable {
    case skip
    /// Wait during a countdown, Start while waiting.
    case primary
}

/// What the card shares with its window: when the light around it came on, where its
/// buttons are and which one the mouse is over, and the drag that moves it. The panel owns
/// it; the view calls `setGlowing` and the drag hooks and writes `buttonFrames`.
@MainActor
@Observable
final class BeforeBreakChrome {
    /// When the glow began; `nil` while it is off. `BeforeBreakGlow` draws from this.
    private(set) var glowStartedAt: Date?
    /// The button under the mouse, which the card lights up. Set by the panel: hover events
    /// do not reach a view of an app in the background by themselves.
    var hoveredButton: BeforeBreakButton?
    /// Where the card's buttons are, in the card's own coordinates (origin top-left).
    @ObservationIgnored var buttonFrames: [BeforeBreakButton: CGRect] = [:] {
        didSet { if buttonFrames != oldValue { onButtonFramesChanged?() } }
    }
    /// The buttons changed or moved (the mouse may now be over another one).
    @ObservationIgnored var onButtonFramesChanged: (() -> Void)?
    /// The glow is about to show (the panel puts its window in place first) or has ended.
    @ObservationIgnored var onGlowChanged: ((Bool) -> Void)?
    /// Called with how far the drag has gone since the press, in the card's own axes.
    @ObservationIgnored var onDragChanged: ((CGSize) -> Void)?
    @ObservationIgnored var onDragEnded: (() -> Void)?

    func setGlowing(_ glowing: Bool) {
        guard glowing != (glowStartedAt != nil) else { return }
        if glowing { onGlowChanged?(true) }
        glowStartedAt = glowing ? Date() : nil
        if !glowing { onGlowChanged?(false) }
    }
}

struct BeforeBreakView: View {
    let model: AppModel
    let chrome: BeforeBreakChrome
    var autoStartSecs: TimeInterval = 5

    @State private var escalation: WaitEscalation
    @State private var started = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The card's coordinate space, for `cardButton(_:hovered:)`.
    fileprivate static let space = "before-break-card"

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
                    chrome.setGlowing(glows)
                }
        }
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(ButtonFramesKey.self) { [chrome] frames in
            MainActor.assumeIsolated { chrome.buttonFrames = frames }
        }
        // The whole card is a handle: drag it anywhere (the buttons still click).
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { value in chrome.onDragChanged?(value.translation) }
                .onEnded { _ in chrome.onDragEnded?() }
        )
        #if DEBUG
        .task {
            // `SME_DEV_CARD=waiting` (dev aid): the card presses Wait by itself after a second.
            // `tour` then walks through every waiting message: a waiting minute passes every
            // 3 s, the countdown returns at "10 minutes", and 3 s later Wait is pressed again.
            let mode = ProcessInfo.processInfo.environment["SME_DEV_CARD"]
            guard mode == "waiting" || mode == "tour" else { return }
            try? await Task.sleep(for: .seconds(1))
            escalation.wait(at: Date())
            guard mode == "tour" else { return }
            for _ in 1...10 {
                try? await Task.sleep(for: .seconds(3))
                escalation.skipAhead(57)
            }
            try? await Task.sleep(for: .seconds(3))
            escalation.wait(at: Date())
        }
        #endif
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
        let text = lines(now: now)

        return HStack(alignment: .top, spacing: 12) {
            AppIconImage()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.t(Strings.title))
                    .font(.smeHeadline)
                    .accessibilityAddTraits(.isHeader)
                // Always one line, so the card does not change height as the message changes.
                Text(text.message)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .padding(.top, 2)
                if isLong {
                    // A long break's card always holds this line, empty until there is
                    // something to say, so it never changes height.
                    (text.detail ?? Text(verbatim: " "))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.top, 2)
                        .accessibilityHidden(text.detail == nil)
                }
                HStack(spacing: 8) {
                    if let fraction = escalation.countdownFraction(at: now) {
                        GlassProgressBar(fraction: fraction, height: 4, label: model.t(T.autoStart), animated: !reduceMotion)
                            .frame(maxWidth: .infinity)
                    } else {
                        Spacer(minLength: 0)
                        Button { model.skipBreak() } label: { Text(model.t(T.skip).capitalizedFirst) }
                            .glassButton(.quiet)
                            .cardButton(.skip, hovered: chrome.hoveredButton)
                    }
                    if counting && !isLong {
                        // A short break is over in seconds: waiting for it makes no sense, so its
                        // countdown offers only Skip and never escalates.
                        Button { model.skipBreak() } label: { Text(model.t(T.skip).capitalizedFirst) }
                            .glassButton(.quiet)
                            .cardButton(.skip, hovered: chrome.hoveredButton)
                    } else {
                        Button { onPrimary(counting: counting) } label: {
                            Text((counting ? model.t(T.wait) : model.t(T.start)).capitalizedFirst)
                        }
                        .glassButton(counting ? .quiet : .primary)
                        .keyboardShortcut(.defaultAction)
                        .cardButton(.primary, hovered: chrome.hoveredButton)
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

    /// The line under the title, and the smaller one below it when there is one.
    ///
    ///                     message                               detail
    /// countdown           "Long break will start in 5 seconds"  -
    /// waiting, counting   the waiting message for this minute   "You've been waiting for …"
    ///                                                           (from 1 minute on)
    /// countdown again     the message for the 10-minute mark    "Long break will start in …"
    private func lines(now: Date) -> (message: String, detail: Text?) {
        let stage = escalation.stage(at: now)
        let name = model.t(model.breakState.isLong ? Strings.breakLong : Strings.breakShort)
        let secsLeft = escalation.countdownSecsLeft(at: now) ?? Int(autoStartSecs)
        let secs = HumanDuration.accusative(HumanDuration.formatted(seconds: secsLeft, lang: model.lang), lang: model.lang)
        let startsIn = "\(name) \(model.t(T.base)) \(model.t(T.statusIn)) \(secs)".capitalizedFirst
        let copy = BeforeBreakWaitingCopy.line(for: stage, waitedSecs: escalation.waitedSecs(at: now)).map(model.t)
        let waited: Text? = waitingInfo(now: now).map { info in
            (Text("\(model.t(T.waitingPrefix)) ") + Text(info).fontWeight(.medium))
                .foregroundStyle(Theme.labelSecondary)
        }

        switch stage {
        case .countdown(_, again: false):
            return (startsIn, nil)
        case .countdown(_, again: true):
            guard let copy else { return (startsIn, waited) }
            return (copy, Text(startsIn))
        case .waiting, .counting:
            return (copy ?? "\(name) \(model.t(T.base)) \(model.t(T.statusWaiting))".capitalizedFirst, waited)
        }
    }

    /// "2 minutes" once at least a minute has passed; refreshed by the minute, on the same
    /// tick as the message above it changes.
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

/// Every button's frame in the card, gathered for `BeforeBreakChrome.buttonFrames`.
private struct ButtonFramesKey: PreferenceKey {
    static let defaultValue: [BeforeBreakButton: CGRect] = [:]
    static func reduce(value: inout [BeforeBreakButton: CGRect], nextValue: () -> [BeforeBreakButton: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private extension View {
    /// On a button of the card: report where it is, and light it up while the mouse is over it.
    func cardButton(_ button: BeforeBreakButton, hovered: BeforeBreakButton?) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: GlassButtonSize.regular.radius, style: .continuous)
                .fill(Theme.fill)
                .opacity(hovered == button ? 1 : 0)
                .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.12), value: hovered == button)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: ButtonFramesKey.self, value: [button: proxy.frame(in: .named(BeforeBreakView.space))])
            }
        }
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
