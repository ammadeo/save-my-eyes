// How the before-break card moves when dragged. It may sit anywhere on a display but never
// closer than a margin to the edge of the work area:
//
// - While dragging, pulling it past that limit meets growing resistance (`rubberBanded`):
//   the card follows less and less and never gets further than `reach` past the limit.
// - On release it settles back to the nearest allowed spot (`clamped`) on a short, lightly
//   bouncing spring (`SpringBack`). It stays where the user put it otherwise.
//
// Pure, so the rules can be unit-tested; `BeforeBreakPanel` applies them. Points are window
// origins (bottom-left corner) in screen coordinates.

import CoreGraphics
import Foundation

enum CardDragRules {
    /// The furthest the card can be pulled past its limit, however far the mouse goes.
    static let reach: CGFloat = 48
    /// How quickly resistance builds: the first points past the limit follow at about this rate.
    private static let give: CGFloat = 0.55

    /// Every origin a card of `size` may rest at inside `area`, `margin` from each edge. A
    /// card larger than the area gets a single spot on that axis, at the near edge.
    static func limits(for size: CGSize, in area: CGRect, margin: CGFloat) -> CGRect {
        let x = area.minX + margin
        let y = area.minY + margin
        return CGRect(
            x: x, y: y,
            width: max(0, area.maxX - margin - size.width - x),
            height: max(0, area.maxY - margin - size.height - y)
        )
    }

    static func clamped(_ origin: CGPoint, to limits: CGRect) -> CGPoint {
        CGPoint(x: min(max(origin.x, limits.minX), limits.maxX), y: min(max(origin.y, limits.minY), limits.maxY))
    }

    /// Where the card shows while the drag asks for `origin`: the same spot inside the
    /// limits, and held back by `resisted` past them.
    static func rubberBanded(_ origin: CGPoint, in limits: CGRect) -> CGPoint {
        let inside = clamped(origin, to: limits)
        return CGPoint(x: inside.x + resisted(origin.x - inside.x), y: inside.y + resisted(origin.y - inside.y))
    }

    /// The distance shown for a pull of `overshoot` points past the limit (either direction):
    /// about half of it at first, flattening out towards `reach`.
    static func resisted(_ overshoot: CGFloat) -> CGFloat {
        let pull = abs(overshoot)
        let shown = reach * (1 - 1 / (pull * give / reach + 1))
        return overshoot < 0 ? -shown : shown
    }
}

/// The settle after a release: a spring from `from` to `to` that overshoots a little and is
/// at rest after `duration`.
struct SpringBack: Equatable {
    let from: CGPoint
    let to: CGPoint
    /// Seconds for one undamped swing; smaller is snappier.
    var response: Double = 0.32
    /// 1 would not bounce at all; lower bounces more.
    var damping: Double = 0.68

    private var omega: Double { 2 * .pi / response }

    /// When what is left of the motion is under half a percent.
    var duration: Double { log(200) / (damping * omega) }

    /// How much of the way is covered `t` seconds in: 0 at the start, a little past 1 at the
    /// bounce, 1 at rest.
    func progress(at t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < duration else { return 1 }
        let damped = omega * (1 - damping * damping).squareRoot()
        let decay = exp(-damping * omega * t)
        return 1 - decay * (cos(damped * t) + damping * omega / damped * sin(damped * t))
    }

    func position(at t: Double) -> CGPoint {
        let p = progress(at: t)
        return CGPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p)
    }
}
