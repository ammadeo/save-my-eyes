// The light around the before-break card a minute into waiting (`WaitEscalation`): a soft
// sage glow just outside the card's rounded edge that breathes once, in over a second and
// slowly out, and stays off afterwards. Drawn in its own click-through window behind the
// card (`BeforeBreakPanel`), because the card's window is exactly the card and is filled by
// glass. Only the opacity changes, so Reduce Motion gets the same single fade.

import SwiftUI

struct BeforeBreakGlow: View {
    let chrome: BeforeBreakChrome
    /// Transparent space around the card. The glow must fade out well inside it (see
    /// `reach`), or the window's straight edge cuts it.
    let margin: CGFloat
    let cornerRadius: CGFloat

    /// The light sage of DESIGN.md's dark accent, oklch(76% 0.08 150), in both appearances:
    /// it should read as light, not as ink.
    private static let light = Color(.sRGB, red: 0.5513, green: 0.7524, blue: 0.5897)
    /// The wider of the two blurs. It is gone about 1.5 × this far from the card's edge:
    /// 15 pt, so the menu bar and the screen edge 12 pt from the card barely touch it.
    private static let reach: CGFloat = 10
    /// The part of `WaitEscalation.glowSecs` spent fading in.
    private static let rise = 0.35

    @State private var startedAt: Date?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: startedAt == nil)) { context in
            ring
                .opacity(opacity(at: context.date))
        }
        .onChange(of: chrome.glowing) { _, glowing in
            if glowing { startedAt = Date() }
        }
        .task(id: startedAt) {
            // Stop redrawing once the glow has faded out.
            guard startedAt != nil else { return }
            try? await Task.sleep(for: .seconds(WaitEscalation.glowSecs + 0.2))
            guard !Task.isCancelled else { return }
            startedAt = nil
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var ring: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(Self.light, lineWidth: 2)
            .shadow(color: Self.light, radius: Self.reach / 2)
            .shadow(color: Self.light, radius: Self.reach)
            .padding(margin)
    }

    /// 0 → 1 → 0 over `glowSecs`: a quick rise, a slow fall, both eased.
    private func opacity(at date: Date) -> Double {
        guard let startedAt else { return 0 }
        let t = date.timeIntervalSince(startedAt) / WaitEscalation.glowSecs
        guard t > 0, t < 1 else { return 0 }
        let x = t < Self.rise ? t / Self.rise : (1 - t) / (1 - Self.rise)
        return x * x * (3 - 2 * x)
    }
}
