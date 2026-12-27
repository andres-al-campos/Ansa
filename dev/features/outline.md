# Outline a project

Updated 2026-12-27 12:45, at 1.0.1.

Write a project's tasks and break them down until the leaves are small enough
to do. Projects are the top-level rows; everything else nests under them.

## Sub-features

- New project from Home (web sidebar or Home grid, iOS + on Home); naming an
  empty project and pressing Enter flows straight into its first task
- Web keys while editing a row:
  - Enter: commit and open a new sibling; on an empty row, delete it
  - Shift+Enter: commit and stop adding
  - Tab / Shift+Tab: indent / outdent
  - Up / Down: move editing to the row above / below
  - ⌘/Ctrl+Backspace: delete the task and its subtree, step up a row
  - Backspace on an empty row: delete it and leave edit mode
  - ⌘/Ctrl+D: toggle done without leaving the row
  - Escape: cancel the edit
- Web: Enter with nothing focused adds a task to the current scope
- Web undo/redo: ⌘/Ctrl+Z, ⇧⌘Z or Ctrl+Y, when no field is focused
- iOS: the row is the input; Return asks for another row
- iOS: from the first tap on a row the keyboard stays up through every edit
  (switching rows, Return, indenting, ticking, dragging, deleting, folding)
  until Done, Return on an empty row, or leaving the screen.
  Backspace on an empty row removes it and steps to the row above.
  Holding it stops there: one press removes at most one row
- iOS: + with no row open adds to the end of the screen you're on; to add beside
  a row, tap it and press Return
- Limits: 200 characters per task, 5000 nodes per account

## How to get to it

- Web: open a project from the sidebar or the Home grid, click a row to edit.
- iOS: tap a project on Home, tap a row to rename, + to add.

## Driving it

Preconditions: `./build.sh web --no-auth` running.

- `npm run drive -- outline`: makes a project, types Parent, nests Child A and
  Child B under it with Tab, and checks the nesting survives a reload.
- `ios/build.sh drive outline` (~60s, simulator): makes a project from Home's +,
  names it, types Parent, then Child A with Indent and Child B, and checks that
  shape on the Worker. A second case types 14 rows and checks, against the
  on-screen keyboard's frame, that the strip rides just above the keyboard and
  the typed row stays above the strip. ✗ against a build with the strip as an
  overlay rather than the list's inset: the row slid under it. A third renames a
  parent, presses Done, then +, and checks the new task lands at the end of the
  project and not under the parent, then that Return on a tapped row still adds
  beside it. ✗ against a build that kept the edited row as the plus's anchor.
- `ios/build.sh drive keyboard` (~60s, simulator): 20 edits in one session,
  counting every time the keyboard starts to leave, blinks included. ✗ against
  a build that closed the keyboard whenever the open row went. A second case ends
  a session with Return seven ways, double taps included, and checks that the
  keyboard is down and no empty task is left, on screen or on the Worker. ✗
  against a build with a field per row: a quick second Return was lost, which
  left an empty row open.
  A third holds Backspace on an empty row. ✗ with the rule in
  `HeldDelete.swift` off: the row above was wiped too.


Last driven 2026-10-06 by the script; by hand 2026-10-04, which also showed the
first gotcha below. iOS 2026-10-09: ✓, and ✗ against a build whose Indent did
nothing.

## Calls

- 2026-10-25 22:08, 0.1.0. Pasting several lines into a row joins them into one row. Kept: there's no
  telling where a paste should break into rows, and one row is easy to split
  by hand. Applies none.
- 2026-11-02 22:12, 0.1.0. The iOS + stopped filing beside the last edited row once the edit has ended.
  There was no way to reach the top of the list from there, and since the chip
  that named the row went away, nothing showed where the task would land. Return
  on a tapped row still adds beside it. Applies *A touch elsewhere ends what you
  were doing*.
- 2026-12-23 10:48, 1.0.1. The iOS strip's Indent and Outdent are arrows running into a bar, as
  on a Tab key. The indent symbols differ only by a small triangle, which was
  slow to read. Applies *Friction matches the action*.
- 2026-12-23 15:59, 1.0.1. On web and Mac the bullet and checkbox click boxes are
  24px while the drawing keeps its size: the dot, ring and disc proportions were
  tuned by hand, so they change only together, by one factor. Dots and the tick
  sit dead centre; drawn sizes stay even, so they centre on whole pixels. The
  folded disc is 16px: 18 was heavier than the rings beside it. Applies *Set looks in the design system*.
- 2026-12-26 23:41, 1.0.1. On iOS the keyboard stays up through every edit, and Backspace on an
  empty row steps to the row above. Return on an empty row still puts it down:
  it is how you say you're finished. Making it do nothing was tried and undone,
  since the screen only stuttered. Applies none.

## Gotchas

- `typeText` in a UI test makes the on-screen keyboard leave and come back, and
  the list can settle behind it. Use `app.press` (`ios/UITests/Gestures.swift`)
  when the check is about the keyboard.

- Undo is web only and covers your own edits. An edit from another device or a
  Claude replaces the tree without a checkpoint, so ⌘Z doesn't undo it. iOS has
  no undo.
- On the web a new row is a real node from the moment it appears; leaving it
  empty deletes it. Those deletes skip the trash on purpose. On iOS a new row
  isn't in the tree until it has text.
- The leaf-only view still exists in the web code with no toggle; Tab is
  disabled in it. See [Get around](get-around.md).
- On iOS one text field types every row in turn: the list gives the open row the
  same identity whichever task it is (`openRowId`). With a field per row, keys
  pressed in the moment between two fields were lost, the second of a double
  Return among them. Return is caught as it's pressed (`ReturnKey.swift`), not
  when its line break reaches SwiftUI, for the same reason.
