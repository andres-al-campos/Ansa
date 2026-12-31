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

/// The colour behind a row during a drag: a childless target's light, and the
/// greyed old place. The box around the group is `DragBox`.
struct DragGround: View {
    let look: DragLook
    let depth: Int

    var body: some View {
        if look.live { lights.transition(.identity) }
    }

    private var lights: some View {
        ZStack {
            if look.isLeaf { row(DropPalette.leaf).modifier(Light()) }
            if look.lifted {
                row(look.box != nil ? DropPalette.liftedLit
                    : look.back ? DropPalette.liftedBack : DropPalette.lifted)
            }
        }
        .animation(DropPalette.light(look.box != nil), value: look)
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

/// The box around the group the drop would join: one shape behind every row, so
/// it grows as a held-over task opens and its outline is never in pieces.
struct DragBox: View {
    let drag: ReorderDrag
    /// The boxed rows, top to bottom, and how the first one sees the box.
    let rows: [NodeId]
    let box: DragLook.Box?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let box, let edges {
                DragBoxShape(
                    top: edges.lowerBound, bottom: edges.upperBound,
                    follows: rows.first.map { drag.frames[$0] != nil } ?? false, guide: box.guide)
                    .modifier(Light())
                    .id(box.id)
            }
        }
        .animation(DropPalette.light(box != nil), value: box?.id)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where the group starts and ends in the list. Only rows near the screen are
    /// measured, so an end that's scrolled away runs past the list's own edge. A
    /// row that has only just opened isn't measured yet either; the box waits for it.
    private var edges: ClosedRange<CGFloat>? {
        let seen = rows.compactMap { id in drag.frames[id].map { (id, $0) } }
        guard let first = seen.first, let last = seen.last else { return nil }
        let past: CGFloat = 200
        let top = first.0 == rows.first ? first.1.minY : drag.bounds.minY - past
        let atEdge = last.1.maxY + last.1.height > drag.bounds.maxY
        let bottom = last.0 != rows.last && atEdge ? drag.bounds.maxY + past : last.1.maxY
        return (top - drag.origin.y)...(max(top, bottom) - drag.origin.y)
    }
}

/// Follows its rows: with them when they scroll, and at their pace when rows open
/// or fold inside it.
private struct DragBoxShape: View {
    let top: CGFloat
    let bottom: CGFloat
    /// Its first row is on screen, so a new height means rows opened or folded.
    /// Otherwise the list is scrolling under a top that's out of sight.
    let follows: Bool
    let guide: Int?
    @State private var height: CGFloat?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        shape.fill(DropPalette.group)
            .overlay(shape.strokeBorder(DropPalette.groupEdge, lineWidth: 1))
            .frame(height: height ?? bottom - top)
            .padding(.leading, guide.map(OutlineRow.guideX) ?? 5)
            .padding(.trailing, 5)
            .offset(y: top)
            .onAppear { height = bottom - top }
            .onChange(of: bottom - top) { _, new in
                withAnimation(follows ? OutlineRow.foldMotion : nil) { height = new }
            }
    }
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
