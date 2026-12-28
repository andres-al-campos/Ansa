/// What a drag draws: the lit group, the greyed old place, and the card.
/// `src/index.css` draws the same three for the web (`.drop-wash`, `.lifted`,
/// `.drag-ghost`).

import AnsaCore
import SwiftUI

/// How one row looks while something is being dragged.
struct DragLook: Equatable {
    /// Whether a drag is on. Off, every light is gone at once: the rows have just
    /// moved, and a box fading out would be fading over the wrong ones.
    var live = false
    /// A row's place in the box around the group the drop would join.
    struct Box: Equatable {
        /// Which group it's around, so moving to another fades between two.
        let id: NodeId?
        let first: Bool
        let last: Bool
        /// The level of the guide its left edge runs down; nil at the top level.
        let guide: Int?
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

    var body: some View {
        if look.live { lights.transition(.identity) }
    }

    private var lights: some View {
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
                    .padding(.leading, box.guide.map(OutlineRow.guideX) ?? 5)
                    .padding(.trailing, 5)
                    .modifier(Light())
                    .id(box.id)
            }
            if look.isLeaf { row(DropPalette.leaf).modifier(Light()) }
            if look.lifted {
                row(look.box != nil ? DropPalette.liftedLit
                    : look.back ? DropPalette.liftedBack : DropPalette.lifted)
            }
        }
        .animation(DropPalette.light(look.box != nil), value: look)
    }

    /// Fades in when it appears and out when it goes. The way in is done by hand:
    /// a List draws an insertion into a row's background with no transition.
    private struct Light: ViewModifier {
        @State private var on = false

        func body(content: Content) -> some View {
            content
                .opacity(on ? 1 : 0)
                .onAppear { withAnimation(DropPalette.lightIn) { on = true } }
                .transition(.asymmetric(
                    insertion: .identity, removal: .opacity.animation(DropPalette.lightOut)))
        }
    }

    /// One row's own light, from the guide it hangs from.
    private func row(_ fill: Color) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(fill)
            .padding(.vertical, 2)
            .padding(.leading, depth == 0 ? 8 : OutlineRow.guideX(depth - 1))
            .padding(.trailing, 8)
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
