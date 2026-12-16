<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 125 · Draw a shape from its center

Start at the center of an iris, a circular guide or a box and draw outward in both directions.

## Place a center

Choose **Oval** (**O**) or **Box** (**R**). Press **D** to switch from corner to center. Press on the intended center and drag outward. Hold **Shift** to make a circle or square. The temporary crosshair marks the press point. Hold **Ctrl** at the start to draw on top of existing artwork.

Press **D** during the drag to compare the two origins. You can return to the original corner without losing your press point. The mode stays with Box and Oval until you toggle it again or load a drawing.

## At an edge

Both sides stop at the nearer edge to keep the center fixed. Each axis is limited independently before the square constraint. A center directly on an edge gives no room for one dimension. Releasing a flat shape discards it.

The result is an ordinary editable four-node path. The temporary marker disappears when you finish and stays out of exports. [Shape checks](../tests/shape_tests.d) cover reversed drags, limiting, toggling, a zero-width result, Cancel and history. The [workspace check](../tests/workspace_tests.d) samples the painted center during and after a drag.

## Next check

An artist can duplicate a centered shape within one drawing but still needs a way to reuse a selected set in a different drawing. Check an in-memory copy that keeps exact geometry and assigns fresh identities. [Phase 126](PHASE-126.md) adds in-memory transfers of editable paths between drawings.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
