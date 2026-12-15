<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 029 · Radial Pencil symmetry

## Make a six-petal pattern

1. Choose **Pencil** with **N**, or pick a brush with **Shift+B**.
2. Click **Setup...** beside **Symmetry** or press **Shift+Y**. Press **R** or click **Radial**.
3. Leave the guide at six sectors. Press **Enter** or click **Apply**.
4. Starting near the center, drag outward in a gentle arc. Six strokes appear as you draw, including your original. The other cursors show the rotated positions.
5. Press **Y** to turn symmetry off. Press it again to reuse the current settings.

A two-sector pattern gives a half turn. Four sectors repeat every 90 degrees. Eight repeat every 45 degrees. Choose [Vertical or Horizontal](PHASE-028.md) to mirror across a line instead.

## Adjust the guide

Open the settings with **Shift+Y** while Pencil is active. The guide stays in place on the drawing as you zoom and pan.

| Control in settings | Result |
| --- | --- |
| **R** | Choose radial symmetry |
| **K** | Choose [Kaleidoscope](PHASE-030.md) to mirror alternating sectors |
| **−** and **+** buttons or **[** and **]** keys | Set 2–16 sectors including the original |
| Click or drag on the page | Place the center |
| Arrow keys | Move the center one pixel, or ten with **Shift** |
| **C** | Recenter at (800, 500) |
| **M** or **Shift+M** | Switch to a vertical or horizontal reflection |
| **Enter** or **Apply** | Accept the guide and enable symmetry |
| **Esc** or **Cancel** | Keep the previous settings |

The center and sectors apply to future Pencil strokes. Choosing another brush leaves the guide in place. Opening a drawing or creating a new one resets symmetry. **F4** hides the controls. Guide lines and cursors stay out of exports, color samples and assistant previews.

## Keep or edit a stroke

Release the button or lift the pen to keep the whole pattern. **Esc** during the drag cancels it. **Ctrl+Z** undoes the entire stroke and **Ctrl+Y** restores it. Use **Ctrl+S** to save manual changes.

Each sector preserves the original stroke's taper, pressure, width and color. The set shares [one coat](PHASE-023.md), so overlapping marks keep the chosen opacity. Select the group in **Objects → Groups** to move everything together. Individual curves remain editable after release. Changing one curve afterward leaves the other sectors alone.

A red cursor warns that at least one copy would leave the page. Move the center inward or draw a smaller pattern. Studio rejects a stroke if any rotated sample falls outside the page or if all its curves together would exceed the 512-object drawing limit. Reduce the sector count or shorten the stroke to fit.

## Live assistants

Use `studio_pencil` or `studio_brush_stroke` with `"symmetry":"radial"`. The optional integer `sectors` defaults to 6. The optional `center` defaults to [800, 500] and uses page pixels, X from 0 to 1600 and Y from 0 to 1000. The `position` field belongs to mirror guides only. The artist's own guide stays unchanged.

An example for `studio_brush_stroke` follows. Replace 42 with the latest revision from `studio_brushes`.

```json
{"revision":42,"slot":3,"points":[[640,375],[685,295],[655,190]],"pressure":[40,100,65],"symmetry":"radial","sectors":8,"center":[640,410]}
```

The corresponding [Live command](LIVE.md) uses an explicit sector count.

```text
42 brush-stroke 3 smooth 3 640 375 685 295 655 190 pressure 40 100 65 symmetry radial 8 640 410
```

Each accepted request saves one edit and returns one revision. The ID list starts with the original curves in drawing order, followed by each clockwise sector in the same order. Divide the number of IDs by the sector count to find the number of curves per sector. Check the returned revision before the next change.

[Workspace](../tests/workspace_tests.d), [Pencil](../tests/pencil_tests.d), [Live](../tests/live_tests.d) and [assistant](../tests/mcp_tests.d) tests cover the controls, rotation geometry, pressure, Undo, shared opacity and saved files.
