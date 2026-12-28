/// Where a dragged row would land, given where the finger is.
///
/// The Swift half of `src/dropTarget.ts`. Split out of the view for the same
/// reason it is split out of the component on the web: this is a question, not
/// a step. Tree, visible rows, and a touch point in; a drop target out; nothing
/// mutated. The depth arithmetic is the part of dragging that is easy to get
/// subtly wrong and hard to see going wrong, so it wants tests of its own.
///
/// Boxes are passed in, measured, exactly as `RowHit` carries measured rects on
/// the web — a row whose text wraps is taller than one that does not, and the
/// band arithmetic splits each row into three, so a wrong height puts the
/// `into` band somewhere other than the middle of the row. `rowBoxes` derives
/// them from a uniform height for callers that have one, but the view measures
/// instead and builds `RowBox` values directly.

import Foundation

extension TreeOps {

    /// Where a dragged node lands relative to the row under the finger.
    ///
    /// `return` is the item's own place, or anything under it — release there to
    /// put it back untouched. `into` nests as the hovered row's first child. `before` and
    /// `after` insert in a gap, where `depth` is the level the finger picked
    /// via its X, so one gap can mean "sibling of the row above", "child of
    /// it", or any shallower ancestor level.
    public enum DropMode: String, Sendable { case before, after, into, `return` }

    /// A resolved drop: which row it anchors to, on which side, and how deep.
    public struct DropTarget: Equatable, Sendable {
        public let id: NodeId
        public let mode: DropMode
        /// For `before`/`after`: the chosen indent level. Nil for the others.
        public let depth: Int?
        /// Where to draw the insertion line: a visible row's edge, at the level
        /// the row would land. Not always `id`'s edge, since the dragged row
        /// stays in the list and can sit between the two. Nil when the landing
        /// place is folded away.
        public let line: DropLine?

        public init(id: NodeId, mode: DropMode, depth: Int? = nil, line: DropLine? = nil) {
            self.id = id
            self.mode = mode
            self.depth = depth
            self.line = line
        }
    }

    /// The insertion line: under a row, or above the first one.
    public struct DropLine: Equatable, Sendable {
        public let id: NodeId
        public let above: Bool
        public let depth: Int

        public init(id: NodeId, above: Bool, depth: Int) {
            self.id = id
            self.above = above
            self.depth = depth
        }
    }

    /// One row as drawn, in visual order — only what the hit-test needs.
    public struct HitRow: Equatable, Sendable {
        public let id: NodeId
        public let depth: Int

        public init(id: NodeId, depth: Int) {
            self.id = id
            self.depth = depth
        }
    }

    /// One row's box in the list's coordinate space.
    public struct RowBox: Equatable, Sendable {
        public let id: NodeId
        public let top: Double
        public let height: Double

        public init(id: NodeId, top: Double, height: Double) {
            self.id = id
            self.top = top
            self.height = height
        }

        var bottom: Double { top + height }
    }

    /// The row boxes for a uniform-height list, in visual order.
    ///
    /// Convenience for the common case; a caller with wrapping rows should
    /// measure instead and build `RowBox` values directly.
    public static func rowBoxes(
        _ visible: [HitRow], rowHeight: Double, listTop: Double = 0
    ) -> [RowBox] {
        visible.enumerated().map { i, row in
            RowBox(id: row.id, top: listTop + Double(i) * rowHeight, height: rowHeight)
        }
    }

    /// Where a row's top band ends and its middle begins, as a fraction of the
    /// row's height. The bottom band mirrors it.
    ///
    /// Three bands: insert above, nest into, insert below. This is the only
    /// number that sets how wide each one is.
    ///
    /// A quarter, which makes the three outcomes equally likely rather than
    /// merely equally sized. A gap is a boundary between two rows, so its band
    /// is the bottom quarter of the row above plus the top quarter of the row
    /// below — half a row's worth of travel, the same as the nest band in the
    /// middle. Splitting a row into even thirds looks fair and is not: it gives
    /// each gap two thirds of a row while nesting keeps one.
    ///
    /// This was briefly 0.35, to widen the gaps. It did the opposite of what it
    /// was reaching for — above a third, so nesting came out the *narrowest* of
    /// the three at about 13pt, which is the wrong band to shrink. The web has
    /// been at a quarter throughout, as is every outliner that does this.
    static let nestBand = 0.25

