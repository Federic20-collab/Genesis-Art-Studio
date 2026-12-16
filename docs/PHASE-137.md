<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 137 · Draw polygons in one drag

Place a triangle, diamond or many-sided outline and adjust each corner independently.

## Make a regular polygon

Choose **F1 → Shapes → Polygon**, then choose the number of sides. Hold **Shift** as you drag to put each vertex on the same circle. Release Shift to stretch the shape. Press **D** to draw around the initial point. **R** returns to the plain Box.

The drag box sets the construction ellipse. The first point is at the top, even on a reverse drag. A triangle leaves space near the bottom of the box. Use **V** to adjust the corners. The sixteen-sided preset uses all available anchors. Remove one before inserting a new point.

[Shape tests](../tests/shape_tests.d) check each choice against its radius and straight edges.

## Next check

A star needs alternating distances from the center. Check concave paths at the sixteen-node limit and confirm the gaps between rays remain unpainted. [Phase 138](PHASE-138.md) adds stars with four to eight tips.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
