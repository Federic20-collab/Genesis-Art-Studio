<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 132 · Center the view at the pointer

Move a detail to the center of the canvas at the current zoom without moving artwork.

## On the canvas

Point at the intended detail, press **F1**, then choose **Center view here**. You can move the pointer into the menu without changing the target. Studio centers the opening point in the drawing pane. Zoom stays fixed. The command is unavailable over the Navigator, controls or outside the drawing page. **F** fits the page again.

The [view tests](../tests/view_tests.d) cover 100%, 125%, 150%, 175% and 200% scaling. The [workspace tests](../tests/workspace_tests.d) check an off-center location with fractional coordinates, and the [native menu checks](../tests/expression_tests.d) verify the command state. Physical placement while moving between monitors still needs a device check.

## Next check

An alignment grid is already visible with G, but drawing near an intersection still relies on hand placement. Check optional snapping for new curves and shapes. [Phase 133](PHASE-133.md) adds optional snapping for new drawing tools.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
