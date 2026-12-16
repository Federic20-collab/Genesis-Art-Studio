<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 134 · Snap selected artwork and anchors

Use the same grid when moving an existing anchor or a selection. Keep the shape under the cursor stable as the drag begins.

## Align a detail

Enable **Shift+G** and choose **Edit** (**V**). Drag a square anchor or a line endpoint. Studio snaps the point even if your initial press was a few pixels off center. A click without movement leaves the path unchanged. Round handles stay free.

For a whole selection, drag the artwork. The upper-left corner of the combined path bounds snaps to a grid intersection. Stroke thickness is excluded. All pieces, including their gradient handles, travel by the same amount. Page edges can limit the move before it reaches the next intersection.

Begin dragging before holding **Shift** to [constrain movement](PHASE-124.md) to one axis. Press **Esc** to cancel. A completed move takes one Undo step. [Edit checks](../tests/shape_tests.d) verify these cases.

## Next check

An adaptive grid changes its step with zoom. Add a fixed step so an artist can place a series of details at the same interval across zoom levels. [Phase 135](PHASE-135.md) adds fixed grid steps independent of zoom.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
