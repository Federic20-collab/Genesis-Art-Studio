<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 060 · Compare reference views

To compare a detail in two drawings on the same page, bring it to the center of the canvas. Press **F9**. The editor moves to the same relative position in the next view at the same zoom. **Shift+F9** goes back.

## Try it

1. Set the number of views with **Shift+F7**, or open a [saved layout](PHASE-058.md) with **Ctrl+F7**.
2. Press **Ctrl+1** to center the Front column. Zoom toward a feature and pan to put the feature in the middle.
3. Press **F9** to step through the other columns. A feature above or to the left of the column center stays at that offset. After the last view you return to the first.
4. Press **0** for the whole page. Turn on **Ctrl+F9** and move the pointer over one view. Crosshairs mark corresponding positions in the other visible columns. The crosshairs only indicate positions. They create no strokes.

Find **Next view**, **Previous view** and **Matching pointers** under **File → Figure guides**. Matching pointers need at least two columns. **F7** hides the entire sheet, including the pointers. They stay out of Clean view, PNG framing, picking, the Navigator and exported files.

## Direct navigation

| Shortcut | While editing | During [PNG framing](PHASE-059.md) |
| --- | --- | --- |
| Ctrl+1 | Center Front | Frame Front |
| Ctrl+2 | Center Side | Frame Side |
| Ctrl+3 | Center Back | Frame Back |
| Ctrl+4 | Center Three-quarter | Frame Three-quarter |

The direct shortcuts preserve height and zoom while editing. Only columns in the current layout are available. If the view center is horizontally outside the page, **F9** returns to the first column and **Shift+F9** to the last. The [Navigator](PHASE-054.md) shows where you are.

## Building a reference sheet

The local builds since Phase 040 include [custom canvas sizes](PHASE-042.md), [proportional page resizing](PHASE-044.md), [transparent margins](PHASE-047.md), [exact PNG region sizes](PHASE-053.md), the Navigator, [figure proportions](PHASE-055.md), [landmark heights](PHASE-056.md), [assistant access to guide coordinates](PHASE-057.md) and reusable layouts. Drawing files remain independent of these workspace settings.

## Windows verification

On 16 December 2026 the standalone editor opened on a blank document with only Windows directories on PATH. **Ctrl+F9** showed the three-view sheet. Pointing in Front produced two crosshairs at the same height in Side and Back. **Ctrl+1** centered Front. **Shift+F9** wrapped to Back and **F9** returned to Front at 54.1% with the same vertical alignment. The object count stayed at zero and Undo stayed disabled.

## Next check

Position indicators help compare views, but aligning an existing selection to a precise column axis or landmark still requires manual movement. Test exact one-axis alignment of a single object and of a selection as a unit. Check that locked or out-of-bounds moves are refused and that Undo restores the original geometry. [Phase 061](PHASE-061.md) adds one-axis alignment and checks atomic movement, rejected edits and Undo.

[Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
