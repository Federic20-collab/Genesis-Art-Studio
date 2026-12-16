<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 138 · Draw editable stars

Build a star or a four-point highlight with a single drag and keep every tip and recess editable.

## Make a highlight

Choose **F1 → Shapes → Star → 4 points**. Press **D** to start from the center, then hold **Shift** and drag to keep equal radii. Use **V** afterward to pull one point farther than the others or change the gradient. **R** returns to the plain Box.

The initial inner radius is 45% of the outer radius. The path alternates between tips and recesses. The corners follow the ordinary closed path rules for paint, masks and export. A star counts as one object and one Undo step.

[Shape checks](../tests/shape_tests.d) verify that a click in a gap misses the painted area for every preset.

## Next check

An artist currently has to cancel a drag to change a preset. Let the artist refine sides, rays or corners in the live preview without adding intermediate Undo entries. [Phase 139](PHASE-139.md) adds live shape controls and restores the settings on cancellation.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
