/// What a drag draws: the lit group, the greyed old place, and the card.
/// `src/index.css` draws the same three for the web (`.drop-wash`, `.lifted`,
/// `.drag-ghost`).

import AnsaCore
import SwiftUI

/// How one row looks while something is being dragged.
struct DragLook: Equatable {
    /// A row's place in the box around the group the drop would join.
    struct Box: Equatable {
        let first: Bool
        let last: Bool
        /// The box's left edge: just outside its parent's bullet.
        let left: CGFloat
    }
    var box: Box?
    /// The task the drop goes under. It wears the app icon's gold ring.
    var isParent = false
    /// That task is childless, so its own row lights inside the box.
    var isLeaf = false
    /// The task being moved, greyed where it was.
    var lifted = false
    /// Letting go now would put it back.
    var back = false
}

/// The colour behind a row during a drag. Each row paints its own slice, so a
/// group lights whole however much of it is scrolled away.
struct DragGround: View {
    let look: DragLook
    let depth: Int

    /// A row's own light runs from the guide it hangs from.
    private var rowLeft: CGFloat {
        depth == 0 ? 8 : OutlineRow.guideX0 + CGFloat(depth - 1) * OutlineRow.indent + 0.75
    }

    var body: some View {
        ZStack {
            if let box = look.box {
                let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                shape.fill(DropPalette.group)
                    .overlay(shape.strokeBorder(DropPalette.groupEdge, lineWidth: 1))
                    // Drawn taller than the row on the sides where the box goes
                    // on, and cut to the row.
                    .padding(.top, box.first ? 0 : -16)
                    .padding(.bottom, box.last ? 0 : -16)
                    .clipShape(Rectangle())
                    .padding(.leading, box.left)
                    .padding(.trailing, 5)
            }
            if let fill {
                let left: CGFloat = depth == 0 ? 6 : 0
                UnevenRoundedRectangle(
                    topLeadingRadius: left, bottomLeadingRadius: left,
                    bottomTrailingRadius: 6, topTrailingRadius: 6, style: .continuous)
                    .fill(fill)
                    .padding(.vertical, 2)
                    .padding(.leading, rowLeft)
                    .padding(.trailing, 8)
            }
        }
    }

    private var fill: Color? {
        if look.lifted {
            return look.box != nil ? DropPalette.liftedLit
                : look.back ? DropPalette.liftedBack : DropPalette.lifted
        }
        return look.isLeaf ? DropPalette.leaf : nil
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
