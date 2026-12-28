/**
 * The drag hit-test, checked directly.
 *
 * This logic used to live inside the component, reading three refs and the DOM,
 * so the only way at it was to render the app and synthesise pointer events —
 * which is why the band arithmetic and the gap-depth clamping had no tests of
 * their own. Now that it takes its inputs as arguments, the cases that actually
 * bite can be stated as data.
 */

import { expect, test } from 'vitest'
import { dropLook, dropTargetAt, type HitRow, type RowHit } from './dropTarget'
import { childrenOf, insertAtDepth, moveNode, type Tree } from '@shared/tree'

// Three rows, 32px tall, stacked from y=0. `a` is a parent of `b`.
const tree: Tree = [
  { id: 'a', parentId: null, text: 'a', done: false, order: 0, collapsed: false, createdAt: 0 },
  { id: 'b', parentId: 'a', text: 'b', done: false, order: 1, collapsed: false, createdAt: 0 },
  { id: 'c', parentId: null, text: 'c', done: false, order: 2, collapsed: false, createdAt: 0 },
]

const visible: HitRow[] = [
  { id: 'a', depth: 0 },
  { id: 'b', depth: 1 },
  { id: 'c', depth: 0 },
]

const hits: RowHit[] = [
  { id: 'a', top: 0, bottom: 32, left: 0, height: 32 },
  { id: 'b', top: 32, bottom: 64, left: 0, height: 32 },
  { id: 'c', top: 64, bottom: 96, left: 0, height: 32 },
]

const at = (lane: number, y: number, dragging = 'c') =>
  dropTargetAt(lane, y, dragging, tree, visible, hits)

test('the middle half of a row nests into it', () => {
  // 0.25–0.75 of the row's height is the 'into' band. Row `a` spans 0–32, so
  // its middle is 8–24.
  expect(at(1, 16)?.mode).toBe('into')
  expect(at(1, 16)?.id).toBe('a')
})

test('the top and bottom quarters are insertion gaps, not nests', () => {
  // Above the middle band of `b` (32–64): the gap between `a` and `b`.
  expect(at(1, 34)?.mode).toBe('after')
  // Below it: the gap between `b` and `c`.
  expect(at(1, 62)?.mode).toBe('after')
})

test("the dragged row's own slot offers to put it back", () => {
  // Dropping on the slim slot the lifted row still holds is a no-op return,
  // never a move — the one target that must not be confused with a real drop.
  expect(at(1, 80, 'c')).toEqual({ id: 'c', mode: 'return' })
})

test('a row is never nested into its own descendant', () => {
  // The children stay on screen and travel with the row, so hovering one means
  // putting the row back, never a cycle.
  expect(at(1, 48, 'a')).toEqual({ id: 'a', mode: 'return' })
})

test('the lane picks the level in a gap', () => {
  // Below `b` (depth 1): lane 0 outdents to the root list, 1 is beside `b`, and
  // deeper goes inside it, exactly as a drop onto its row does.
  expect(at(0, 62)?.depth).toBe(0)
  expect(at(1, 62)?.depth).toBe(1)
  expect(at(2, 62)).toEqual(at(1, 48))
  expect(at(2, 62)).toMatchObject({ id: 'b', mode: 'into' })
})

test('under an open task the gap is its first child, whatever the lane', () => {
  for (const lane of [0, 1, 9]) expect(at(lane, 34)?.depth).toBe(1)
})

test("the dragged row's edges are the gaps either side of it", () => {
  for (const lane of [0, 1, 2]) {
    expect(at(lane, 34, 'b')).toEqual(at(lane, 30, 'b'))
    expect(at(lane, 62, 'b')).toEqual(at(lane, 66, 'b'))
    expect(at(lane, 48, 'b')?.mode).toBe('return')
  }
})

test('the space under the last row is the end of the list, whatever the lane', () => {
  for (const lane of [0, 1, 9])
    expect(at(lane, 500, 'b')).toMatchObject({ mode: 'after', depth: 0, line: { id: 'c', side: 'after' } })
  // Above the list, or with the last row scrolled out of sight, is still nothing.
  expect(at(1, -5)).toBeNull()
  expect(dropTargetAt(0, 80, 'a', tree, visible, hits.slice(0, 2))).toBeNull()
})

const look = (lane: number, y: number, dragging = 'c') =>
  dropLook(at(lane, y, dragging), dragging, tree, visible)

test('the box holds the new siblings, and one task gets the ring', () => {
  expect(look(1, 16)).toEqual({ first: 0, last: 1, depth: 0, parent: 'a', leaf: false }) // into a
  expect(look(1, 62)).toEqual({ first: 0, last: 1, depth: 0, parent: 'a', leaf: false }) // beside b
  expect(look(0, 62)).toEqual({ first: 0, last: 2, depth: null, parent: null, leaf: false }) // top level
  expect(look(1, 80)).toBeNull() // put back
})

test('over a childless task the box stays on the group around it', () => {
  expect(look(1, 48)).toEqual({ first: 0, last: 1, depth: 0, parent: 'b', leaf: true })
})

test('the ring and the line are where the drop lands', () => {
  for (const dragging of ['b', 'c'])
    for (const lane of [0, 1, 2])
      for (let y = 1; y < 130; y += 2) {
        const target = at(lane, y, dragging)
        const lit = dropLook(target, dragging, tree, visible)
        if (!target || !lit) continue
        const next =
          target.mode === 'into'
            ? moveNode(tree, dragging, target.id, 0)
            : insertAtDepth(tree, dragging, target.id, target.depth!, target.mode as 'before' | 'after', null)
        expect(next.find((n) => n.id === dragging)?.parentId ?? null).toBe(lit.parent)
        // Everything drawn above the line, less the row itself, is above it after.
        const order: string[] = []
        const walk = (p: string | null) => childrenOf(next, p).forEach((n) => (order.push(n.id), walk(n.id)))
        walk(null)
        const line = target.line!
        const cut = visible.findIndex((v) => v.id === line.id) + (line.side === 'after' ? 1 : 0)
        const before = visible.slice(0, cut).filter((v) => v.id !== dragging)
        expect(order.indexOf(dragging)).toBe(before.length)
      }
})

test('under a folded task the gap is never inside it', () => {
  const shut = tree.map((n) => (n.id === 'a' ? { ...n, collapsed: true } : n))
  const rows = visible.filter((v) => v.id !== 'b')
  const boxes = rows.map((r, i) => ({ id: r.id, top: i * 32, bottom: i * 32 + 32, left: 0, height: 32 }))
  expect(dropTargetAt(9, 30, 'c', shut, rows, boxes)).toMatchObject({ id: 'a', mode: 'after', depth: 0 })
})
