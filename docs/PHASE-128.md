<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 128 · Paste the appearance of a path

Give several shapes the same shading or reuse a line’s pressure and taper while keeping the destination paths intact.

## Borrow a style

1. Select the source path and press **Ctrl+C**. If you copy several paths, the primary selection supplies the appearance.
2. Select the destinations. Use only closed shapes for a shape source or only open curves for a curve source.
3. Press **Ctrl+Shift+B**. **Ctrl+Z** restores all affected destinations in one step.

The source can come from another drawing in the same window. Names, groups, object IDs, geometry, paint coat numbers, layers and stacking order stay with their destinations.

## How the paint fits

A shape passes on its outline, width, colors, opacity, fill and gradient. Both gradient handles keep their relative positions within the path bounds, including handles beyond the edges. A radial gradient stays radial. A solid source replaces a gradient with solid paint. To change only the stops of existing gradients use [Match shading](GUIDE.md#editing-gradient-stops).

An open curve transfers stroke settings, pressure samples and taper range, including the remaining interval of a cut line. The centerline and its control handles stay fixed.

## All or nothing

Studio leaves the whole set alone if any target has a different kind, is hidden or locked, belongs to a mask, or cannot hold the gradient. Applying the same appearance twice creates no extra history entry. [Selection checks](../tests/selection_tests.d) and [clipboard checks](../tests/workspace_tests.d) exercise these cases with linear and radial fills and pressure-sensitive curves.

## Next check

An assistant should be able to apply this operation to named drawing objects without seeing the private clipboard. Validate a separate source ID and the complete destination set against the expected Live revision. [Phase 129](PHASE-129.md) adds that operation to Live and the writable assistant bridge.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
