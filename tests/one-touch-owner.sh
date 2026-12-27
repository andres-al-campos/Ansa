#!/usr/bin/env bash
# Lint: every drag in the iOS app is made in TouchModel.swift, so one touch moves
# one thing. Five separate fixes were each a drag that judged direction by itself.
#
# Source text only: whether the owner decides well is TouchOwnerTests.swift's to
# check, and how it feels is a thumb's on a phone.
#
#   tests/one-touch-owner.sh
cd "$(dirname "$0")/.." || exit 1
owner=ios/Sources/TouchModel.swift
found=$(grep -rnE 'DragGesture *(\(|\.init)|UI(ScreenEdge)?PanGestureRecognizer|UISwipeGestureRecognizer|\.swipeActions *[({]' ios/Sources --include='*.swift' |
  grep -vE '^[^:]*:[0-9]+: *//' | grep -v "^$owner:")
if [ -z "$found" ] && grep -q 'DragGesture(' "$owner"; then
  echo "  ok    one-touch-owner (iOS)"
  exit 0
fi
echo "  FAIL  one-touch-owner (iOS): a drag made outside $owner"
printf '%s\n' "${found:-none found in $owner either: if it moved, update this lint}" | sed 's/^/          /'
echo "        Two drags that each judge direction can both act on one touch: the page slides while the list scrolls."
echo "        For a row that swipes, use RowSwipeView. For a new kind of drag, add a case to TouchOwner.swift and"
echo "        make the drag in $owner, the way rowDrag does."
exit 1
