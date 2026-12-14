<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 003 · Color and closed shapes

14 December 2026 · Local Windows x64 prototype

**The drawing lasts only for this session.** The app asks before discarding a nonempty page or unfinished path. Save, reopen and export are planned for Phase 004.

## Try a shape

Choose **Oval** and drag diagonally on the white page. Hold Shift while dragging for a circle. Choose **Fill** at the bottom, then select a swatch. Press **X** to switch to **Stroke** and choose a different swatch. Adjust **Width**. Pull one of the round handles to see the outline and fill follow the same edge. Press Escape to hide the controls.

Use the appearance buttons at the top to show **Outline**, **Fill** or **Both**. On a narrow window **Line** means outline. The crossed swatch hides the active color while preserving its RGB value. At least one paint must stay enabled. Pick a color again to make it visible.

## Drawing and editing

| Gesture | Result |
| --- | --- |
| O · Oval / R · Box | Drag to create an ellipse or rectangle. Hold Shift for a circle or square. Both start with four editable anchors. |
| P · Path | Click to place a corner. Press and drag to set a pair of opposed handles for a smooth point. Release between points. |
| Click the first point / Enter / C / Close path | Close a draft of 3–16 anchors and switch to Edit. The whole path enters history as one object. |
| Backspace, Delete or Ctrl+Z while plotting | Remove the last draft point. Draft points have no redo history. Escape between points cancels the draft. |
| B · Curve | Drag a line and pull the handles to bend it. The [taper controls](PHASE-002.md) work on open curves. |
| C · Close path on a selected curve | Keep the original cubic and add a straight return edge. Bend either edge with its handles. A straight line encloses no area until bent. |
| V · Edit | Select the topmost visible outline or fill. Drag either to move the object. A hollow interior lets you select an object behind it. |
| Ctrl and drag in Curve, Oval or Box | Start a new object over existing ink. Path already places points over ink. |
| Drag a square / circle | Move an anchor and its two handles together, or change a single handle. Hold Shift when pressing to favor a nearby handle. |
| X / K | Switch between the stroke and fill targets, or open the Windows custom RGB dialog for the active target. |
| Escape | Cancel the current drag. When idle, clear the selection or cancel a draft. |
| Delete / Backspace | Remove the selected object when no draft is in progress. |
| Ctrl+Z / Ctrl+Y or Ctrl+Shift+Z | Undo or redo a completed edit. Closing an open curve can be undone to recover the open stroke and its taper. |
| Wheel / middle drag / Space and drag | Zoom at the pointer or pan the canvas. These remain available while placing points. |
| H / G / 0 / 1 | Pan tool, grid, fit page, actual size. |

With no selection, color and width choices set the pen for the next object. Selecting an object adopts its settings. Changes to a selection are undoable. Changes to an unselected pen and the view stay outside drawing history. The canvas starts with a 16 px dark stroke and a sky blue fill. A fill chosen for an open curve appears when the curve is closed.

## Scope

The page is 1600 × 1000 px. The session supports 512 objects and the last 128 completed changes. Outlines on closed paths have a uniform width from 1 to 96 px. The palette has 16 original swatches plus the custom dialog. Colors are opaque RGB. There are no gradients, opacity controls, compound paths or point insertion on completed paths. Self-intersections use even-odd fill. Selection near an edge uses a screen-space tolerance.

## Verification

- [Shape tests](../tests/shape_tests.d) cover RGB channel order, color visibility, constrained geometry, reverse drags, moving anchors and handles, hollow selection, overlapping objects, deletion, cancellation, draft editing, the anchor limit, self-intersections, closing a curve and undo and redo. Navigation leaves the document coordinates unchanged.
- In the Windows app, a temporary oval changed from a sky blue fill to mint with a purple outline. The custom dialog initialized with the correct dark RGB values and Cancel preserved the color. Pulling one handle changed both the fill boundary and the outline.
- In a 626-pixel-wide window the palette remained available. A path with a dragged tangent closed by clicking its first point. Clicking through its unfilled center reached the oval. Undo removed the path in one step and restored the earlier edits separately.
- All temporary drawing edits were undone. The test used geometric shapes on a blank page. No character artwork or external art was added.

## Origin

Current code and tests use [0BSD](../LICENSE). Original artwork and documentation use [CC0-1.0](../LICENSE-CC0). The new geometry uses cubic Bézier interpolation, straight segments with controls at thirds, a four-cubic ellipse approximation and crossing parity. The native integration follows the installed SDK and Microsoft's [color dialog interface](https://learn.microsoft.com/en-us/windows/win32/api/commdlg/ns-commdlg-choosecolorw), [geometry drawing method](https://learn.microsoft.com/en-us/windows/win32/api/d2d1/nf-d2d1-id2d1rendertarget-drawgeometry) and [fill modes](https://learn.microsoft.com/en-us/windows/win32/api/d2d1/ne-d2d1-d2d1_fill_mode).

See the [file register](../PROVENANCE.json), [checksums](../SHA256SUMS) and the generated local `build/BUILD.json`. The external compiler, SDK and system libraries retain their own terms.
