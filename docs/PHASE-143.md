<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 143 · Repeat around the pointer

Arrange copies in a circle, with each detail and its shading turned about the same center.

## Make a circular arrangement

Select the original shape or group. Point at the intended center on the canvas. Press **F1 → Repeat selection** and choose a count **around pointer**. The first position is the original. The next positions follow clockwise. With **Shift+G** active the center follows the nearest grid intersection.

Each path turns with the arrangement. A highlight above the center will point right after a quarter turn. Gradient axes, handles and groups follow. If one path would leave the page the entire operation is cancelled. Choose a pivot closer to the artwork or make the source smaller.

The [geometry tests](../tests/mirror_tests.d) cover gradient handles, page limits and Undo. The [workspace tests](../tests/workspace_tests.d) use a snapped opening point.

## Next check

Presets provide quick arrangements, but a precise offset and arbitrary row count are still missing. Let the artist preview a custom grid and cancel without changing history. [Phase 144](PHASE-144.md) adds a preview with exact row, column and step controls.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
