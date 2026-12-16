<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 113 · Match object sizes

Make related details the same size without moving their centers.

## Match the size of another path

1. Select the objects to resize with **V**. Shift-click the reference last.
2. Press **Ctrl+Shift+A** or choose **File → Align or distribute objects…**. Check the name and ID beside **Fixed**.
3. Choose **Match width**, **Match height** or **Match both dimensions**. Press **Ctrl+Z** to reverse the entire edit.

For example, match a 60-pixel highlight to an 80-pixel reference. Each side moves outward by 10 pixels. Matching width leaves the height unchanged. Matching both dimensions can change the proportions.

## What stays fixed

The reference stays in place. Each other path keeps its own bounding-box center. Handles and active gradient endpoints follow the resize. Outline thickness and colors stay as they were. Measurements use the actual path, excluding stroke width.

Choose at least two visible, unlocked paths outside masks. Each requested dimension must be nonzero on every path. A horizontal line can match a width. If any scale falls outside 0.001 to 64, an anchor leaves the page or a handle or gradient exceeds its limits, the entire edit is declined.

## Assistant editing

The writable [bridge](PHASE-009.md) accepts `studio_match_size` with `revision`, `ids`, `reference` and `dimensions`. Include the reference among the IDs. Choose `width`, `height` or `both`.

For example, `42 match-size 2 17 20 20 width` asks [Live](LIVE.md) to give path 17 the width of path 20 at revision 42. A repeated match leaves the revision unchanged.

## Windows verification

The selection and workspace tests checked cubic extrema, gradient coordinates, preserved centers, Undo, Redo and a failed last object. Live and the bridge checked a saved width change from 60 to 80, a zero-height request, stale revisions, a locked reference, paused editing and an unchanged repeat.

## Next check

Matching a reference needs an existing object of the right size. Test typing an exact width or height for an entire selection, preserving its proportions and center and rejecting an unsafe resize before it reaches history. [Phase 114](PHASE-114.md) adds an exact selection size preview and the corresponding assistant tool.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
