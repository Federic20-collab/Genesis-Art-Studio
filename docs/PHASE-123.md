<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 123 · Draw in 15-degree steps

Hold Shift for a level line, an upright edge or a precise diagonal.

## Curve

Select **Curve** (**B**) and drag from an empty part of the drawing. Hold **Shift** to snap the new line to the nearest 15° direction. Release Shift before the pointer to return to free drawing. Pressing or releasing Shift updates the preview even while the pointer is stationary. Press **Esc** to cancel or release the pointer to keep the curve.

Hold **Ctrl** at the start to draw over existing artwork. If the chosen ray reaches an edge of the page, the line stops there without changing its angle.

## Path

Select **Path** (**P**). Place the first anchor, then hold **Shift** while pressing to place each constrained anchor. The direction is relative to the preceding anchor. A click leaves a corner. Dragging adds handles relative to the constrained point. Curved edges can bow away from the straight line between anchors. The closing edge returns to the first point.

The [editor](../source/studio/editor.d) stores ordinary control points. Open files, Live edits and exports need no extra settings. Shift keeps its existing meanings for detailed Pencil strokes, circles, squares and transform handles.

## Verification

The [curve checks](../tests/curve_tests.d) exercise all 24 directions, a custom page, two opposite borders, a zero-length drag, repeated modifier changes, Cancel, Undo and Redo. The [shape checks](../tests/shape_tests.d) verify that moving a click to a constrained anchor cannot create an accidental tangent.

## Next check

A precise line can still drift sideways when the artist moves it. Keep Shift-click selection available while allowing the artist to lock an existing body drag to one axis. [Phase 124](PHASE-124.md) adds temporary axis constraints while moving artwork and anchors.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
