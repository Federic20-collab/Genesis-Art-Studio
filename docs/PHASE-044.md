<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 044 · Scale artwork to fit

To turn a landscape drawing into a square without stretching it, choose **File → Resize canvas…**, enter **800 × 800**, leave **Center** selected and check **Scale artwork to fit**. Choose **Resize**.

For a 1600 × 1000 original, Studio halves both dimensions of the drawing. The old page now occupies 800 × 500 pixels, leaving 150 pixels above and below. An 8 px outline becomes 4 px. The drawing remains editable.

| Alignment | Space above | Space below |
| --- | ---: | ---: |
| Top | 0 px | 300 px |
| Center | 150 px | 150 px |
| Bottom | 300 px | 0 px |

For a wider destination, choose **Left**, **Center** or **Right** to place the extra space horizontally. The nine positions work for both enlargements and reductions. Fit uses the whole original canvas, including any empty margins. Paint extending beyond an old edge may become visible in the new space.

Leave the checkbox clear for a [canvas resize](PHASE-043.md) that keeps artwork at its current size. Each new resize dialog starts with that setting. **Esc** cancels. **Ctrl+Z** restores the exact previous drawing and page in one step. **Ctrl+Y** reapplies the change. Use **Ctrl+S** to save or **Save as** to keep both versions.

## What changes

Studio scales paths, handles, gradients, hidden artwork and masks together. Colors, layer order, pressure percentages, taper and selection stay intact. A locked layer or object blocks the entire resize. Finish open paths before changing the canvas.

Outline widths round to the nearest whole pixel, with halves rounded up and a minimum of 1 px. Thin lines can look heavier after a reduction. A disabled outline keeps its stored width. If a rounded outline would exceed 96 px or a gradient or handle would leave the editor's range, Studio cancels the edit. Try a smaller change.

Use **Undo** to recover the exact original widths. Scaling back can introduce rounding differences. The existing [drawing formats](PHASE-042.md) store the result.

## Live editing

Read the current revision, then send `studio_resize_canvas` with `width`, `height`, `anchor`, `revision` and `fit` set to `true`. For example, with revision 172 the [Live command](LIVE.md) is `172 resize 800 800 center fit`. Omit `fit` to preserve the original scale.

An accepted change is saved immediately and advances the revision once. Inspect object coordinates and widths again. Sending the current dimensions has no effect. If Studio reports `stroke-too-wide`, choose a smaller enlargement. Rejected edits leave the saved drawing and history unchanged.

## Next check

When preparing several output sizes from one drawing, check whether exporting a PNG at an exact size can avoid changing the editable original. Compare the exported dimensions, transparency and line weights against the same page in Studio.

[Back to the guide](../README.md) · [Resize without scaling](PHASE-043.md) · [Assistant tools](PHASE-009.md)
