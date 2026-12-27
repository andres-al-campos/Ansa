import CoreGraphics
import Testing

@testable import AnsaCore

struct TouchOwnerTests {
    private let middle = CGPoint(x: 200, y: 300)
    private let edge = CGPoint(x: 10, y: 300)

    private func owner(from start: CGPoint, _ path: [CGSize], canGoBack: Bool = true) -> TouchOwner {
        var touch = TouchOwner()
        for travel in path { touch.moved(from: start, by: travel, canGoBack: canGoBack) }
        return touch
    }

    @Test func aScrollFromTheEdgeThatDriftsRightStaysAScroll() {
        let touch = owner(from: edge, [
            CGSize(width: 0, height: 10), CGSize(width: 2, height: 40),
            CGSize(width: 60, height: 60), CGSize(width: 140, height: 70),
        ])
        #expect(touch.owner == .scroll)
        #expect(!touch.holdsList)
    }

    @Test func aThumbArcingOffTheEdgeGoesBack() {
        #expect(owner(from: edge, [CGSize(width: 4, height: 5)]).owner == .back)
    }

    @Test func nothingToGoBackToLeavesTheEdgeToTheRow() {
        let path = [CGSize(width: 30, height: 2)]
        #expect(owner(from: edge, path, canGoBack: false).owner == .sideways)
        #expect(owner(from: CGPoint(x: 50, y: 0), path).owner == .scroll)
    }

    @Test func aRowTakesOnlyASidewaysTouch() {
        var sideways = owner(from: middle, [CGSize(width: -30, height: 5)])
        let took = sideways.claimRowSwipe()
        #expect(took)
        #expect(sideways.holdsList)
        var scroll = owner(from: middle, [CGSize(width: 5, height: 30)])
        let swiped = scroll.claimRowSwipe()
        let carried = scroll.claimCarry()
        #expect(!swiped && !carried)
    }

    @Test func aNewTouchStartsOverEvenWhenTheLastNeverEnded() {
        var touch = owner(from: middle, [CGSize(width: -30, height: 5)])
        _ = touch.claimRowSwipe()
        touch.moved(from: CGPoint(x: 210, y: 90), by: .zero, canGoBack: true)
        #expect(touch.owner == .undecided)
    }

    @Test func thePageKeepsTheTouchUntilItLands() {
        var touch = owner(from: edge, [CGSize(width: 150, height: 0)])
        touch.land()
        touch.lift()
        touch.moved(from: middle, by: CGSize(width: 0, height: 50), canGoBack: true)
        #expect(touch.owner == .landing)
        touch.landed()
        #expect(touch.owner == .undecided)
    }

    @Test func aHeldRowKeepsTheTouchWhicheverReportsFirst() {
        var touch = TouchOwner()
        _ = touch.claimCarry()
        touch.moved(from: edge, by: CGSize(width: 90, height: 0), canGoBack: true)
        #expect(touch.owner == .carry)
    }

    /// Law: once a touch has an owner, no path the finger takes, and nothing
    /// that asks for it, gives it to another before the finger lifts.
    @Test func aTouchNeverChangesOwner() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<5_000 {
            var touch = TouchOwner()
            let start = CGPoint(x: .random(in: 0...390, using: &random), y: 300)
            let canGoBack = Bool.random(using: &random)
            var at = CGSize.zero
            var decided: TouchOwner.Owner?
            for _ in 0..<30 {
                at.width += .random(in: -25...25, using: &random)
                at.height += .random(in: -25...25, using: &random)
                touch.moved(from: start, by: at, canGoBack: canGoBack)
                switch Int.random(in: 0..<4, using: &random) {
                case 0: _ = touch.claimRowSwipe()
                case 1: _ = touch.claimCarry()
                default: break
                }
                if let decided {
                    let taken = decided == .sideways && touch.owner == .rowSwipe
                    #expect(touch.owner == decided || taken, "\(decided) became \(touch.owner)")
                }
                if touch.owner != .undecided { decided = touch.owner }
            }
        }
    }
}
