<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 106 · Export the comparison as a PNG

Keep a picture of the right-hand drawing without applying a change or switching files.

## Keep an image of a proposal

1. Open a [manual expression comparison](PHASE-105.md), a [Live proposal](PHASE-102.md), a [saved expression](PHASE-100.md) or a [saved drawing](PHASE-083.md).
2. Choose **File → Export right pane as PNG…**. Under **Save as type**, choose **Transparent PNG**, **PNG on white** or **Trimmed transparent PNG**.
3. Pick a destination. Studio suggests a separate name ending in ` - Comparison.png` when the drawing has a name and the path has room. The comparison remains open.

The PNG contains the full pinned artwork in its original colors. Zooming, switching the display to grayscale, panning or changing the left drawing does not change this snapshot. The checkerboard, guides, controls and comparison title stay out of the image. Trim removes transparent margins. An empty trim leaves the destination alone.

**Ctrl+E** still exports the working drawing. To keep editable layer choices, [save the compared expression](PHASE-104.md) and keep the matching drawing. The comparison export is available for a pinned document. The paired column and grayscale views do not pin a separate document.

## Verification

The build exported Lagoon Variants before and after applying the amber iris and lifted wing. All three PNG modes matched byte for byte. Selection, revision, layer settings, history and the saved project stayed unchanged during comparison export. A 317 × 193 reference kept its own dimensions after the editor switched back to a larger drawing. A separate dialog test checked the filter, suggested name, overwrite prompt flag and cancellation.

## Next check

The comparison workflow now covers inspection, saving and PNG export. For alternate palettes, test a hue rotation on selected artwork with gradient stops. It should preserve opacity, keep neutral colors unchanged and reverse in one Undo step. [Phase 107](PHASE-107.md) adds hue rotation for selected artwork.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
