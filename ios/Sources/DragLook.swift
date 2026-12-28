/// What a drag draws: the lit group, the greyed old place, and the card.
/// `src/index.css` draws the same three for the web (`.drop-wash`, `.lifted`,
/// `.drag-ghost`).

import AnsaCore
import SwiftUI

/// How one row looks while something is being dragged.
struct DragLook: Equatable {
    /// A row's place in a run of rows drawn as one shape.
    struct Run: Equatable {
        let first: Bool
        let last: Bool
    }
    /// In the group the drop would join.
    var lit: Run?
    /// Part of what is being moved.
    var lifted: Run?
    /// Letting go now would put it back.
    var back = false
}

/// The colour behind a row during a drag. Each row paints its own slice, so a
/// group lights whole however much of it is scrolled away.
struct DragGround: View {
    let look: DragLook

    var body: some View {
        ZStack {
            if let lit = look.lit {
                slice(lit, radius: 8) { shape in
                    shape.fill(DropPalette.group)
                        .overlay(shape.strokeBorder(DropPalette.groupEdge, lineWidth: 1))
                }
                .padding(.horizontal, 5)
                .transition(.opacity)
            }
            if let lifted = look.lifted {
                slice(lifted, radius: 6) { shape in
                    shape.fill(
                        look.lit != nil ? DropPalette.liftedLit
                            : look.back ? DropPalette.liftedBack : DropPalette.lifted)
                }
                .padding(.horizontal, 8)
                .padding(.top, lifted.first ? 2 : 0)
                .padding(.bottom, lifted.last ? 2 : 0)
            }
        }
        // As quick as a hover. Keyed to what comes and goes, not to a run's
        // ends, so nothing is seen to slide between groups.
        .animation(.easeOut(duration: 0.09), value: look.lit != nil)
        .animation(.easeOut(duration: 0.09), value: look.back)
    }

    /// One row's slice of a rounded box: drawn taller than the row on the sides
    /// where the run goes on, and cut to the row.
    private func slice(
        _ run: DragLook.Run, radius: CGFloat,
        @ViewBuilder _ draw: (RoundedRectangle) -> some View
    ) -> some View {
        draw(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .padding(.top, run.first ? 0 : -2 * radius)
            .padding(.bottom, run.last ? 0 : -2 * radius)
            .clipShape(Rectangle())
    }
}

/// The task in the air. Rides beside the finger and level with it, where the
/// finger doesn't cover it and it doesn't cover the insertion line's dot.
struct DragCard: View {
    let drag: ReorderDrag
    let text: String
    @State private var size: CGSize = .zero

    /// From the finger to the card: past the fingertip, and past the dot, which
    /// can be up to one indent to the finger's right.
    private static let gap: CGFloat = OutlineRow.indent + 14
    private static let margin: CGFloat = 12

    var body: some View {
        let x = drag.point.x - drag.origin.x
        let y = drag.point.y - drag.origin.y
        let wanted = x + Self.gap
        let left = max(Self.margin, min(wanted, drag.bounds.width - size.width - Self.margin))
        // Near the right edge there is no room beside the finger, so the card
        // rises above it as the edge pushes it back.
        let lift = min(46, (wanted - left) * 2)
        HStack(spacing: 10) {
            Circle().fill(.primary).frame(width: 6, height: 6)
            Text(text.isEmpty ? "Untitled" : text).lineLimit(1)
        }
        .padding(.horizontal, Space.block)
        .padding(.vertical, Space.row)
        .background(
            RoundedRectangle(cornerRadius: 8).fill(Color(.secondarySystemBackground))
                .shadow(color: .black.opacity(0.3), radius: 8, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(.separator), lineWidth: 1))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .frame(maxWidth: 220, alignment: .leading)
        .offset(x: left, y: y - size.height / 2 - lift)
        .opacity(size == .zero ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
