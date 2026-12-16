<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 139 · Adjust a shape during the drag

Change the number of corners, the depth of a star or a box radius while previewing the shape.

## Keep dragging

Choose a preset under **F1 → Shapes**. Keep the pointer down while changing the preview.

| Preset | Up and Down | Left and Right |
| --- | --- | --- |
| Rounded box | Change radius from 5% to 45% in steps of five | No effect |
| Polygon | Change the side count from 3 to 16 | No effect |
| Star | Change the tip count from 4 to 8 | Change depth from 35% to 90% in steps of five |

Greater depth creates longer tips. Read the current value in the status bar. Release to keep the result and use the same settings for the next shape. **Esc** cancels the drag and restores the previous settings. [Shape tests](../tests/shape_tests.d) check both paths.

## Next check

An assistant could create the same shapes by computing every handle manually. Expose one typed operation that reuses the editor geometry and validates the whole request. [Phase 140](PHASE-140.md) constructs the same paths from a compact set of assistant arguments.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
