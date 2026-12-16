<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 144 · Preview a custom repeat grid

Set exact counts and signed distances between copies. Review the real paths before committing the grid.

## Set a step

Select artwork and choose **F1 → Repeat selection → Custom grid**. The first cell is the original. For a three-column, two-row grid, enter **3** and **2**. Set **X step** to 120 and **Y step** to 85. Each repeat moves the source by those distances in drawing pixels.

The step includes the size of the source. A 100 px wide shape and a 120 px step leave a 20 px gap. Smaller steps can overlap the artwork. Use a negative number to go left or up. A direction with only one cell needs no step.

Each input change redraws the preview. If a number is invalid, an anchor crosses a page edge or the total exceeds capacity, Studio shows the original drawing and disables Apply. **Escape** cancels. **Enter** applies a valid grid. **Ctrl+Z** removes the entire grid of new paths.

[Dialog checks](../tests/expression_tests.d) cover fractional input, disabled controls and the preview history boundary.

## Next check

An assistant should be able to request the same patterns with explicit source IDs and receive the new IDs in repeat order. Check large replies and revision conflicts. [Phase 145](PHASE-145.md) adds revision-checked grid and ring operations with copy IDs.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
