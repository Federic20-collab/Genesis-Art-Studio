<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 085 · Restore selected paths

Keep the current colors and shading while returning to an earlier outline. Compare **related versions** of your drawing. This command uses stable IDs, so two unrelated drawings with the same IDs can pair the wrong objects.

1. Open a working copy of [Lagoon B](../art/eye-001/Lagoon-B.genart). Press **Ctrl+Shift+F11** and choose [Lagoon A](../art/eye-001/Lagoon-A.genart) as the reference.
2. Press **F12** to review change 100. Press **Ctrl+F12** to select that object on the left. Checking the selection matters because review by itself leaves any existing selection in place.
3. Press **Ctrl+Shift+F12** or choose **File → Restore selected paths**. The raised wing returns to its earlier contour. The reference stays read-only.
4. Use **Ctrl+Z** to undo or **Ctrl+S** to keep the change in your working copy.

## What changes

For a single curve, the two endpoints and their handles come from the reference. For a closed shape, the whole contour comes across, including its anchor count and handles. The working drawing keeps its name, groups, paint, width, taper, pressure, gradients, layer membership and stacking order. Gradient handles keep their current page positions.

You can also select multiple objects manually. Every selected ID must exist on both sides. A hidden or locked part, mask path, incompatible open or closed path, or a path that would be clipped by the working page stops the whole operation. Nothing is added or deleted.

One Undo covers the selection. A repeated restore of matching paths creates no extra history. This is a manual edit, so Live waits for you to save or return to the saved state.

## Windows verification

On 16 December 2026 a background Windows test compared Lagoon B against A and stepped to ID 100. Selecting and restoring that path made the scene match A while all 136 other objects stayed identical to B. With the selection handles cleared, all 2,496 sampled pixel pairs agreed. One Undo restored B and its clean state. Separate tests restored an open curve and a closed contour in a single step and retained the working gradient, opacity, taper and width.

## Next check

Artists preparing front, side and back views still have to export each column separately. Test one coordinated export of all active views with a consistent vertical scale and transparent margins, including odd page widths. Keep existing files safe and leave the drawing and guide settings unchanged. [Phase 086](PHASE-086.md) adds a coordinated export for all configured views.

[Review changes](PHASE-084.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
