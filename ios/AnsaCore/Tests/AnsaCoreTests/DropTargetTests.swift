/// Ported from `src/dropTarget.test.ts`, case for case, plus the op mapping
/// that has no TypeScript counterpart — on the web the component turns a drop
/// into an op inline, while here `dropOp` owns it.
///
/// Same reasoning as the other ported suites: the band arithmetic and the
/// gap-depth clamping are what a drag gets subtly wrong, and a phone that
/// resolves a drop differently from the browser writes an op the server applies
/// somewhere else.

import Testing
@testable import AnsaCore

/// Three rows, 32pt tall, stacked from y=0. `a` is a parent of `b`.
private func dropFixture() -> Tree {
    [
        Node(id: "a", parentId: nil, text: "a", done: false, order: 0,
             collapsed: false, createdAt: 0),
        Node(id: "b", parentId: "a", text: "b", done: false, order: 1,
             collapsed: false, createdAt: 0),
        Node(id: "c", parentId: nil, text: "c", done: false, order: 2,
             collapsed: false, createdAt: 0),
    ]
}

private let visible: [TreeOps.HitRow] = [
    .init(id: "a", depth: 0),
    .init(id: "b", depth: 1),
    .init(id: "c", depth: 0),
]

private let boxes = TreeOps.rowBoxes(visible, rowHeight: 32)

private func at(_ lane: Int, _ y: Double, _ dragging: NodeId = "c") -> TreeOps.DropTarget? {
    TreeOps.dropTargetAt(
        lane: lane, y: y, dragging: dragging, tree: dropFixture(), visible: visible, boxes: boxes)
}

private func look(_ lane: Int, _ y: Double, _ dragging: NodeId = "c") -> TreeOps.DropLook? {
    TreeOps.dropLook(at(lane, y, dragging), dragging: dragging, tree: dropFixture(), visible: visible)
}

@Suite("The drag hit-test")
struct DropTargetTests {

    @Test("the middle of a row nests into it")
    func middleNests() {
        // Row `a` spans 0–32, so its centre is 16.
        #expect(at(1, 16)?.mode == .into)
        #expect(at(1, 16)?.id == "a")
    }

    @Test("the top and bottom of a row are insertion gaps, not nests")
    func edgesAreGaps() {
        // Above the middle band of `b` (32–64): the gap between `a` and `b`.
        #expect(at(1, 34)?.mode == .after)
        // Below it: the gap between `b` and `c`.
        #expect(at(1, 62)?.mode == .after)
    }

    @Test("nesting owns the middle half of a row")
    func bandsSplitAtQuarters() {
        // Pins `nestBand`, which the other tests probe well inside of and so
        // would not notice moving. The split is what makes the three outcomes
        // equally likely: a gap band is a quarter of the row above plus a
        // quarter of the row below, which is the same half-row of travel that
        // nesting gets in the middle. A `nestBand` above a third inverts that
        // and leaves nesting the narrowest of the three.
        //
        // Row `b` spans 32–64, so its quarters fall at 40 and 56.
        #expect(at(1, 38)?.mode == .after)  // top quarter: the gap above
        #expect(at(1, 42)?.mode == .into)  // just inside the middle
        #expect(at(1, 48)?.mode == .into)  // dead centre
        #expect(at(1, 54)?.mode == .into)  // still the middle
        #expect(at(1, 58)?.mode == .after)  // bottom quarter: the gap below
    }

    @Test("the dragged row's own slot offers to put it back")
    func ownSlotReturns() {
        // Releasing on the slim slot the lifted row still holds is a no-op
        // return, never a move — the one target that must not be confused
        // with a real drop.
        #expect(at(1, 80, "c") == TreeOps.DropTarget(id: "c", mode: .return))
    }

    @Test("a row is never nested into its own descendant")
    func noCycles() {
        // The children stay on screen and travel with the row, so hovering one
        // means putting the row back, never a cycle.
        #expect(at(1, 48, "a") == TreeOps.DropTarget(id: "a", mode: .return))
    }

    @Test("one gap draws one line, whichever row the finger is on")
    func oneLinePerGap() {
        #expect(at(0, 30)?.line == at(0, 34)?.line)
        #expect(at(1, 16)?.line == .init(id: "a", above: false, depth: 1))
        #expect(at(1, 2)?.line?.above == true)
    }

    @Test("the box holds the new siblings, and one task gets the ring")
    func boxAndRing() {
        let a = TreeOps.DropLook(rows: 0...1, depth: 0, parent: "a", leaf: false)
        #expect(look(1, 16) == a)  // into a
        #expect(look(1, 62) == a)  // beside b
        #expect(look(0, 62) == .init(rows: 0...2, depth: nil, parent: nil, leaf: false))
        #expect(look(1, 80) == nil)  // put back
    }

    @Test("over a childless task the box stays on the group around it")
    func leafKeepsTheBox() {
        #expect(look(1, 48) == .init(rows: 0...1, depth: 0, parent: "b", leaf: true))
    }

