<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 017 · Editable linear and radial fills

## Paint a highlight

1. On a new page press **O** and drag an oval. With the new shape selected, press **J** or click **Gradient** at bottom right. The first click creates a vertical linear fill. For an existing gradient it opens the controls without changing the drawing.
2. Choose **Radial**. Set **Start** to white and **End** to blue using the bottom palette. **X** switches stops. Press **K** to pick a custom color.
3. Drag the center handle toward the upper left and the edge handle toward the lower right. Dragging elsewhere on the canvas draws a fresh axis. The circle shows the radius. **F4** lets you inspect the result without the guides.
4. Use **Swap** to exchange colors or **Reset** to fit the axis to the shape. Switching between **Linear** and **Radial** also fits the axis and preserves both colors.
5. Click **Done**, press **J**, or press **Esc** outside a drag to return to regular editing. **Solid** removes the gradient and keeps the start color. **Ctrl+Z** reverses a change. **Esc** during a drag cancels just that drag. Save manual work with **Ctrl+S**.

Select one visible, unlocked, closed shape with **Fill** or **Both** active. The Fill chip shows both colors after editing. A swatch applied to Fill then changes the start color. Hiding a fill preserves the gradient for later. All stops share the [fill opacity](PHASE-016.md). The outline keeps its own paint.

## Inspect a real Live edit

The [editable example](../art/eye-001/Lagoon-Gradient.genart) starts from Lagoon B. A single assistant edit applied a white-to-blue radial fill to **Light / large reflection**. Use **File → Save as** for a separate working copy. Find `#67` in Objects, press **Enter**, then **J**. Press **Shift+F** to frame the selected reflection. Drag the center, then use **Ctrl+Z** to restore it.

[View the PNG](../art/eye-001/Lagoon-Gradient.png) or [inspect the SVG](../art/eye-001/Lagoon-Gradient.svg). The [eye test](../tests/eye_tests.d) checks the gradient against Lagoon B and verifies all 137 original records match apart from this single fill. The PNG generated after reopening matched the full-resolution Live preview byte for byte.

## Working with an assistant

Use a saved working copy with [Live](LIVE.md) enabled. Read the object with `studio_get`. Its `fill.color` is the first color. Its `gradient` is null for a solid or a record containing `mode`, `endColor`, `start` and `end`. The two points are absolute document coordinates with the origin at top left.

Call `studio_gradient` with the current revision, object ID and those four gradient fields. Optionally supply `startColor` too. This enables the fill, preserves opacity and saves both colors and geometry in one step. The example below uses an illustrative revision and ID.

```json
{
  "revision": 42, "id": 7, "mode": "radial",
  "startColor": "#FFFFFF", "endColor": "#4777DE",
  "start": [400, 300], "end": [550, 350]
}
```

For a new shape, pass the first color as `fill` to `studio_create_shape` and the four fields as its optional `gradient` object. Inspect the result with `studio_preview`. To remove the gradient use `studio_gradient` with just the ID, a fresh revision and `mode` set to `solid`. The same locks and conflict checks apply to every Live change.

## Compatibility and limits

- There are two RGB stops. The linear fill follows a line. The radial fill stays circular, including after nonuniform scaling. Its center and edge follow the same transform as the shape. Outside the interval the nearest stop color continues.
- Coordinates may extend off the page, within ±100000 document pixels. The two points must be at least 0.01 px apart. Dragging a single Bézier node changes only the boundary. Whole-object edits move the gradient as well.
- Drawings containing a gradient use `GenesisArtStudio 5`. Every object includes state, group, opacity and a gradient line after its paints. A solid line reads `gradient solid`. A shaded one can read `gradient linear #4777DE 200 200 400 200`. Open curves support only solid paint.
- Older Studio builds cannot open version 5. Removing the last gradient restores the earliest compatible format. Studio still reads versions 1–4. PNG and Live previews use the canvas renderer. SVG exports editable gradient definitions and paths.

## Checks

The [editor tests](../tests/gradient_tests.d) cover stop colors, axis gestures, cancel, Undo, transforms and locks. [File tests](../tests/document_tests.d) exercise a mixed drawing and 512 shaded shapes. [Export checks](../check.ps1) sample a linear red-to-blue ramp and a half-opacity radial fill, compare a zoomed crop, check SVG references and exclude hidden objects. Recovery and the [local bridge](../tests/mcp_tests.mjs) exercise gradients alongside groups and opacity.

In a temporary Studio window, a blue oval changed from linear to radial shading. Moving the center moved the light spot. Clean view hid the controls. One Undo restored the center.
