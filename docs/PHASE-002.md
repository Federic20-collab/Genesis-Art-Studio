<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 002 · Editable strokes

14 December 2026 · Local Windows x64 prototype

## First stroke

Choose **Curve** and drag from left to right across the white page. Release. The line starts straight, with two square endpoints and two round controls. Drag the first circle up and the second down to create an S. Choose **Both** and adjust **Width**. Press **Escape** to hide the controls, then click the stroke to edit it again.

Each drag on empty paper creates one independent cubic Bézier segment. There is no automatic connection to adjacent segments. The first release defines which end is called End. Every committed stroke receives a session ID. Wider windows show the selected ID or, when nothing is selected, the total curve count.

## Controls

| Gesture | Result |
| --- | --- |
| B · Curve | Drag on blank paper to create a stroke. Existing strokes are also editable. |
| V · Edit | Select or move strokes without creating them. The topmost stroke wins at intersections. |
| H · Pan | Drag to move the view. Middle drag or Space and left drag also pan from the canvas. |
| Drag a square | Move that endpoint and its adjacent handle together. |
| Drag a circle | Change one handle. Hold Shift when pressing to favor a handle near an anchor. |
| Drag the stroke | Translate both anchors and both controls together. Anchors stay on the page. |
| Width slider | Drag or scroll over it to set a maximum width from 1 to 96 document pixels. With keyboard focus, use the left and right arrows. |
| Even / Start / End / Both | Keep a constant width or taper the named ends to a point. The other ends are rounded. |
| Escape | Cancel a drag. When idle, clear the selection and toolbar focus. |
| Delete or Backspace | Remove the selected stroke. |
| Ctrl+Z / Ctrl+Y or Ctrl+Shift+Z | Undo or redo a drawing change. A drag counts as one change. |
| Tab / Shift+Tab | Traverse toolbar actions. Enter activates the focused control. |
| Wheel / + / − | Zoom at the pointer or zoom at the viewport center. |
| 0 / 1 / G | Fit, actual size or grid. |

With no selection, width and taper set the pen for the next stroke. Selecting a stroke adopts its settings. Changes to selected strokes participate in undo. Navigation and changes to an unselected pen stay outside drawing history.

## Limits

The session holds up to 512 independent strokes and the latest 128 changes. The initial pen is 16 px with two pointed ends. The drawing uses one dark ink color. Color choice, fills, linked segments and saving are pending. Do not rely on the current session to keep work after closing or a crash. Closing a nonempty drawing asks for confirmation with No selected by default.

## Verification

- [Automated tests](../tests/curve_tests.d) cover cubic evaluation, hit testing, handle and anchor edits, cancel, document independence from navigation, profile widths, selection, movement, deletion, ordering, undo, redo, new history branches and the capacity limits.
- On Windows, a temporary segment was bent with both handles, widened from 16 to 64 px and switched from Both to End. The start rounded and the end stayed pointed. Moving the end carried its own handle. Undo restored both in a single step.
- Zooming from 59.7% to 123.8% preserved the stroke shape. A 626-pixel-wide window fitted the page at 34.5%. The Edit tool moved the stroke without adding another. Canceling the close prompt kept it on the canvas.
- The temporary edits were undone. The installed build opens on a blank page. No character artwork or external art was used.

## Origin

Current code and tests use [0BSD](../LICENSE). Original artwork and documentation use [CC0-1.0](../LICENSE-CC0). The geometry routines were written in D from cubic polynomial and arc-length calculations. The native interface follows the installed Windows SDK and Microsoft's [path geometry overview](https://learn.microsoft.com/en-us/windows/win32/direct2d/path-geometries-overview) and [geometry sink fill rules](https://learn.microsoft.com/en-us/windows/win32/api/d2d1/nf-d2d1-id2d1simplifiedgeometrysink-setfillmode). No third-party code or fonts were bundled. See the [file register](../PROVENANCE.json), [checksums](../SHA256SUMS) and the generated local `build/BUILD.json`.