    @Test("the ring and the line are where the drop lands")
    func drawnWhereItLands() {
        for dragging in ["b", "c"] {
            for lane in 0...2 {
                for y in stride(from: 1.0, to: 130, by: 2) {
                    guard let target = at(lane, y, dragging), let look = look(lane, y, dragging),
                          let line = target.line,
                          let op = TreeOps.dropOp(dropFixture(), dragging, target, scope: nil)
                    else { continue }
                    let next = TreeOps.applyOp(dropFixture(), op).tree
                    #expect(TreeOps.byId(next, dragging)?.parentId == look.parent)
                    var order: [NodeId] = []
                    func walk(_ p: NodeId?) {
                        for n in TreeOps.childrenOf(next, p) { order.append(n.id); walk(n.id) }
                    }
                    walk(nil)
                    let cut = visible.firstIndex { $0.id == line.id }! + (line.above ? 0 : 1)
                    let before = visible.prefix(cut).filter { $0.id != dragging }
                    #expect(order.firstIndex(of: dragging) == before.count)
                }
            }
        }
    }

    @Test("the lane picks the level in a gap")
    func lanePicksDepth() {
        // Below `b`: 0 outdents to the root list, 1 is beside `b`, and deeper
        // goes inside it, exactly as a drop onto its row does.
        #expect(at(0, 62)?.depth == 0)
        #expect(at(1, 62)?.depth == 1)
        #expect(at(2, 62) == at(1, 48))
        #expect(at(2, 62)?.mode == .into)
    }

    @Test("under a folded task the gap is never inside it")
    func foldedGapIsBeside() {
        var shut = dropFixture()
        shut[0].collapsed = true
        let rows = visible.filter { $0.id != "b" }
        let target = TreeOps.dropTargetAt(
            lane: 9, y: 30, dragging: "c", tree: shut, visible: rows,
            boxes: TreeOps.rowBoxes(rows, rowHeight: 32))
        #expect(target?.mode == .after)
        #expect(target?.depth == 0)
    }

    @Test("under an open task the gap is its first child, whatever the lane")
    func openTaskTakesFirstChild() {
        for lane in [0, 1, 9] { #expect(at(lane, 34)?.depth == 1) }
    }

    @Test("the dragged row's edges are the gaps either side of it")
    func liftedEdgesAreGaps() {
        for lane in 0...2 {
            #expect(at(lane, 34, "b") == at(lane, 30, "b"))
            #expect(at(lane, 62, "b") == at(lane, 66, "b"))
            #expect(at(lane, 48, "b")?.mode == .return)
        }
    }

    @Test("a parent whose only child is the row in flight counts as childless")
    func liftedChildDoesNotCount() {
        #expect(at(0, 30, "b")?.depth == 0)
        #expect(at(1, 30, "b") == at(0, 16, "b"))
    }

    @Test("the space under the last row is the end of the list, whatever the lane")
    func pastTheEndIsTheEnd() {
        for lane in [0, 1, 9] {
            #expect(at(lane, 500, "b")?.depth == 0)
            #expect(at(lane, 500, "b")?.line == .init(id: "c", above: false, depth: 0))
        }
        // Above the list, or with the last row out of sight, is still nothing.
        #expect(at(1, -5) == nil)
        #expect(
            TreeOps.dropTargetAt(
                lane: 0, y: 80, dragging: "a", tree: dropFixture(), visible: visible,
                boxes: Array(boxes.prefix(2))) == nil)
    }
}

@Suite("A resolved drop becomes an op")
struct DropOpTests {
    private let tree = dropFixture()

    @Test("returning the row where it started writes nothing")
    func returnIsNoOp() {
        let target = TreeOps.DropTarget(id: "c", mode: .return)
        #expect(TreeOps.dropOp(tree, "c", target, scope: nil) == nil)
    }

    @Test("nesting into a row makes it that row's first child")
    func intoBecomesMoveNode() {
        let target = TreeOps.DropTarget(id: "a", mode: .into)
        #expect(
            TreeOps.dropOp(tree, "c", target, scope: nil)
                == .moveNode(id: "c", parentId: "a", index: 0))
    }

    @Test("a gap carries its chosen depth to the server")
    func gapBecomesInsertAtDepth() {
        // The depth the finger picked is what makes the drop unambiguous, so
        // it has to travel — the server cannot re-derive it from the anchor.
        let target = TreeOps.DropTarget(id: "b", mode: .after, depth: 2)
        #expect(
            TreeOps.dropOp(tree, "c", target, scope: nil)
                == .insertAtDepth(
                    id: "c", anchorId: "b", depth: 2, side: .after, scope: nil))
    }

    @Test("a gap before a row keeps the before side")
    func beforeKeepsItsSide() {
        let target = TreeOps.DropTarget(id: "a", mode: .before, depth: 0)
        #expect(
            TreeOps.dropOp(tree, "c", target, scope: nil)
                == .insertAtDepth(
                    id: "c", anchorId: "a", depth: 0, side: .before, scope: nil))
    }

    @Test("the scope travels with the op")
    func scopeIsCarried() {
        // Depth is scope-relative, so a drop resolved inside a zoomed project
        // means something different at the root. Sending the scope is what
        // keeps the server's reading the same as the phone's.
        let target = TreeOps.DropTarget(id: "b", mode: .after, depth: 1)
        #expect(
            TreeOps.dropOp(tree, "c", target, scope: "a")
                == .insertAtDepth(
                    id: "c", anchorId: "b", depth: 1, side: .after, scope: "a"))
    }
}
