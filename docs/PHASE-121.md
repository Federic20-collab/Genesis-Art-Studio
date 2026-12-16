<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 121 · Faster selection through overlapping outlines

Reach artwork beneath several hollow shapes with less pointer work.

## Selection behavior

Choose **Edit** (**V**) and click inside several overlapping unfilled outlines. You can still select the filled object below. A painted border close to the pointer takes priority in stacking order. The existing controls retain priority over the body of a path.

## Edge checks

The [contour picker](../source/studio/contour.d) uses all four control points to bound an edge. A curve on one side of the pointer can be skipped if its entire control hull stays outside the hit radius. When checking a fill, the horizontal ray can cross a curve on the right several times. Pairs of crossings cancel, so the two endpoints determine whether the edge changes the inside or outside result. Nearby edges keep the original sampling density. The same calculation applies to mask and clipping coverage.

## Measurement

On 16 December 2026 a synthetic [capacity test](../tests/capacity_tests.d) measured a click through 1,023 nested rectangular outlines to the filled box beneath them at 4× zoom. The Phase 120 picker took 10,904 microseconds per click. Phase 121 took 62 microseconds on the same PC. The test warms up once and reports the median of five batches of three clicks. This particular arrangement lets the picker reject almost every edge. Clicking near many painted borders will require more work.

The [shape test](../tests/shape_tests.d) checks 14 points on four shapes with four zoom levels, three radii and both fill settings. It compares all 1,344 answers to exhaustive sampling, including an oval, a crossing path, a two-node shape and a rectangle.

## Next check

An opaque foreground shape can still hide an editable part. Add a way to step through the objects under the pointer while retaining mask, lock and clipping rules. [Phase 122](PHASE-122.md) adds direct access to an editable object beneath an opaque foreground shape.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
