<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 133 · Snap drawings to the grid

Place new paths, shapes and curve ends on visible grid intersections while keeping freehand lines smooth.

## Place a detail

Press **Shift+G**. The toolbar reads **Snap**. Start a Box, Oval, Curve or Path and move toward the nearest intersection. An edge of the page also counts as a target. To close a Path you can click near the first anchor or snap back to it. Press **Shift+G** to keep the grid and return to free placement. **G** hides it and turns snapping off.

The grid follows zoom. The initial press still picks existing artwork normally. Hold Ctrl when starting a shape over existing ink. On a Curve or a subsequent Path anchor, holding **Shift** prioritizes the [angle constraint](PHASE-123.md). The [center switch](PHASE-125.md) also works with snapped starts.

Freehand Pencil and Eraser input remains continuous. [Shape checks](../tests/shape_tests.d) exercise the drawing paths and Undo.

## Next check

Moving an existing anchor or detail still uses free placement. Check grid moves with the pointer slightly off the anchor and keep sets together at page edges. [Phase 134](PHASE-134.md) uses the actual grip and a shared selection translation.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
