<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 142 · Tile artwork across the page

Build a grid of editable details from one selection, optionally filling the available page to the right and below.

## Make a sheet of details

Place the original near the upper-left corner. Select its parts, press **F1 → Repeat selection** and choose a grid. The original occupies the top-left cell. All other cells become the new selection.

**Fill right and down** includes only whole cells that fit to the right and below. A fixed grid step sets the gap. Otherwise the gap is 16 drawing pixels. The calculation uses path bounds, so thick outlines can extend outside the last cell. The command leaves the drawing alone if there is no space or if the result exceeds 1,024 objects.

[Repeat checks](../tests/mirror_tests.d) verify the full object limit with a synthetic grid. [Workspace checks](../tests/workspace_tests.d) verify spacing and automatic counts.

## Next check

Some details follow a circle. Add repeated rotations about a chosen point while keeping gradients attached to their shapes. [Phase 143](PHASE-143.md) adds circular repeats around the opening point.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
