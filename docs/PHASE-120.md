<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 120 · Faster redraws when zoomed in

While you draw or pan, each view skips artwork whose ink cannot reach that part of the screen.

## What stays visible

Studio checks the control hull of a path against the visible area. Open curves receive extra space for thick ends and pressure. Closed shapes with outlines always reach Direct2D because their corner joins can extend beyond the control hull. Interactive views keep 16 extra display units for antialiasing and selection edges. Exports retain their own two-pixel margin.

The reference pane uses its own geometry cache and local viewport, including when both panes display the current drawing. The pane translation is applied separately. The [rendering code](../source/studio/ink.d) preserves coat boundaries, layer order, clipping groups and masks. Skipping a path affects only screen rendering.

## Measurement

On 16 December 2026 the Windows [workspace test](../tests/workspace_tests.d) painted a 960 × 688 software surface at 96 DPI with 1,024 gradient boxes. At 6× zoom the centered view skipped 1,008 paths. Alternating between two centers took **5.07 ms per frame** when submitting the whole drawing and **1.04 ms** with viewport filtering. These are medians of five batches of six frames per mode after a warm-up batch. They include the editor controls and exclude pixel readback.

The test compares every pixel of independent full and filtered frames. It pans a selection, opens a second pane, changes the center, checks a wide edge stroke and applies both mask modes with the mask offscreen. Each comparison drops any blended bitmap before repainting. Timing depends on the drawing and hardware. Results for this software surface do not measure display refresh, tablet latency or GPU performance.

## Next check

An empty-space click can still test every curve even when only a few paths are near the pointer. Measure candidate rejection before expensive hit tests and verify that wide strokes, handles and filled shapes remain selectable. [Phase 121](PHASE-121.md) speeds up selecting artwork beneath nested outlines. Device timing still depends on the drawing and hardware.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
