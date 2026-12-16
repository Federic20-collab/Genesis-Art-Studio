<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 100 · Compare a saved expression before applying it

Choose **File → Compare saved expression…** or **Layers → Folders → Compare saved expression…** and open a `.gaslook` preset. The right pane shows the result on a snapshot of your current drawing, including unsaved edits. Your drawing stays editable on the left.

## Try the included preset

1. Open [Lagoon Variants](../art/eye-001/Lagoon-Variants.genart). Choose **File → Compare saved expression…**, then select [Amber Lift](../art/eye-001/Amber-Lift.gaslook).
2. The blue version stays on the left. The amber iris and raised wing appear on the right. Pan or zoom on the left to inspect the same detail on both sides.
3. Choose **File → Apply compared expression** or the matching command in **Layers → Folders**. **Ctrl+Z** reverses both switches together. Press **Ctrl+S** to save any changes you want to keep.

Use **Close** above the reference or **Ctrl+Shift+F11** to dismiss it. The preview by itself adds no Undo entry. If the window is too narrow, close the Objects panel with **F3** or widen the window.

## What stays fixed

The right side keeps the artwork and choices from when you opened the preset. Applying the preview uses those choices without rereading the file. It keeps any later paint or geometry edits on the left. If names or IDs no longer match, or a target becomes locked or invalid, Studio leaves every folder alone. Reopen the preset to refresh the snapshot.

Use [Compare saved drawing](PHASE-083.md) to review changes with **F12** or restore individual paths. Use [Ctrl+M](PHASE-099.md) for a direct preset change without comparison.

## Windows verification

The background renderer sampled distinct colors in the working and preview panes at 96, 144 and 192 DPI. The editable Lagoon test kept the selection and revision during preview, rejected a locked folder, and preserved a subsequent paint edit after Apply and Undo. A separate command check supplied filenames in place of interacting with the visible picker. It verified cancellation, a renamed layer, the stored comparison name and an unchanged drawing path.

## Next check

An assistant can currently apply a combination but cannot inspect its appearance without changing the drawing. Test the same choices in a read-only PNG preview and verify that the revision, active layers and Undo history remain untouched. [Phase 101](PHASE-101.md) adds this preview to Live and the read-only bridge.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
