<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 105 · Compare a new expression before applying it

Choose an expression in Studio and see it beside the original without saving or editing the drawing.

## Make an iris preset in Studio

1. Open a copy of [Lagoon Variants](../art/eye-001/Lagoon-Variants.genart). Press **Ctrl+Shift+M** or choose **Layers → Folders → Combine variants…**.
2. Select **Amber** for **Iris**. Leave **Wing** on **Keep current**. Click **Compare**.
3. Review **New expression** on the right. To reuse just the iris choice, choose **File → [Save compared expression as…](PHASE-104.md)**. The preset leaves the wing alone, even if you switch wings later.
4. Click [Apply](PHASE-103.md) on the right to adopt the chosen layers or **Close** to leave the drawing as it is.

You can also compare an explicitly selected base that is already visible. This lets you save just one current choice. For an immediate change, **Apply** remains the default in the dialog. **Ctrl+Z** undoes a change in one step.

## Availability

Choose at least one base to enable the buttons. Keep current excludes the folder from the proposal. Only eligible, unlocked variant folders appear. If another comparison is open, close it before starting a new one. Widen Studio or hide Objects with **F3** if the panes do not fit. Apply remains available without a second pane.

## Verification

The build creates a hidden native dialog with eight folders. It checks the starting selections, disabled buttons, one choice, an unavailable comparison, cancellation and all eight choices. It verifies that seven unrelated folders survive a single choice, a comparison adds no Undo step and one Undo reverses the combined edit. A locked folder drops out of the chooser.

## Next check

A preset reproduces choices but cannot show a reviewer the art outside Studio. Export the right pane as an ordinary PNG without applying it. Compare the pixels with the applied result and verify that the working drawing stays untouched. [Phase 106](PHASE-106.md) exports an image directly from the comparison pane.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
