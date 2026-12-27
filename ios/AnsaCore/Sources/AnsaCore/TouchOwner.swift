import CoreGraphics

/// Which one thing a finger is moving: a row, the page, a carried row, or the
/// list's own scroll.
///
/// Every gesture on the page recognises at once, so left alone two of them can
/// act on one touch. Each used to judge direction for itself, and each new
/// swipe could get it wrong again. Here the touch is judged once and the
/// answer holds until the finger lifts.
public struct TouchOwner: Equatable, Sendable {
    public enum Owner: Equatable, Sendable {
        /// The finger has not said yet.
        case undecided
        /// The list scrolls, and nothing else may start until the finger lifts.
        case scroll
        /// Going sideways, and free for a row to take.
        case sideways
        case rowSwipe
        /// The page is being pulled back to the screen before it.
        case back
        /// The page is finishing a back swipe. No finger can take it.
        case landing
        /// A row is in the air.
        case carry
    }

    public private(set) var owner: Owner = .undecided
    private var start: CGPoint?

    public init() {}

    /// How far in from the left edge a back swipe can start.
    public static let backStrip: CGFloat = 32
    /// How far in a row's swipe stays out of the way. Wider than `backStrip`: a
    /// thumb coming off the bezel lands past 32, and a row opening there reads
    /// as the back swipe going wrong.
    public static let rowFreeStrip: CGFloat = 64
    /// How many points a back swipe may drift down per point it goes right. A
    /// thumb coming off the bezel moves in an arc.
    public static let backDrift: CGFloat = 1.5

    /// Whether the list must keep still.
    public var holdsList: Bool {
        switch owner {
        case .rowSwipe, .back, .landing, .carry: true
        case .undecided, .scroll, .sideways: false
        }
    }

    /// The finger that landed at `start` has travelled `by`.
    public mutating func moved(from start: CGPoint, by travel: CGSize, canGoBack: Bool) {
        guard owner != .landing else { return }
        // A new touch. Checked here and not only in `lift`, because a gesture
        // the system cancels never reports that it ended.
        if start != self.start {
            // A hold can pick a row up before the page's drag first reports.
            let pickedUpFirst = owner == .carry && self.start == nil
            self.start = start
            if !pickedUpFirst { owner = .undecided }
        }
        guard owner == .undecided else { return }
        // From the first point rather than 20 in, so the page stays under the
        // finger the whole way.
        if canGoBack, start.x < Self.backStrip, travel.width > 0,
            abs(travel.height) < travel.width * Self.backDrift
        {
            owner = .back
            return
        }
        switch RowSwipe.axis(dx: travel.width, dy: travel.height) {
        case nil: break
        case .vertical: owner = .scroll
        case .horizontal:
            owner = canGoBack && start.x < Self.rowFreeStrip ? .scroll : .sideways
        }
    }

    /// A row asks for the touch. True while it has it.
    public mutating func claimRowSwipe() -> Bool {
        if owner == .sideways { owner = .rowSwipe }
        return owner == .rowSwipe
    }

    /// A held row asks to be picked up. Refused once the finger is doing
    /// something else.
    public mutating func claimCarry() -> Bool {
        if owner == .undecided { owner = .carry }
        return owner == .carry
    }

    /// The back swipe went far enough: the page keeps the touch until `landed`.
    public mutating func land() {
        if owner == .back { owner = .landing }
    }

    public mutating func landed() {
        guard owner == .landing else { return }
        owner = .undecided
        start = nil
    }

    public mutating func lift() {
        guard owner != .landing else { return }
        owner = .undecided
        start = nil
    }
}
