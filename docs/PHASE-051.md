<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 051 · Reuse the last PNG region

To export another version of a detail, press **Ctrl+R**, release Ctrl and press **R**. You can also choose **Reuse last region** in the lower-left corner of the framing view. Studio restores the rectangle over the current artwork. Press **Enter** to choose a filename and background.

## Make two versions of the same detail

1. Open [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart) and press **Ctrl+R**. Use **B** to [set the bounds](PHASE-050.md) to X 417, Y 185, width 640 and height 640. Apply the frame.
2. Press **Enter** and save a transparent PNG. Make any drawing changes you want in a working copy.
3. Press **Ctrl+R** again. The frame starts empty so you can also [draw a new rectangle](PHASE-049.md). Hover over **Reuse last region** to check the previous dimensions and coordinates.
4. Choose **Reuse last region** or press **R**. You can move the frame, change its size or press **R** again to restore the previous export bounds.
5. Press **Enter**, choose **PNG on white** and use a different filename to keep both versions. If the drawing is unchanged, the artwork lines up in both 640 × 640 PNGs.

## What Studio remembers

Studio remembers the four page coordinates of the last successful region export in this window. [Trimming](PHASE-048.md) may shrink the output PNG. Reuse restores the original rectangle, including any clear margins. Each export renders the artwork as it looks now.

- **Reuse last region** stays unavailable until a region export succeeds. Cancelling, a failed write or a trim with no visible pixels leaves the previous successful frame available.
- Drawing edits, zoom, pan, window resizing, Save and Save as keep the frame available. Full-page exports and [Live previews](PHASE-010.md) leave it alone.
- New, Open and Recover draft clear the frame even on a page of the same size. Changing the page dimensions clears it too, including a change through Undo, Redo or Live. Restoring the old page size does not restore the frame.
- The frame stays in memory. It never enters the drawing, Undo history or recovery file. Closing Studio clears it. The next export still asks you to choose its destination.

## Windows verification

On 16 December 2026, a 640 × 640 region of Lagoon Prism at X 417, Y 185 was exported at 100% viewing zoom. Trimming a different 88 × 79 rectangle with no visible pixels wrote no file. At 64.5% zoom, **R** restored the original frame. After cancelling a whole-page selection, the footer button also restored the iris. Both transparent exports matched the Phase 050 reference byte for byte. The original drawing and working copy kept their checksums. Reopening the same file disabled the button and **R** left the frame empty.

## Next check

A region currently exports at one PNG pixel per page pixel before optional trimming. A small detail may need a higher resolution for print. A useful next step is scaled region export from the original vectors. Compare a 2× render of a masked gradient against the matching Live preview and check the page limits before saving.

[Back to the guide](../README.md) · [Exact bounds](PHASE-050.md) · [Verification](TOOLCHAIN.md)
