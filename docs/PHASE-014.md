<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 014 · Multi-selection

## Try it on a copy of Lagoon

1. Press **Ctrl+F**, type `pupil` and press **Ctrl+Enter**. Seven rows light up and the canvas outlines their edges. The toolbar shows the count and the combined curve dimensions in drawing pixels.
2. Press **T**. Drag inside the frame to move the seven parts, a square to resize them or the circle to turn them. Try **Ctrl+Z** to undo the gesture. The selection stays together.
3. Press **Esc** to leave Transform, then **Esc** again to clear the selection. **Deselect** clears it directly.

## Choosing parts

| Method | Result |
| --- | --- |
| Shift-click in Edit | Add or remove a part. Anchor and control grips still take priority. |
| Drag from empty space in Edit | Select fully enclosed curves and shapes in either drag direction. Hold Shift to extend. Esc cancels the gesture. |
| Ctrl-click a row | Toggle that part. |
| Shift-click a row | Select the range from the primary row to that row in the filtered list. |
| Ctrl+A on the canvas | Select every editable object, restricted to matches if the list is open. Inside a text field this selects text. |
| Ctrl+Enter in search | Select all editable matches. Enter alone selects the first result. |

Hidden and locked parts stay outside a multi-selection. A single row can still select a protected object. The marquee tests the centerline or closed outline, excluding stroke width and control handles. **Shift+F** frames the selected geometry and its controls.

## Acting on a set

The bottom toolbar changes to **Transform**, **Frame**, **Duplicate**, **Hide**, **Lock** and **Deselect**. Drag a selected part in Edit to move all of them. A shared translation keeps the spacing intact at the sheet edges. **Ctrl+arrow**, **Ctrl+Shift+arrow** and the flip and turn shortcuts work on the whole selection.

**Ctrl+D** places the copies together just above the foremost selected part and selects them. New IDs appear in their names. **Delete** removes the selected objects. The stacking shortcuts preserve the order within a set. **Ctrl+H** hides the set and **Ctrl+Shift+L** locks it. Each set operation takes one Undo step. Choose a single object for color, width, taper, renaming or node edits.

## Live and verification

The [Live inspection](LIVE.md) command `selection` returns the primary ID, count and selected IDs in back-to-front order. The read-only MCP tool `studio_selection` returns `revision`, `primary` and `ids`. Use the explicit IDs with `studio_transform_set` for one saved edit. Selection alone does not change the document revision. Recheck the selection if the artist has changed it. Selections are local to the session.

[Tests](../tests/selection_tests.d) cover rectangle and filtered range selection, shared transforms, a full page of 512 objects, protected parts and 1020 combinations of ordering moves. The Windows test used a disposable copy. Moving the seven pupil parts took one Undo. Duplication produced 144 objects and the original selection returned after Undo. A reverse marquee selected two lower accents. Hiding all 137 parts and undoing restored the original drawing and selection.
