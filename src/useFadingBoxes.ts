/**
 * The boxes a drag has on screen: the one lit now, and any still fading out.
 *
 * Moving between groups crossfades their boxes, so the old one has to stay
 * mounted, on its own rows, until its fade ends. A box that lights again while
 * fading keeps its element, and so turns round from wherever it had got to.
 */

import { useEffect, useState } from 'react'
import type { DropLook } from './dropTarget'

/** Longer than --light-out in index.css, so a box is gone before it's removed. */
const KEEP = 300

export interface FadingBox {
  id: string
  look: DropLook
  lit: boolean
}

export function useFadingBoxes(look: DropLook | null, id: string | null): FadingBox[] {
  const [boxes, setBoxes] = useState<{ id: string; look: DropLook }[]>([])
  const [shown, setShown] = useState<string | null>(null)
  // During render, not in an effect: an effect would run after the old box had
  // already been unmounted.
  if (id !== shown) {
    setShown(id)
    if (look && id) setBoxes([...boxes.filter((b) => b.id !== id), { id, look }])
  }
  useEffect(() => {
    const t = setTimeout(() => setBoxes((bs) => bs.filter((b) => b.id === shown)), KEEP)
    return () => clearTimeout(t)
  }, [shown])
  return boxes.map((b) => (b.id === id && look ? { id: b.id, look, lit: true } : { ...b, lit: false }))
}
