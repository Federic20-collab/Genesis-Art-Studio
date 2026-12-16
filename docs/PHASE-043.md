<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 043 · Resize a canvas

Choose **File → Resize canvas…** to change the page around an existing drawing. Enter a width and height from **1 to 3200 pixels** each. Choose which point on the current page stays aligned with the same point on the new page. Then choose **Resize**. **Swap** exchanges the two numbers. **Esc** cancels.

## Choosing the fixed point

| Position | Where extra space goes |
| --- | --- |
| Top left | Right and bottom. Every object keeps its coordinates. |
| Top, bottom | Split across the sides, with the remaining space below or above. |
| Left, right | Split above and below, with the remaining space on the opposite side. |
| Center | Evenly on opposite sides. This is the default. |
| Top right, bottom left, bottom right | On the two edges opposite the chosen corner. |

For example, growing 1600 × 1000 to 1801 × 1103 with Center moves each path right 100.5 pixels and down 51.5 pixels. Stroke widths, pressure, gradients, masks and layer order stay together. The drawing keeps its scale. A larger page can reveal parts of a stroke that were outside the old page.

Use **Ctrl+Z** to undo the entire resize or **Ctrl+Y** to redo it. The view fits the changed page and the symmetry guides reset to its center. **Ctrl+S** saves to the current file. Use **Save as** to keep both sizes. For a fresh drawing, use [New canvas size](PHASE-042.md).

## When a resize is blocked

Finish an open path first. A locked layer or object blocks resizing. Only the artist can unlock it. A smaller page must accommodate every path, including hidden artwork and masks. Studio checks curve extrema, stroke widths and projecting corners. A tapered stroke can reserve more room than its thin tip needs. If a smaller size is rejected, choose another fixed point or leave more space. A failed resize leaves the drawing and its history unchanged.

## Live and assistants

Inspect the latest revision and dimensions. Send `studio_resize_canvas` with `revision`, `width`, `height` and `anchor`. Use one of `top-left`, `top`, `top-right`, `left`, `center`, `right`, `bottom-left`, `bottom` or `bottom-right`. For example, the [Live protocol](LIVE.md) accepts `REV resize 1801 1103 center`. Replace REV with the current revision.

Each accepted change saves immediately and advances the revision once. Read object positions again before editing. A repeated size leaves the revision unchanged. The earlier `studio_canvas` command still works only on empty drawings.

## Compatibility and next check

The file format follows the resulting [dimensions](PHASE-042.md) and drawing features. No new file version is required. The offline checks cover all nine anchors, protected reductions, save and reopen, masked gradients, hidden rows, Undo and Redo, recovery and Live.

Scaling artwork to fit a new page remains separate work. Before adding it, check the effect of proportional scaling on stroke widths, pressure, gradient handles and masks, including widths at the editor limits.

[Back to the guide](../README.md) · [Custom dimensions](PHASE-042.md)
