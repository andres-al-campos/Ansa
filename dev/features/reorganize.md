# Reorganize

Updated 2026-12-30 20:44, at 1.0.1.

Move tasks around: reorder siblings, nest or un-nest them, move them to
another branch, and reorder projects and pins.

## Sub-features

- Web drag: hold or drag a row by its bullet; drop on the top quarter of a row
  (before), the middle (into, as first child) or the bottom quarter (after)
- In a gap, the space between two vertical lines is a level: slide left past a
  group's line to leave that group. The first gap inside an open task is always
  its first child. The greyed row's top and bottom edges are part of the gaps
  beside it. Dropping on a childless task's row goes inside it, and so
  does sliding right just under it
- The empty space under the last task is the end of the list, at the top level
- The group the task would join is boxed, out to the vertical line it hangs
  from, and a blue line marks where it lands, past the whole group when it
  leaves one. Over a childless task the box stays on the group around it and
  only that row lights, so dragging down a list doesn't blink
- The box, ring and row light fade in and out, starting at once; the blue line
  and the card keep up with the pointer. A drop clears the box and row light
- One gold ring, on the task it would go under, or a gold project title
- The dragged task stays in place, greyed and folded; dropping it on its middle
  cancels
- Holding over a folded task opens it. On iOS the box is one shape that grows
  with the rows as they slide out
- The carried card rides just right of the pointer or finger, clear of the
  line's dot. On iOS it rises above the finger near the right edge
- Web keys: ⌥↑ / ⌥↓ reorder within siblings while editing; Tab / Shift+Tab
- iOS: edge scrolling during a drag
- Web: drag Home cards, sidebar projects and pins to reorder them (unverified on iOS)

## How to get to it

- Web: drag a row's bullet; drag a Home card or a sidebar entry.
- iOS: long-press a row's bullet and drag.

## Driving it

Preconditions: `./build.sh web --no-auth` running.

- `npm run drive -- reorganize-drag`: holds Child B's bullet, drags it onto
  the middle of Parent, and checks it lands as Parent's first child. Also
  checks which rows light and grey, that dropping on the old place moves
  nothing, and that holding over a folded task opens it.
- `npm run drive -- reorganize-steady`: drags past childless tasks and checks
  the box never changes and one ring shows, slides right to go inside one,
  then leaves a group by sliding left,
  and carries a group, which folds and opens again where it lands.
- `npm run drive -- reorganize-keys`: ⌥↑ moves Child B above Child A,
  Shift+Tab outdents it, and both survive a reload.
- `ios/build.sh drive reorganize` (~100s, simulator): long-presses Three's
  bullet, drags it above One, and checks the order on the Worker. Then drops a
  task where its own child was (nothing moves), holds one over a folded task
  until it opens and drops it inside, slides one left out of its group, and
  drops one into a childless task.

Last driven 2026-12-27, web; 2026-12-27, iOS: ✓, and ✗ against a build whose
long press didn't pick the row up. Not driven: card, sidebar and pin
reordering; iOS edge scrolling.

The iOS drive can't see a drag that loses to the List's scroll: injected
touches skip that arbitration (see the row's `armGesture` in OutlineView.swift), and
that is how a past bug passed in the simulator. Check a change to the drag's
gestures by hand on a phone. `tests/row-gestures.sh` fails if the row's
`armGesture` stops being simultaneous or the bullet's fold tap stops being
high priority.

## Gotchas

- iOS edge scrolling starts only once the finger has been outside the 24pt
  band since the lift, then ramps from 2 to 7 rows a second over a second
  (`EdgeScrollPace` in AnsaCore). A 64pt band with no such rule scrolled a row
  picked up near the bottom all the way to the end before the finger moved.
  Each step costs the main thread about 0.35s (measured on the simulator), so
  the list tops out near 2.7 rows a second and the ramp's top end is not felt.
  (2026-10-19)

- On web, a pointer that moves after pressing a bullet starts a drag at once;
  a press without moving arms only after a hold longer than a click. On touch,
  moving cancels and only the hold arms, because moving means scrolling.
- iOS and the server each work out where a moved or indented row lands, from
  separate Swift and TypeScript code. If they disagree, the row jumps when the
  drift check refetches. Nothing tests that they agree.
