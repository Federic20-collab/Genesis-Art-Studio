<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 126 · Copy editable artwork between drawings

Reuse selected paths in the same window with Ctrl+C and Ctrl+V.

## Reuse a detail

1. Select the objects with **Edit** (**V**) or the Objects panel. Press **Ctrl+C**.
2. Keep the same Studio window. Save your work and open a different drawing, or stay in this one.
3. Choose the destination layer. Press **Ctrl+V**. Studio selects the pasted paths in their original drawing coordinates. Move them together or press **Ctrl+Z** to undo.

**Ctrl+D** still duplicates with a small offset. **Ctrl+Shift+V** still saves a version of the drawing.

## What travels

Path geometry, names, pressure samples, gradients, colors and the order within the selection travel together. Copies receive IDs in the destination drawing. Group names gain independent suffixes and shared paint coats receive fresh numbers. A single copied curve can paint separately. The primary selection follows the corresponding copy.

The paths go to the front of the active layer, including when copied from several layers. The destination supplies visibility, blending, clipping and masking. To preserve an entire folder or mask structure within one drawing, duplicate that folder or layer.

## Boundaries

The clipboard stays in this window’s memory. Text fields keep their normal Windows shortcuts. Copy does not write to the system clipboard or send paths to Live. Closing Studio discards the copied set. Saving the destination includes the pasted artwork as usual.

A failed copy leaves the previous snapshot available. Insufficient capacity, a protected layer or a set that cannot fit leaves the drawing unchanged. [Workspace tests](../tests/workspace_tests.d) cover those cases and a 1,024-path paste. [Document tests](../tests/document_tests.d) check an editable round trip.

## Next check

A smaller target page can reject a paste at the original location even when the artwork itself fits. Add a way to paste around the pointer with one shared translation and visible feedback at page edges. [Phase 127](PHASE-127.md) adds Cut and Paste at Pointer with single-step Undo for each operation.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
