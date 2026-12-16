<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 149 · Insert editable paths from a file

Reuse a saved detail on the current layer while keeping the open drawing, clipboard and source file independent.

## Bring a saved detail into a drawing

Choose a visible, unlocked destination layer. Press **F1 → Insert paths from file** to keep the original drawing coordinates. To place the center at a particular spot, point at the page and use **F1 → Insert paths here**. Choose a [saved detail](PHASE-148.md). The paths are selected together. **Ctrl+Z** removes the entire insertion.

The insert command uses a single visible, editable layer with normal blending and full layer opacity. For a layered drawing, first save the paths you want to reuse as a separate detail. No hidden or locked paths are imported. Studio checks the page and object limit and cancels an insertion it cannot fit. Near an edge it can shift the entire set inward.

The source file and the private Studio clipboard stay untouched. Each insertion receives new IDs and independent groups. [File checks](../tests/expression_tests.d) exercise both placements, ID collisions, a rejected layered drawing and Undo.

## Next check

An artist can now keep an editable detail. Add direct transparent PNG and SVG exports of that same isolated set, and check that other artwork cannot appear in the export. [Phase 150](PHASE-150.md) adds PNG and SVG exports of selected paths.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
