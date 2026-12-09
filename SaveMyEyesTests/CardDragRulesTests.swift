import XCTest
@testable import SaveMyEyes

/// Dragging the before-break card: where it may rest, the resistance past that, and the
/// spring that brings it back.
final class CardDragRulesTests: XCTestCase {
    /// A 1440 × 875 work area with the Dock below it, and a 360 × 116 card.
    private let area = CGRect(x: 0, y: 25, width: 1440, height: 850)
    private let card = CGSize(width: 360, height: 116)
    private var limits: CGRect { CardDragRules.limits(for: card, in: area, margin: 12) }

    func testLimitsKeepTheWholeCardAMarginFromEveryEdge() {
        XCTAssertEqual(limits.minX, 12)
        XCTAssertEqual(limits.minY, 37)
        XCTAssertEqual(limits.maxX, 1440 - 12 - 360)
        XCTAssertEqual(limits.maxY, 875 - 12 - 116)
    }

    func testACardLargerThanTheAreaHasOneSpot() {
        let tiny = CardDragRules.limits(for: card, in: CGRect(x: 100, y: 100, width: 300, height: 100), margin: 12)
        XCTAssertEqual(tiny, CGRect(x: 112, y: 112, width: 0, height: 0))
    }

    func testInsideTheLimitsTheCardGoesWhereItIsDragged() {
        let spot = CGPoint(x: 500, y: 400)
        XCTAssertEqual(CardDragRules.clamped(spot, to: limits), spot)
        XCTAssertEqual(CardDragRules.rubberBanded(spot, in: limits), spot)
    }

    func testReleasedPastAnEdgeItReturnsToTheNearestSpotNotToTheCorner() {
        // Dropped off the left edge, half-way up: back to the left limit at the same height.
        XCTAssertEqual(CardDragRules.clamped(CGPoint(x: -200, y: 400), to: limits), CGPoint(x: 12, y: 400))
        // Dropped past the bottom-right corner: both axes come back.
        XCTAssertEqual(CardDragRules.clamped(CGPoint(x: 5_000, y: -50), to: limits), CGPoint(x: limits.maxX, y: 37))
    }

    func testPullingPastTheLimitMeetsGrowingResistance() {
        XCTAssertEqual(CardDragRules.resisted(0), 0)
        // The first points follow at about half speed.
        XCTAssertEqual(CardDragRules.resisted(10), 5, accuracy: 0.6)
        // Further out each point counts for less, and the card never passes `reach`.
        var last: CGFloat = 0
        var lastStep: CGFloat = .infinity
        for pull in stride(from: CGFloat(20), through: 2_000, by: 20) {
            let shown = CardDragRules.resisted(pull)
            XCTAssertGreaterThan(shown, last)
            XCTAssertLessThan(shown - last, lastStep)
            XCTAssertLessThan(shown, CardDragRules.reach)
            lastStep = shown - last
            last = shown
        }
        XCTAssertEqual(CardDragRules.resisted(-150), -CardDragRules.resisted(150))
    }

    func testRubberBandOnlyHoldsBackTheAxisThatIsPastTheLimit() {
        let shown = CardDragRules.rubberBanded(CGPoint(x: limits.maxX + 100, y: 400), in: limits)
        XCTAssertEqual(shown.y, 400)
        XCTAssertEqual(shown.x, limits.maxX + CardDragRules.resisted(100))
        XCTAssertLessThan(shown.x, limits.maxX + 100)
    }

    func testSpringStartsAtTheDropAndRestsExactlyOnTheTarget() {
        let spring = SpringBack(from: CGPoint(x: 1_100, y: 400), to: CGPoint(x: 1_068, y: 400))
        XCTAssertEqual(spring.position(at: 0), spring.from)
        XCTAssertEqual(spring.position(at: spring.duration), spring.to)
        XCTAssertEqual(spring.position(at: 10), spring.to)
        XCTAssertLessThan(spring.duration, 0.6)
    }

    func testSpringBouncesALittleAndOnlyOnce() {
        let spring = SpringBack(from: .zero, to: CGPoint(x: 100, y: 0))
        let samples = stride(from: 0.0, through: spring.duration, by: 0.005).map { spring.progress(at: $0) }
        let peak = samples.max() ?? 0
        // Past the target, but by less than a tenth of the way.
        XCTAssertGreaterThan(peak, 1.01)
        XCTAssertLessThan(peak, 1.1)
        // It never swings back below the target by more than a hair after passing it.
        let afterPeak = samples.drop { $0 < peak }
        XCTAssertGreaterThan(afterPeak.min() ?? 0, 0.99)
    }
}
