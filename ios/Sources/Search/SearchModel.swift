import AnsaCore
import SwiftUI

/// What Search remembers while it is up, and across the screens it hands over to.
///
/// Focus is not here: `@FocusState` only works declared on a View.
@MainActor
@Observable
final class SearchModel {
    /// Whether Search is the screen showing. A third axis for the trash's
    /// reason: `scope` stays the place Search was opened from, which is where
    /// closing it returns and what Recently visited leaves out.
    var isOpen = false
    /// What is typed in Search's field.
    var query = ""
    /// Where Search's field is. Separate from focus because the grow starts
    /// before the field can take it, and the shrink runs after it has let go.
    var spot: SearchSpot = .tucked
    /// The page's top in the slab, where Search's list starts.
    var top: CGFloat = 0
    /// Search is closing onto a page that has just replaced the one under it:
    /// the new page's field shrinks when it appears.
    var leaving = false
    /// Where the list under Search was looking, for Back from a result.
    var returnAnchor: ScrollAnchor?
    /// The query, when the trash was opened from Search's trash line, so Back
    /// from the trash returns to Search rather than past it.
    var trashOverSearch: String?

    /// Every move of the field: the grow, the shrink, and rising and falling
    /// with the keys. One curve, so going down matches coming up.
    static let searchMotion = Animation.timingCurve(0.25, 0.9, 0.3, 1, duration: searchGrow)
    static let searchGrow: TimeInterval = 0.35
}

/// Where Search's field sits.
enum SearchSpot {
    /// Exactly Search's circle: where it grows from and shrinks back into.
    case tucked
    /// Full width on the keys.
    case up
    /// Keyboard down, beside Home on its line.
    case low
}
