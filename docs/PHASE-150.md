<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 150 · Export selected paths to PNG and SVG

Export a detail without surrounding artwork and keep the working drawing open.

## Try it with a row of highlights

1. On a blank page, choose **F1 → Shapes → Star → 4 points**. Hold **Shift** and drag a small highlight near the upper left. Leave space on the right for two copies.
2. Select the highlight with **V**. Choose **F1 → Repeat selection** and make a row of three. The new copies are selected. Shift-click the original to include all three.
3. Choose **F1 → Measurements and position**. Check the combined width and height in drawing pixels. Press **Escape** to keep the current position.
4. Choose **F1 → Save paths as drawing**. Give the detail an unused `.genart` name. Point lower on the page and use **F1 → Insert paths here** to place a second row. Its paths are independent and selected together.
5. Choose **F1 → Export paths as PNG**. Keep **Trimmed transparent PNG** for a close fit around the ink. The original row stays out of the file. To keep the page dimensions, choose **Transparent PNG** or **PNG on white** in the file type list. **F1 → Export paths as SVG** preserves the page and the selected vector paths.

Exporting leaves the current selection and Undo history intact. Save the working drawing with **Ctrl+S** when you want to keep its changes.

## What appears in the file

Studio copies visible, editable paths in stacking order onto one plain layer. An unselected path between two chosen shapes stays out of the export even if their bounds overlap it. Masks, layer opacity, clipping and blend modes can affect the original appearance and are excluded here. Use the regular composite PNG export to preserve those effects. A trimmed export needs at least one visible pixel.

The [file checks](../tests/expression_tests.d) reopen the saved detail, export it separately and compare the bytes in all four cases. They also check that the source can still undo the preceding move. The file dialogs stay under local user control. This phase adds no file access to Live.

## Drawing changes in Phases 131–150

| Task | Where to start |
| --- | --- |
| Finish a Pencil stroke and inspect a detail | [Pen lift samples](PHASE-131.md) · [Center view here](PHASE-132.md) |
| Place objects precisely | [Snap while drawing](PHASE-133.md) · [Snap a selection or anchor](PHASE-134.md) · [Fixed grid intervals](PHASE-135.md) |
| Make a shape | [Rounded boxes](PHASE-136.md) · [Polygons](PHASE-137.md) · [Stars](PHASE-138.md) · [Adjust during a drag](PHASE-139.md) |
| Repeat artwork | [Rows and columns](PHASE-141.md) · [Tiles](PHASE-142.md) · [Rings](PHASE-143.md) · [Custom grid preview](PHASE-144.md) |
| Position and reuse paths | [Measure and move](PHASE-146.md) · [Save a detail](PHASE-148.md) · [Insert from a file](PHASE-149.md) |
| Work with an assistant | [Create shapes](PHASE-140.md) · [Repeat paths](PHASE-145.md) · [Measure and position](PHASE-147.md) |

The drawing limit remains 1,024 objects across all layers. Repeats and insertions need room for the entire set. Direct insertion accepts a single visible, editable layer with normal blending and full opacity. To reuse part of a layered drawing, first save that selection as its own drawing.

## Next check

Check pen lift and menu placement on a physical tablet across displays with different scaling. Synthetic contacts and coordinate tests cannot measure driver latency or show whether a menu covers the tip. Compare isolated paths with a real masked drawing before extending insertion to layered files. [Phase 151](PHASE-151.md) adds room for a separate shadow layer, a mask and a taller page.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
