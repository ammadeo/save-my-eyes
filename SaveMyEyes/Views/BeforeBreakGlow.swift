// The light around the before-break card once the user has waited a while
// (`WaitEscalation`): a soft sage glow just outside the card's rounded edge that breathes
// about once a second. Drawn in its own click-through window behind the card
// (`BeforeBreakPanel`), because the card's window is exactly the card and is filled by glass.
// With Reduce Motion on, the glow stays lit instead of pulsing.

import SwiftUI

struct BeforeBreakGlow: View {
    let chrome: BeforeBreakChrome
    /// Transparent space around the card that the glow spreads into.
    let margin: CGFloat
    let cornerRadius: CGFloat

    /// The light sage of DESIGN.md's dark accent, oklch(76% 0.08 150), in both appearances:
    /// it should read as light, not as ink.
    private static let light = Color(.sRGB, red: 0.5513, green: 0.7524, blue: 0.5897)
    /// One breath, in seconds.
    private static let period: Double = 1.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !chrome.glowing || reduceMotion)) { context in
            ring
                .opacity(opacity(at: context.date))
        }
        .animation(.easeInOut(duration: 0.6), value: chrome.glowing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var ring: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(Self.light, lineWidth: 2)
            .shadow(color: Self.light, radius: margin / 3)
            .shadow(color: Self.light.opacity(0.8), radius: margin / 1.5)
            .padding(margin)
    }

    private func opacity(at date: Date) -> Double {
        guard chrome.glowing else { return 0 }
        if reduceMotion { return 0.85 }
        // 0.3 → 1 → 0.3, a smooth sine.
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period
        return 0.65 - 0.35 * cos(phase * 2 * .pi)
    }
}
