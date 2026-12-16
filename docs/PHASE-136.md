<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 136 · Draw rounded boxes

Create a softened rectangle in one drag and keep all eight anchors editable.

## Shape menu

Press **F1 → Shapes** and choose **Rounded box**. Drag in either direction. A 300 × 100 drawing with the 20% option uses a radius of 20 drawing pixels. Hold **Shift** for a rounded square. Use **D** to draw from the center or switch back to a corner.

**R** returns to the ordinary Box. Use **V** to move anchors or handles on an existing result. The percentage is a construction setting. Subsequent edits change the path directly. Gradients, transformations, export and Undo use the normal closed path workflow.

[Shape checks](../tests/shape_tests.d) verify the geometry. [Menu checks](../tests/expression_tests.d) verify the entry points.

## Next check

An artist still needs individual clicks to draw a polygon with evenly spaced corners. Use one drag and expose the result as ordinary nodes. [Phase 137](PHASE-137.md) adds one-drag polygons.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
