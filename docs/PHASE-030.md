<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 030 · Kaleidoscope symmetry

## Draw a mirrored petal

1. Choose **Pencil** with **N**, or select a [brush](PHASE-027.md) with **Shift+B**.
2. Press **Shift+Y**, then **K** or click **Kaleidoscope**. A new guide starts with eight sectors. The teal and orange lines mark their edges.
3. Drag the center into place and press **Enter**.
4. Start on the upward teal line, a short distance above the center. Bow the stroke to the right, then finish farther up the same line. Its reflection closes a petal. With eight sectors, four petals appear as you draw.
5. Press **Ctrl+Z** to undo the whole stroke or **Ctrl+Y** to restore it. **Ctrl+S** saves your drawing.

Draw anywhere on the page. A stroke can cross a guide. To keep the shapes separate, work between two neighboring lines. A stroke lying entirely along a mirror line produces half as many copies because each reflection already coincides with a rotation.

## Change the pattern

| Control | Effect |
| --- | --- |
| **Y** | Turn the current symmetry setting off or back on |
| **Shift+Y** | Open settings while Pencil is active |
| **K** | Choose Kaleidoscope |
| **[** and **]** or the minus and plus buttons | Choose 4, 6, 8, 10, 12, 14 or 16 sectors, including the original |
| Click or drag | Place the center |
| Arrow keys | Move the center one page pixel, or ten with **Shift** |
| **C** | Recenter at (800, 500) |
| **R** | Choose [Radial](PHASE-029.md) for rotations in the same orientation |
| **M** or **Shift+M** | Choose [vertical or horizontal reflection](PHASE-028.md) |
| **Enter** or **Apply** | Use these settings for future strokes |
| **Esc** or **Cancel** | Keep the prior settings |

When switching from Radial, Studio keeps the center and rounds the count up to the nearest supported even number. To change only the brush, leave symmetry on and select another brush. A new or opened drawing starts with symmetry off. **F4** hides the guides. They stay out of exports, color samples and assistant previews.

Every copy keeps the original stroke direction, taper and pressure. All pieces share [one coat](PHASE-023.md) so crossings keep the chosen opacity. After release each curve is editable. To select a whole pattern from a single stroke, use **Objects → Groups**. Subsequent edits to one curve leave its neighbors unchanged.

A red cursor warns that a copy would extend off the page. Draw closer to the center or move the center inward. Studio rejects a stroke if any transformed sample falls outside the page or if the result would exceed 512 curves in the drawing. Try fewer sectors or a shorter stroke. Press **Esc** during a drag to cancel it.

## Live assistants

Set `"symmetry":"kaleidoscope"` on `studio_pencil` or `studio_brush_stroke`. Optional `sectors` defaults to 8. Optional `center` defaults to [800, 500] in page pixels. X ranges from 0 to 1600 and Y from 0 to 1000. Use `position` only with vertical or horizontal reflection. Each accepted request saves one edit and advances the revision once. It leaves the artist's guide unchanged.

For a brush example, replace 42 with the latest revision from `studio_brushes`.

```json
{"revision":42,"slot":3,"points":[[640,375],[685,295],[640,190]],"pressure":[40,100,65],"symmetry":"kaleidoscope","sectors":8,"center":[640,410]}
```

The native [Live command](LIVE.md) requires the sector count.

```text
42 brush-stroke 3 smooth 3 640 375 685 295 640 190 pressure 40 100 65 symmetry kaleidoscope 8 640 410
```

The reply lists the original IDs in path order, then each successive transform in the same path order. In the first wedge clockwise from the upward ray, the next copy is the reflection across the clockwise boundary. Each following pair rotates by two sectors. On a mirror line only the rotations remain. Use the returned IDs and revision when editing the result.
