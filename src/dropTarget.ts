/**
 * Where a dragged row would land, given where the pointer is.
 *
 * Split out of the component because it is a question, not a step: tree +
 * visible rows + pointer in, a drop target out, nothing mutated. That makes it
 * checkable on its own, which matters here — the depth arithmetic below is the
 * part of dragging that is easy to get subtly wrong and hard to see going wrong.
 */

import { byId, childrenOf, depthAtGap, isAncestor, type NodeId, type Tree } from '@shared/tree'

/**
 * Where a dragged node would land relative to the row under the pointer.
 * 'return' is the item's own place, or anything under it: drop there to put it
 * back untouched.
 * 'into' nests as the hovered row's first child. 'before'/'after' insert in a
 * gap; there `depth` is the level the pointer picked (via its X), so the same
 * gap can mean "sibling of the row above", "child of it", or any shallower
 * ancestor level — the insertion line's indent shows which.
 */
export type DropMode = 'before' | 'after' | 'into' | 'return'

export interface DropTarget {
  id: NodeId
  mode: DropMode
  /** For 'before'/'after': the chosen indent level to insert at. */
  depth?: number
  /**
   * Where to draw the insertion line: an edge of the row under the pointer, at
   * the level the row would land. Not always an edge of `id`, since the dragged
   * row stays in the list and can sit between the two. Absent when the landing
   * place is folded away.
   */
  line?: { id: NodeId; side: 'before' | 'after'; depth: number }
}

/** The rows as drawn, in visual order — only what the hit-test needs of them. */
export interface HitRow {
  id: NodeId
  depth: number
}

/** One candidate row: its id and the box it occupies on screen. */
export interface RowHit {
  id: NodeId
  top: number
  bottom: number
  left: number
  height: number
}

/**
 * Resolve the pointer position to a drop target: which row, and which of its
 * three bands. The middle half nests into it, as its first child. The top and
 * bottom quarters are the gaps above and below, where `lane` (see laneAt) picks
 * the level, so one gap can mean inside the row above, beside it, or beside any
 * of the tasks that one is under.
 *
 * Hovering the middle of the lifted item's own slot returns 'return': drop there
 * to put it back untouched. Its edges are the gaps either side, so those are as
 * tall as any other. Anything under it is 'return' too, so cycles can't arise.
 *
 * The empty space under the last row is the end of the list, whatever the lane:
 * it is far too big a target to ask for a level in.
 *
 * `hits` are the on-screen row boxes, measured by the caller: keeping the DOM
 * read outside means this function is pure.
 */
export function dropTargetAt(
  lane: number,
  clientY: number,
  dragging: NodeId,
  tree: Tree,
  visible: HitRow[],
  hits: RowHit[],
): DropTarget | null {
  const lifted = (id: NodeId) => id === dragging || isAncestor(tree, dragging, id)
  const hit = hits.find((h) => clientY >= h.top && clientY <= h.bottom)
  if (!hit) {
    const last = visible.at(-1)
    const end = hits.find((h) => h.id === last?.id)
    if (!last || !end || clientY <= end.bottom) return null
    const anchor = visible.filter((v) => !lifted(v.id)).at(-1)
    if (!anchor) return { id: dragging, mode: 'return' }
    return { id: anchor.id, mode: 'after', depth: 0, line: { id: last.id, side: 'after', depth: 0 } }
  }
  const at = visible.findIndex((v) => v.id === hit.id)
  if (at < 0) return null
  const rel = (clientY - hit.top) / hit.height
  const folded = (id: NodeId) => !!byId(tree, id)?.collapsed && childrenOf(tree, id).length > 0
  const into = ({ id, depth }: HitRow): DropTarget =>
    folded(id)
      ? { id, mode: 'into' }
      : { id, mode: 'into', line: { id, side: 'after', depth: depth + 1 } }
  const middle = rel >= 0.25 && rel <= 0.75
  const back: DropTarget = { id: dragging, mode: 'return' }
  if (lifted(hit.id) && (middle || hit.id !== dragging)) return back
  if (middle) return into(visible[at])

  // A gap. The lifted item is still in `visible`; skip past it when naming the
  // rows either side, or its old level would wrongly bound the drop.
  const gap = rel < 0.25 ? at : at + 1
  const above = visible.slice(0, gap).filter((v) => !lifted(v.id)).at(-1)
  const below = visible.slice(gap).find((v) => !lifted(v.id))
  if (!above) {
    if (!below) return back
    const { id } = below
    return { id, mode: 'before', depth: 0, line: { id, side: 'before', depth: 0 } }
  }
  const open = !!below && below.depth > above.depth
  // A lane right of a childless task, under it, is inside it, as its row is.
  // Not a folded one: the drop would vanish into rows that aren't showing.
  if (!open && lane > above.depth && !folded(above.id)) return into(above)
  const depth = depthAtGap(lane, above.depth, open)
  // The line goes where the row lands, which for a shallower level is past the
  // whole subtree this gap is in the middle of.
  let last = visible.indexOf(above)
  if (!open) last = lastUnder(ancestorAt(last, depth, visible), visible)
  return {
    id: above.id,
    mode: 'after',
    depth,
    line: { id: visible[last].id, side: 'after', depth },
  }
}

/** The row at `depth` that the row at `i` is, or is under. */
function ancestorAt(i: number, depth: number, visible: HitRow[]): number {
  while (i > 0 && visible[i].depth > depth) i--
  return i
}

/** The last row showing under the row at `i`. */
function lastUnder(i: number, visible: HitRow[]): number {
  let last = i
  while (last + 1 < visible.length && visible[last + 1].depth > visible[i].depth) last++
  return last
}

/** What a drop lights: a box around a group of rows, and one task's ring. */
export interface DropLook {
  /** The boxed rows, first and last index into `visible`. */
  first: number
  last: number
  /** The level of the task the box starts at; null for the whole list. */
  depth: number | null
  /** The task the drop goes under; null for the project itself. */
  parent: NodeId | null
  /** That task is childless, so its own row lights inside the box. */
  leaf: boolean
}

/**
 * The box holds the new siblings: the task the drop goes under and everything
 * showing under that. A childless task has no siblings to show, so over one the
 * box stays on the group around it, and dragging down a list of them moves only
 * the row's own light. Null when the drop changes nothing.
 */
export function dropLook(
  target: DropTarget | null,
  dragging: NodeId | null,
  tree: Tree,
  visible: HitRow[],
): DropLook | null {
  if (!target || target.mode === 'return') return null
  const at = visible.findIndex((v) => v.id === target.id)
  if (at < 0) return null
  const into = target.mode === 'into'
  const leaf = into && !childrenOf(tree, target.id).some((c) => c.id !== dragging)
  const boxDepth = into && !leaf ? visible[at].depth : (into ? visible[at].depth : target.depth ?? 0) - 1
  if (boxDepth < 0) {
    return { first: 0, last: visible.length - 1, depth: null, parent: leaf ? target.id : null, leaf }
  }
  const first = ancestorAt(at, boxDepth, visible)
  return {
    first,
    last: lastUnder(first, visible),
    depth: boxDepth,
    parent: leaf ? target.id : visible[first].id,
    leaf,
  }
}

/** Measure the on-screen row boxes the hit-test works against. */
export function measureRows(): RowHit[] {
  return [...document.querySelectorAll<HTMLElement>('.row[data-id]')].map((el) => {
    const r = el.getBoundingClientRect()
    return { id: el.dataset.id!, top: r.top, bottom: r.bottom, left: r.left, height: r.height }
  })
}
