<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 127 · Cut and paste at the pointer

Move editable artwork to a different part of a drawing, including a smaller destination page.

## Move a set

Select a set, then press **Ctrl+X** to cut or **Ctrl+C** to copy. To place it in a different drawing, save any changes you want to keep and open the destination in the same Studio window.

Point at the desired center on the main page and press **Ctrl+Alt+V**. Studio selects the pasted set on the active layer. Each paste is one Undo step. Cutting is a separate step. **Ctrl+Z** can restore the cut in the source while it is still open. Restoring it leaves the copied set available.

**Ctrl+V** pastes in the original coordinates. **Ctrl+Shift+V** saves a version as before.

## Placement

Studio measures the combined path bounds, excluding stroke width. Near a page edge it moves the entire set just far enough to keep the paths inside. Handles, gradients and spacing travel together. The status shows when the requested center had to move. A stroke can still extend beyond the page by its thickness.

The [workspace checks](../tests/workspace_tests.d) cover a destination smaller than the original coordinates, an oversized set, a failed cut and an absent pointer. A rejected operation leaves the previous clipboard available. The [private clipboard rules](PHASE-126.md) still apply.

## Next check

A copied detail can supply useful paint even when its geometry is different. Add a way to transfer appearance alone and protect the destination paths, identities and layers. [Phase 128](PHASE-128.md) adds appearance transfer between compatible paths.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
