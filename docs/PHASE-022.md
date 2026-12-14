<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 022 · Freehand Pencil

## Draw a stroke

1. Choose **Pencil** or press **N**. Choose a stroke color and set the width, opacity and taper. The ring around the pointer shows the pen diameter when it is large enough to see.
2. Drag on the page. Studio shows the fitted line as the pointer moves. Hold **Shift** when you start the drag for finer detail. Zoom in for more control. Press **S** before drawing to adjust [stabilization](PHASE-024.md). Drawing over an existing line adds fresh ink.
3. Release to keep the stroke. **Esc** during the drag cancels it. A click without movement leaves no mark. **Ctrl+Z** removes the entire stroke in one step. **Ctrl+Y** restores it.
4. Press **V** and select a curve to adjust its ends or handles. A complex stroke can consist of several curves. Choose **Objects → Groups** to select the pieces together. Press **Ctrl+S** to save manual changes.

## How strokes are stored

A simple line gets a name such as `Pencil #7`. When several curves are needed they share a new group named after the first piece. Only the outside ends taper. Individual pieces remain independently editable, so moving one endpoint can separate it from the adjacent piece. In Phase 022, overlapping rounded ends could look darker with translucent paint. [Phase 023](PHASE-023.md) applies opacity once for new strokes. To update an older stroke, select its group and click **One coat**.

Pencil uses fixed width and mouse input. Starting with Phase 023, multi-piece strokes require drawing format 7. The fitting process keeps at most 1,024 samples, retaining both endpoints as it reduces long traces. A stroke can add up to 128 curves within the drawing's 512-object limit. If the stroke cannot fit, Studio leaves the drawing unchanged. Try several shorter strokes or use normal smoothing.

## Live and assistants

Use `studio_pencil` with the current revision, a stroke color and 2–128 ordered points on the 1600 × 1000 page. This example draws one bent line.

```json
{
  "revision": 42,
  "color": "#1675AE",
  "points": [[220, 310], [245, 278], [295, 251], [350, 240], [420, 263]],
  "width": 9,
  "opacity": 100,
  "taper": "both",
  "mode": "fine"
}
```

The optional defaults are width 16, opacity 100, taper `both`, mode `smooth` and stabilizer `off`. Taper also accepts `even`, `start` and `end`. The [Live operation](LIVE.md) uses drawing pixels independent of the artist's zoom. Studio returns the new IDs in stroke order, saves once and redraws immediately. The artist's selection stays in place. A stale revision, invalid input or insufficient space rejects the whole request.

In the Windows editor, one 15-point Live stroke produced five grouped curves. A single Undo removed all five and left an earlier manual line intact. Redo restored the group and the saved state.

[Drawing tests](../tests/pencil_tests.d) cover fitting, pointer coordinates, cancellation, naming, capacity, Undo and file round trips. [Live tests](../tests/live_tests.d) and [assistant tests](../tests/mcp_tests.d) exercise the same fitter on temporary drawings.
