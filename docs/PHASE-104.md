<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 104 · Save a compared expression for later

Keep the expression on the right as a reusable `.gaslook` file while leaving the working drawing on the left alone.

## Keep a suggestion without applying it

1. Open a [saved expression](PHASE-100.md) or an assistant’s [Live proposal](PHASE-102.md). Leave the comparison visible.
2. Choose **File → Save compared expression as…** or **Layers → Folders → Save compared expression as…**. Pick a name such as `Amber iris.gaslook`.
3. Click **Close** in the comparison pane. The drawing keeps its current layers. To use the preset later, press **Ctrl+M** and select it. You can also compare it again first.

The command writes a small file containing layer IDs, folder names and layer names. Keep the matching drawing with it. An expression contains no paths or pixels. The assistant does not choose a destination.

## Which choices are saved?

With [Lagoon Variants](../art/eye-001/Lagoon-Variants.genart), suppose the proposal picks only layer 3, **Amber**, in **Iris**. The right pane also shows the current wing. Only **Iris** goes into the file. Applying it leaves **Wing** relaxed or lifted, whichever is active at that time.

To capture all eligible folders from the left side instead, use **Layers → Folders → Save shown variants as…**. Both commands use the same [preset format](PHASE-099.md). Neither changes the drawing path, selection or Undo history.

If the proposed layers have been renamed, removed, moved out of their folders or locked, resolve the change and compare again. Cancelling the save leaves the pane open.

## Verification

The native test saved one base, reloaded it with each wing position and checked that a duplicate choice or a hidden base could not overwrite the valid file. A background file-dialog check verified the suggested filename, overwrite prompt flag, cancellation, a locked layer, a renamed layer and the unchanged drawing path.

## Next check

The manual combination dialog still applies its choices immediately. Let the artist compare a new combination before deciding to apply or save it, and verify that untouched folders stay out of an explicitly partial proposal. [Phase 105](PHASE-105.md) adds Compare to the manual chooser.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
