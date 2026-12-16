<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 148 · Save selected paths as a drawing

Keep an editable detail in its own file for reuse without switching away from the working drawing.

## Keep a reusable detail

Select one or more paths. Choose **F1 → Save paths as drawing** and give the file an unused `.genart` name. The working drawing stays open. Use **Ctrl+S** separately to save any changes to it.

The new drawing has the original page dimensions and one plain layer. It keeps the chosen paths in stacking order, their IDs, names, group names, geometry, paint, gradient and pressure. It excludes other paths, the layer hierarchy, layer opacity, masks, blending and clipping. The isolated paths can look different from the composite. Keep the original file for the complete effect.

Hidden paths, locked paths and mask rows cannot be included. Existing files are protected. [File checks](../tests/expression_tests.d) reopen the output, check the exact paths and verify the source history.

## Next check

Using the saved detail currently requires opening a second drawing and copying from it. Insert a saved single-layer detail directly into the active drawing without changing the clipboard. [Phase 149](PHASE-149.md) adds direct insertion with two placement options.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
