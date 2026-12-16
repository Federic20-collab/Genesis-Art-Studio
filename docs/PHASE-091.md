<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 091 · Render a detail without processing distant paths

Use [Export PNG region](PHASE-051.md), export a [view pack](PHASE-090.md) or request a Live preview of part of the drawing. Studio can now skip the work of constructing paths that fall safely outside that region. The change is automatic.

A curve can enter the crop even when its endpoints do not. Studio checks handles and stroke width as well. Filled shapes keep all their anchors and handles in the test. Closed outlines still go through the renderer because a sharp join can reach beyond the curve. Mask rows, clipped layers and shared ink keep their original order.

## Where the change helps

Expect the largest difference when zooming in on a small detail through Live or exporting individual views of a busy drawing. A full-page export still processes the complete scene. Page size and file limits are unchanged.

## Windows verification

On 16 December 2026 a background host repeated strokes from the registered Lagoon Prism sample in memory up to 512 objects. The 3200 × 3200 test page had artwork in its first two columns and blank space in the other two. With one warm-up and three measured runs per build, the median four-column ZIP time went from 129.28 to 112.67 ms. The median time per 192 × 192 Live-style preview went from 9.37 to 5.52 ms over batches of 16. All PNG, layout and placement bytes matched across builds. The producer version in `Origin.json` changed. These local timings depend on drawing content and hardware. Additional boundary tests covered wide strokes, handles, a clipped child and reveal and hide masks at 1.5×.

## Next check

Figure guides align the body across views. They leave the placement of the eyes, nose and mouth to repeated manual measurements. Try adjustable face guides within the first head unit and verify that the same heights appear in the working and comparison views without changing artwork or exported pixels. [Phase 092](PHASE-092.md) adds adjustable face levels and tests both panes.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
