<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 184 · Keep tangents and color aligned

When a shape bends, each handle moves with the tangent at its own anchor. Moving a handle as an independent point can break a smooth join. Both gradient endpoints follow the deformation separately. Flat fills, line weights and path identifiers stay intact.

## Check the result

Inspect the join between two curves and the direction of a sleeve highlight. The result remains editable cubic geometry. A two-point gradient stays straight even on a curved surface. Adjust it after applying if needed.

[Previous](PHASE-183.md) · [Next](PHASE-185.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
