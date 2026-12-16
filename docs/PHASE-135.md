<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 135 · Choose a fixed grid interval

Keep a precise spacing for repeated details as you change zoom. Use the same menu to show the grid and enable snapping.

## Control the spacing

Open **F1 → Grid and snapping**. Choose **1**, **5**, **10**, **25**, **50** or **100 px**. Picking a step shows the grid. Check **Snap to grid** to snap drawing and editing to that interval. **Follow zoom** returns to the automatic step. Hiding the grid clears snapping and retains your spacing choice in this window.

At low zoom, the display can omit intermediate lines. Snapping keeps the chosen interval even then. Zoom in to see every line. The final partial cell also includes the page edge. The setting stays out of exports and drawing files.

[View tests](../tests/view_tests.d) exercise a 443 × 329 page from 5% to 3200% zoom. [Menu tests](../tests/expression_tests.d) verify the check marks.

## Next check

A square-cornered box still needs manual node work for a softened silhouette. Add rounded rectangles that stay editable as ordinary paths. [Phase 136](PHASE-136.md) adds three corner sizes to the shape menu.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
