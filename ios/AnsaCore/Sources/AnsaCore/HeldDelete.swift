/// Whether a Delete is still the press that just removed a row.
///
/// Holding Delete clears a row, removes it, and would go on into the row above.
/// One press removes one row, so once a row goes, Delete does nothing until the
/// key is let go. iOS never says when that is, only that another Delete came,
/// so this goes by the rhythm: a held key sends a second Delete after about
/// 0.48s, then one every 0.12s (measured on the iPhone simulator's keyboard).
///
/// Taps closer together than `pause` count as a hold too, so quick tapping
/// also stops at one row until the thumb rests.
public struct HeldDelete {
    static let pause = 0.3
    static let firstRepeat = 0.4...0.56

    private enum State {
        case free
        /// A row went. `fresh`: on the first Delete of a press, so the next one
        /// of a hold comes only after the longer first wait.
        case removed(fresh: Bool)
    }
    private var state = State.free
    private var last = -Double.infinity
    private var gap = Double.infinity

    public init() {}

    /// A Delete arrived at `time`, in seconds. False: it's the same hold, so
    /// it should do nothing.
    public mutating func allows(at time: Double) -> Bool {
        gap = time - last
        last = time
        guard case .removed(let fresh) = state else { return true }
        if gap < Self.pause || (fresh && Self.firstRepeat.contains(gap)) {
            state = .removed(fresh: false)
            return false
        }
        state = .free
        return true
    }

    /// The Delete just allowed removed a row.
    public mutating func removedRow() {
        state = .removed(fresh: gap >= Self.pause)
    }
}
