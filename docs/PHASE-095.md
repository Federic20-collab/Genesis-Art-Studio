<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 095 · Adjust the spacing between the eyes

Press **Ctrl+Shift+F8**. In **Front spacing**, enter a whole number from 1 to 99 and choose **Apply**. The two short marks on the violet eye line indicate the front eye centers. Left and right follow the page as you see it. Other views keep their eye height without the paired marks.

Spacing measures the distance between the marks as a percentage of the entire eye line. The default is 50%. On an 80-pixel eye line, 65% places the centers 52 pixels apart, 26 pixels to each side of the front axis. The line itself fits within one head unit and one column.

## Place a group of paths

Select the paths that make up one eye, press **A** and choose **Front · Left eye (horizontal)** or **Front · Right eye (horizontal)**. This moves the selection horizontally while retaining its height. Choose [Center on eyes](PHASE-094.md) to align the height separately. Each move has its own Undo step. Editing the spacing alone moves only the guide marks.

## Saved layouts and exports

**Ctrl+F8** saves non-default spacing in a version 3 [guide layout](PHASE-093.md), which needs Phase 095 or later. Older layouts start at 50%. With default spacing, the previous version 1 and 2 formats still apply.

When face guides are enabled, `Views.json` includes `eyeCenters` with `spacingPercent`, `leftX` and `rightX` in page coordinates. In a 3D pack, `model.eyeCenters` gives X offsets in meters from the front axis. Use the shared `face.eyes` height in the matching coordinate system. The spacing marks are metadata and canvas aids. The PNGs and wire mesh counts stay unchanged.

## Assistants

Request `studio_guides` with `{"eyeCenters":true}` for the two X coordinates and all three facial heights in one read. For [Live alignment](PHASE-062.md), use `left-eye` with `leftX` or `right-eye` with `rightX`. Pass the current revision, the intended IDs and the unrounded position. If the spacing changed, inspect again before deciding whether to move the paths.

## Windows verification

On 16 December 2026 Windows tests checked 1% and 99% spacing, invalid input, horizontal moves, Undo, stale requests and front-only marks on a four-column sheet at 96, 144 and 192 DPI. A hidden settings dialog accepted 91% and rejected 0%, 100% and 101%. The assistant moved a saved path to both fractional X positions without altering its height. An offline Blender 5.3.1 check verified the measured offsets in two exported records. At 65% spacing the offsets were ±59.8 mm for a 1,725 mm figure and approximately ±16.9912 mm on the narrow test sheet. No desktop menu or file picker was opened.

## Next check

Artwork for different expressions can share these guides but switching variants by hand requires several visibility changes. Try selecting a single visible alternative within a layer folder. Keep unrelated layers intact, protect locked artwork and restore the whole prior state in one Undo. [Phase 096](PHASE-096.md) switches a folder to one expression or color variant in one step.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
