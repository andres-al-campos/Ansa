import AnsaCore
import SwiftUI

/// The one place a drag is made. `TouchOwner` says who has the touch; the
/// drags here run their code only for the one that has it.
///
/// tests/one-touch-owner.sh fails on a drag made anywhere else.
@MainActor @Observable final class TouchModel {
    /// Whether the list must keep still. Kept apart from `touch`, which changes
    /// on every touch, so views redraw only when this does.
    private(set) var holdsList = false
    /// Where the finger was last seen, in global space: where a row that a
    /// press picks up starts from.
    @ObservationIgnored private(set) var finger: CGPoint = .zero
    @ObservationIgnored private var touch = TouchOwner() {
        didSet { if holdsList != touch.holdsList { holdsList = touch.holdsList } }
    }

    /// The page's drag. It sees every touch from its first point, so it is the
    /// one that judges them. `moved` runs only for a back swipe; `ended` runs
    /// for every touch and is told whether it was one, so a pull the system cut
    /// short is put back by the next; never while the page is landing.
    func pageDrag(
        canGoBack: @escaping () -> Bool,
        moved: @escaping (DragGesture.Value) -> Void,
        ended: @escaping (DragGesture.Value, _ wasBack: Bool) -> Void
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { g in
                self.touch.moved(
                    from: g.startLocation, by: g.translation, canGoBack: canGoBack())
                if self.touch.owner == .back { moved(g) }
            }
            .onEnded { g in
                guard self.touch.owner != .landing else { return }
                ended(g, self.touch.owner == .back)
                self.touch.lift()
            }
    }

    /// A row's swipe. `ended` runs for every touch on the row; what the row
    /// had open says whether it was a swipe. An `inert` row never asks for the
    /// touch, so it can't hold the list still for nothing.
    func rowDrag(
        inert: Bool,
        moved: @escaping (DragGesture.Value) -> Void,
        ended: @escaping (DragGesture.Value) -> Void
    ) -> some Gesture {
        DragGesture(minimumDistance: RowSwipe.axisThreshold, coordinateSpace: .local)
            .onChanged { g in if !inert, self.touch.claimRowSwipe() { moved(g) } }
            .onEnded(ended)
    }

    /// The row in the air following the finger. Global, matching the measured
    /// row frames.
    func carryDrag(
        moved: @escaping (DragGesture.Value) -> Void, ended: @escaping () -> Void
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { g in
                self.finger = g.location
                if self.touch.owner == .carry { moved(g) }
            }
            .onEnded { _ in ended() }
    }

    func claimCarry() -> Bool { touch.claimCarry() }
    func land() { touch.land() }
    func landed() { touch.landed() }
}
