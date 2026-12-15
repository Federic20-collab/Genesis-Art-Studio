<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 028 · Live Pencil symmetry

## Try a mirrored stroke

1. Press **Shift+B** and choose the third [brush](PHASE-027.md), or press **N** for Pencil.
2. Click **Symmetry** at the bottom of the window or press **Y**. The first guide runs down the page at X = 800.
3. Draw on either side. A second cursor shows where the matching stroke will land. Both sides update during the drag. Cross the guide to let them meet.
4. Release to keep both sides. **Esc** during the drag cancels the stroke. **Ctrl+Z** afterward removes both sides together. **Ctrl+Y** restores them.
5. Press **Y** again for ordinary drawing. The current guide stays available for this drawing.

## Place a guide

Click **Setup...** or the setting beside **Symmetry**, or press **Shift+Y**. Choose Vertical or Horizontal for a reflection, [Radial](PHASE-029.md) for rotations or [Kaleidoscope](PHASE-030.md) for mirrored pairs around a center.

| Control | Effect |
| --- | --- |
| Vertical or **M** | Center a left–right reflection |
| Horizontal or **Shift+M** | Center a top–bottom reflection |
| Drag on the page | Place the guide in page coordinates |
| Arrow keys | Move one pixel, or ten with **Shift** |
| Center or **C** | Recenter the current orientation |
| Use axis or **Enter** | Accept the guide and turn symmetry on |
| Cancel or **Esc** | Keep the previous guide and switch setting |

Zoom and pan keep the axis on the same part of the drawing. **F4** hides the guide and other editing controls. The guide stays out of exports, samples and assistant previews.

A red cursor warns that the opposite point would fall outside the page. If a reflected sample goes outside, Studio cancels the whole stroke. Move the guide toward the middle or draw closer to it. Both sides must fit within the drawing's 512 objects. A line drawn exactly along the guide uses only one set of curves.

## Edit and save

Symmetry works with Pencil, saved brushes, pen pressure, taper and stabilization. Each side has its own editable Bézier curves. The new curves share a group and [one coat](PHASE-023.md), so a translucent stroke keeps its opacity where the two sides meet. After release, changing one curve leaves the opposite curve in place. Use **Objects → Groups** to move the pair together. Use [Mirror copy](PHASE-021.md) for existing objects.

Use **Ctrl+S** to save manual changes. The drawing contains the curves. The switch and guide apply to the current drawing session and reset on New or Open. Existing file formats can represent the result.

## Assistants

For mirror symmetry, both `studio_pencil` and `studio_brush_stroke` accept `symmetry` with the value `vertical` or `horizontal`. Optional `position` is a whole page coordinate in pixels. Vertical uses X from 0 to 1600 and defaults to 800. Horizontal uses Y from 0 to 1000 and defaults to 500. Omitting `symmetry` draws a regular stroke even when the artist's switch is on.

For a brush stroke, pass the current revision from `studio_brushes` in place of 42.

```json
{"revision":42,"slot":3,"points":[[230,580],[410,330],[690,470]],"symmetry":"vertical"}
```

For a custom Pencil stroke, use the revision from the last successful edit or inspection.

```json
{"revision":43,"color":"#158670","width":36,"opacity":55,"points":[[360,270],[820,390]],"pressure":[35,95],"symmetry":"horizontal","position":470}
```

Each request saves the entire stroke in one operation. Read the returned IDs in drawing order, originals first and reflected pieces second. The artist's active settings stay unchanged. See [Live commands](LIVE.md) for the text protocol.

The [workspace](../tests/workspace_tests.d), [Pencil](../tests/pencil_tests.d), [Live](../tests/live_tests.d) and [assistant](../tests/mcp_tests.d) tests cover the controls, geometry, history and automatic saves.
