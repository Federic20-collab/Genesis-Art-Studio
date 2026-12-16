<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 159 · Half-pixel strokes and Live canvas sizes

Studio 0.159.0 keeps half-pixel line weights when fitting a drawing to a smaller canvas. Live now tells you when a valid replacement file has a different canvas size.

## Control a fine line

Select a path with **Edit** or choose a drawing tool. Hold **Shift** and scroll over **Width** to move in half pixels. With keyboard focus on Width, use **Shift+Left** or **Shift+Right**. Ordinary wheel and arrow changes are one pixel. The range is 0.5–96 px. The eraser keeps its integer diameter.

Choose **File → Resize canvas…** and enable **Scale artwork to fit**. A 3 px stitch becomes 1.5 px when the page is halved. Enabled outlines, including hidden artwork, round to the nearest 0.5 px. Quarter-pixel ties go up. The minimum is 0.5 px. A result above 96 px after rounding refuses the resize. Disabled outlines keep their stored width. Resizing without Fit preserves line weights.

For other ratios the nearest half pixel may differ from the ideal weight. For example, 5 px at one third scale becomes 1.5 px. Repeated resizes can accumulate rounding. Keep a master copy or use **Undo** to get back to the original. For a smaller image without changing editable paths, [export a sized PNG](PHASE-045.md).

## Compatibility

A drawing with any fractional line width uses `GenesisArtStudio 19`. Earlier readers cannot open it. Whole-width drawings still use the earliest suitable format from 1 through 18. Saving a half-pixel brush slot uses brush library format 2. A pending path with a fractional pen uses recovery format 3. Back up your work before switching to an older version.

Use the matching assistant bridge. For example, `studio_width` accepts `{"revision":42,"id":10,"width":1.5}` if the revision and path match. Live accepts `42 width 10 1.5`. Page dimensions and eraser sizes remain integers.

## Resolve a different page size

Live checks a replacement file before applying it. If the file is valid but would resize a populated drawing or a page with locked layers, Studio keeps the current drawing and reports **Canvas size differs**. Incomplete files keep their separate invalid-file warning. A pending local edit can pause inspection until the artist resolves it.

For a 2400 × 3200 page with a 4200 × 8000 replacement, `studio_status` returns the state `page-mismatch`, the current `canvas` and the proposed `incomingCanvas`. The wire reply ends in `canvas 2400 3200 incoming 4200 8000`. Both sizes remain visible until the conflict is resolved.

1. Save the open version under a separate name. Keep the incoming file intact.
2. Open the version you want to continue. Confirm its dimensions.
3. For an intentional expansion choose **Resize canvas…**, align **Top** and leave Fit off. In a resolved Live session the equivalent command is `REV resize 4200 8000 top` with the current revision. Inspect the result before further edits.

## Verification

The hidden test editor fitted a copy of [Mira](../art/mira-001/Mira.genart) from 2400 × 3200 to 1200 × 1600. Previously 112 of 269 enabled outlines rounded up by half a pixel. All 269 now hit their exact half weights. Disabled widths stayed unchanged. The fitted drawing saved and reopened. Undo and a separate twofold enlargement each restored the original scene.

The test compares isolated transparent crops. Each fitted PNG matched the original path rendered at 50% and the saved path after reopening. The last column counts pixels whose alpha differed from the former whole-pixel rounding.

| Path | Original width | Fitted width | Changed alpha pixels |
| --- | ---: | ---: | ---: |
| Near lash tips 2 (#98) | 5 px | 2.5 px | 65 |
| Thumb (#407) | 5 px | 2.5 px | 371 |
| Bag stitching (#204) | 3 px | 1.5 px | 733 |

A separate Live test rejected an external page change, preserved the incoming bytes and blocked a conflicting write. With the original baseline restored on the test copy, an explicit Top resize shifted all 559 objects 900 px to the right while keeping their vertical positions and styles. Undo and Redo each took one step.

## Next check

Keep the detailed path and file-size limits in the [capacity report](PHASE-158.md) under review. Test adjustable figure landmarks and pose guides on separate geometry before applying them to artwork. [Phase 160](PHASE-160.md) adds a separate, reversible pose guide and checks its movement on an original study.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
