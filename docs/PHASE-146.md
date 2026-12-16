<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 146 · Measure and position a selection

Read the exact path bounds and position a selection from its center or upper-left corner. Preview the move without changing the saved drawing.

## Read the dimensions

Select one or more editable paths outside mask rows. Choose **F1 → Measurements and position**. Width and height describe the combined path bounds in drawing pixels. Stroke thickness and zoom have no effect. The displayed values use up to six decimal places.

## Place a detail

Enter **X** and **Y** to position the upper-left corner. Select **Use center** to work from the midpoint of the same bounds. For example, on a 1600 × 1000 page set the center to X 800 and Y 500. Switching the reference point preserves a valid preview.

Editing only one axis keeps the original unrounded coordinate on the other. Invalid numbers or placements show the original drawing. **Enter** applies a valid move, **Escape** cancels, and **Ctrl+Z** undoes a move in one step.

[Windows dialog tests](../tests/expression_tests.d) cover the measurements and coordinate precision.

## Next check

An assistant needs the same measurements and position controls for a set of IDs. Check that inspection is available read-only and a stale move leaves the drawing alone. [Phase 147](PHASE-147.md) adds read-only measurements and revision-checked placement.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