    /// Resolve a touch point to a drop target: which row, and which of its three
    /// bands. The middle half nests into it, as its first child. The top and
    /// bottom quarters are the gaps above and below, where `lane` (see `laneAt`)
    /// picks the level, from inside the row above out to the top.
    ///
    /// Hovering the middle of the lifted row gives `return`, so releasing where
    /// you started changes nothing. Its edges are the gaps either side, so those
    /// are as tall as any other. Anything under it is `return` too, so a cycle
    /// cannot arise.
    ///
    /// The empty space under the last row is the end of the list, whatever the
    /// lane: it is far too big a target to ask for a level in.
    public static func dropTargetAt(
        lane: Int, y: Double, dragging: NodeId,
        tree: Tree, visible: [HitRow], boxes: [RowBox]
    ) -> DropTarget? {
        func lifted(_ id: NodeId) -> Bool { id == dragging || isAncestor(tree, dragging, id) }
        guard let box = boxes.first(where: { y >= $0.top && y <= $0.bottom }) else {
            guard let last = visible.last, let end = boxes.first(where: { $0.id == last.id }),
                  y > end.bottom else { return nil }
            guard let anchor = visible.last(where: { !lifted($0.id) }) else {
                return DropTarget(id: dragging, mode: .return)
            }
            return DropTarget(
                id: anchor.id, mode: .after, depth: 0,
                line: DropLine(id: last.id, above: false, depth: 0))
        }
        guard let at = visible.firstIndex(where: { $0.id == box.id }) else { return nil }

        let rel = box.height > 0 ? (y - box.top) / box.height : 0
        func folded(_ id: NodeId) -> Bool {
            byId(tree, id)?.collapsed == true && !childrenOf(tree, id).isEmpty
        }
        func into(_ row: HitRow) -> DropTarget {
            DropTarget(
                id: row.id, mode: .into,
                line: folded(row.id) ? nil : DropLine(id: row.id, above: false, depth: row.depth + 1))
        }
        let middle = rel >= nestBand && rel <= 1 - nestBand
        let back = DropTarget(id: dragging, mode: .return)
        if lifted(box.id), middle || box.id != dragging { return back }
        if middle { return into(visible[at]) }

        // A gap. The lifted row is still in `visible`; skip past it when naming
        // the rows either side, or its old level would wrongly bound the drop.
        let gap = rel < nestBand ? at : at + 1
        let below = visible[gap...].first { !lifted($0.id) }
        guard let above = visible[..<gap].last(where: { !lifted($0.id) }) else {
            guard let below else { return back }
            return DropTarget(
                id: below.id, mode: .before, depth: 0,
                line: DropLine(id: below.id, above: true, depth: 0))
        }
        let open = below.map { $0.depth > above.depth } ?? false
        // A lane right of a childless task, under it, is inside it, as its row
        // is. Not a folded one: the drop would vanish into rows not showing.
        if !open, lane > above.depth, !folded(above.id) { return into(above) }
        let depth = depthAtGap(lane: lane, aboveDepth: above.depth, aboveOpen: open)
        // The line goes where the row lands, which for a shallower level is past
        // the whole subtree this gap is in the middle of.
        var last = visible.firstIndex(of: above) ?? 0
        if !open { last = lastUnder(ancestorAt(last, depth, visible), visible) }
        return DropTarget(
            id: above.id, mode: .after, depth: depth,
            line: DropLine(id: visible[last].id, above: false, depth: depth))
    }

    /// The row at `depth` that the row at `i` is, or is under.
    private static func ancestorAt(_ i: Int, _ depth: Int, _ visible: [HitRow]) -> Int {
        var i = i
        while i > 0, visible[i].depth > depth { i -= 1 }
        return i
    }

    /// The last row showing under the row at `i`.
    private static func lastUnder(_ i: Int, _ visible: [HitRow]) -> Int {
        var last = i
        while last + 1 < visible.count, visible[last + 1].depth > visible[i].depth { last += 1 }
        return last
    }

    /// What a drop lights: a box around a group of rows, and one task's ring.
    public struct DropLook: Equatable, Sendable {
        /// The boxed rows, as indexes into `visible`.
        public let rows: ClosedRange<Int>
        /// The level of the task the box starts at; nil for the whole list.
        public let depth: Int?
        /// The task the drop goes under; nil for the project itself.
        public let parent: NodeId?
        /// That task is childless, so its own row lights inside the box.
        public let leaf: Bool
    }

    /// The box holds the new siblings: the task the drop goes under and
    /// everything showing under that. A childless task has no siblings to show,
    /// so over one the box stays on the group around it, and dragging down a
    /// list of them moves only the row's own light. Nil when the drop changes
    /// nothing. `dropLook` in `src/dropTarget.ts`.
    public static func dropLook(
        _ target: DropTarget?, dragging: NodeId?, tree: Tree, visible: [HitRow]
    ) -> DropLook? {
        guard let target, target.mode != .return,
              let at = visible.firstIndex(where: { $0.id == target.id }) else { return nil }
        let into = target.mode == .into
        let leaf = into && !childrenOf(tree, target.id).contains { $0.id != dragging }
        let depth = into && !leaf
            ? visible[at].depth
            : (into ? visible[at].depth : target.depth ?? 0) - 1
        guard depth >= 0 else {
            return DropLook(
                rows: 0...(visible.count - 1), depth: nil, parent: leaf ? target.id : nil, leaf: leaf)
        }
        let first = ancestorAt(at, depth, visible)
        return DropLook(
            rows: first...lastUnder(first, visible), depth: depth,
            parent: leaf ? target.id : visible[first].id, leaf: leaf)
    }

    /// The op a resolved drop should send, or nil when the drop changes nothing.
    ///
    /// Lives here beside `dropTargetAt` for the reason `indentOp` lives beside
    /// `indent`: the wire carries `moveNode` and `insertAtDepth`, and a copy of
    /// this mapping in a view is exactly how the two would drift apart.
    public static func dropOp(
        _ tree: Tree, _ dragging: NodeId, _ target: DropTarget, scope: NodeId?
    ) -> Op? {
        switch target.mode {
        case .return:
            return nil
        case .into:
            return .moveNode(id: dragging, parentId: target.id, index: 0)
        case .before, .after:
            guard let depth = target.depth else { return nil }
            let side: DropSide = target.mode == .before ? .before : .after
            return .insertAtDepth(
                id: dragging, anchorId: target.id, depth: depth, side: side, scope: scope)
        }
    }
}
