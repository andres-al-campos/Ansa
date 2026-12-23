import AnsaCore
import AnsaSync
import SwiftUI

/// Frost over the whole screen, header included, and Search's list on it
/// from `top` down.
///
/// Light enough that the screen you are on still shows through as itself:
/// Search is a tool over it, not a place you went. The results sit on
/// their own cards, so they read the same whatever is under them. A tap
/// on bare frost closes Search; the list takes its own taps.
struct SearchLayer: View {
    let tree: Tree
    let fetchTrash: @MainActor (Int?) async throws -> TrashPage
    let query: String
    /// The place Search was opened from, nil over the trash.
    let from: NodeId?
    let top: CGFloat
    let interactive: Bool
    let shown: Bool
    let onOpen: (NodeId) -> Void
    let onFind: (NodeId) -> Void
    let onOpenTrash: () -> Void
    let onTapAway: () -> Void
    let onClose: () -> Void

    /// How far Search blurs the screen under it, and how much of the
    /// background it lays over that. Guesses, to be judged on the phone.
    static let frostBlur: CGFloat = 10
    private static let frostTint: Double = 0.45

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(Color(.systemBackground).opacity(Self.frostTint))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { if interactive { onClose() } }
            SearchPage(
                tree: tree, fetchTrash: fetchTrash, query: query, from: from,
                onOpen: { if interactive { onOpen($0) } },
                onFind: { if interactive { onFind($0) } },
                onOpenTrash: { if interactive { onOpenTrash() } },
                onTapAway: { if interactive { onTapAway() } },
                onTapBare: { if interactive { onClose() } })
            // A margin rather than padding: the first row starts under the
            // header, so at rest you see where you are, but scrolled the
            // results take the screen up to its edge. Padding left a band of
            // blurred header over them that said nothing.
            .contentMargins(.top, top, for: .scrollContent)
        }
        .opacity(shown ? 1 : 0)
        .allowsHitTesting(shown)
    }
}
