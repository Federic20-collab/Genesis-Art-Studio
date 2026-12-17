<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 221 · Measure the visible silhouette

Read `pixels` in a [scene comparison](PHASE-220.md). Studio fits the whole transparent page at the upper left of a 128 × 128 square. A cell belongs to the silhouette at alpha 128 or higher. `silhouetteIoU` is the area shared by the two silhouettes divided by their union. It is empty when neither reaches the threshold.

`changedCells` includes color and coverage. Check its document region at full size. Opaque background shapes can conceal contour changes. Hide background layers on a working copy or compare [isolated previews](PHASE-154.md) to investigate.

[Previous](PHASE-220.md) · [Next](PHASE-222.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
