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

    /// Open over the current screen, empty.
    /// - Parameter anchor: where the list under Search is looking.
    func open(returningTo anchor: ScrollAnchor?) {
        returnAnchor = anchor
        trashOverSearch = nil
        query = ""
        if isOpen {
            // Caught mid-shrink: grow back from wherever it got to.
            withAnimation(Self.searchMotion) { spot = .up }
        } else {
            // The field arrives tucked and grows itself, on appearing.
            spot = .tucked
            isOpen = true
        }
    }

    /// The field shrinks back into its circle, then Search goes.
    func shrinkAway() {
        withAnimation(Self.searchMotion) {
            spot = .tucked
        } completion: {
            // Unless it was opened again while shrinking.
            guard self.spot == .tucked, self.isOpen else { return }
            self.isOpen = false
        }
    }

    /// The keyboard going down drops the field to Home's line, and coming
    /// back up lifts it. Not while tucked: that is the grow and the shrink,
    /// which move it themselves.
    func keysMoved(up: Bool) {
        guard isOpen, !leaving, spot != .tucked else { return }
        spot = up ? .up : .low
    }

    /// The trash, from Search's trash line, remembering what was typed.
    func handOverToTrash() {
        trashOverSearch = query
        isOpen = false
    }

    /// Back from the trash, when Search is what opened it.
    func comeBackFromTrash() {
        guard let search = trashOverSearch else { return }
        trashOverSearch = nil
        comeBack(to: search, returningTo: returnAnchor)
    }

    /// Back to Search as it was left, keyboard down: you came back to look at
    /// the list, not to type.
    func comeBack(to search: String, returningTo anchor: ScrollAnchor?) {
        query = search
        returnAnchor = anchor
        spot = .low
        isOpen = true
    }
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
