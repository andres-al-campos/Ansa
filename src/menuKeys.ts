import { useEffect, useRef, type RefObject } from 'react'

/**
 * The keyboard half of a role="menu" popup, as the ARIA menu pattern has it:
 * opening puts focus on the first item, the arrow keys (and Home/End) move
 * between items, and Escape closes it with focus back on the button that
 * opened it. Without this a screen reader announces a menu that the keys a
 * menu takes don't move through.
 */
export function useMenuKeys(
  open: boolean,
  menu: RefObject<HTMLElement | null>,
  trigger: RefObject<HTMLElement | null>,
  close: () => void,
) {
  // Callers pass a fresh close each render; reading it through a ref keeps the
  // effect to opening, so a re-render inside the menu doesn't pull focus back to its top.
  const closeRef = useRef(close)
  closeRef.current = close
  useEffect(() => {
    const el = menu.current
    if (!open || !el) return
    const items = () => [...el.querySelectorAll<HTMLElement>('[role="menuitem"]')]
    // A frame later: opened by Enter, the key's own press is still on its way, and
    // landing on the first item now would press that item too.
    const raf = requestAnimationFrame(() => items()[0]?.focus())
    const onKey = (e: KeyboardEvent) => {
      const list = items()
      const at = list.indexOf(document.activeElement as HTMLElement)
      const go = (i: number) => {
        e.preventDefault()
        list[(i + list.length) % list.length]?.focus()
      }
      if (e.key === 'ArrowDown') go(at + 1)
      else if (e.key === 'ArrowUp') go(at - 1)
      else if (e.key === 'Home') go(0)
      else if (e.key === 'End') go(list.length - 1)
      else if (e.key === 'Escape') {
        e.preventDefault()
        closeRef.current()
        trigger.current?.focus()
      }
    }
    el.addEventListener('keydown', onKey)
    return () => {
      cancelAnimationFrame(raf)
      el.removeEventListener('keydown', onKey)
    }
  }, [open, menu, trigger])
}
