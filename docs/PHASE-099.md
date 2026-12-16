<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 099 · Save and recall expressions

Save a combination of layer choices once and switch back to it while drawing. For example, combine **Blink** in Eyes and **Smile** in Mouth, then name the file `Blink and smile.gaslook`.

## Try the included drawing

Open [Lagoon Variants](../art/eye-001/Lagoon-Variants.genart). Use **Ctrl+M** to apply [Amber Lift](../art/eye-001/Amber-Lift.gaslook). The two folders switch from **Lagoon blue** and **Relaxed** to **Amber** and **Lifted**. Before saving, press **Ctrl+Shift+F11** and choose the same drawing to compare both versions. If the Layers panel is open, close it with **F3** for more room.

![The current amber iris and lifted wing on the left beside the original blue iris and relaxed wing on the right](Studio-099-Review.jpg)

The [project walkthrough](../README.md#try-a-saved-expression) includes direct downloads for both files. Use **Ctrl+Z** to undo both changes together.

## Save a combination

1. Use **Ctrl+Shift+M** to [combine variants](PHASE-098.md), or switch the layer eyes yourself.
2. Open **Layers** with **Shift+F3**. Choose **Folders → Save shown variants as…**.
3. Pick a location and name the expression. Saving the preset leaves the drawing and its Undo history alone.

Studio records every eligible folder with exactly one base layer switched on. A folder needs at least two independent bases, no locked layers or objects, and complete clipping stacks. Collapsing a folder in the panel is fine. Hidden folders and folders with zero or several bases switched on are skipped. If no folder qualifies, Studio leaves the file picker closed.

## Recall a combination

Press **Ctrl+M** or choose **Folders → Apply saved expression…** and select the file. Studio shows each recorded folder and its chosen base, hiding the other bases in that folder. Masks and clipped shading keep their own switches. Folders absent from the preset stay as they were.

**Ctrl+Z** restores the whole previous combination. Canceling the picker or recalling an expression that is already visible adds no Undo entry. Use **Ctrl+S** to save a changed drawing.

## What travels with the file

The filename gives the expression its name. The file contains up to eight choices in plain UTF-8 text. Each choice includes a layer ID and the exact folder and layer names. It contains no artwork or drawing path. The drawing remains usable without the preset.

Reordering layers is fine. If a selected layer or its folder has been renamed, the ID is missing, or a folder has become locked or ineligible, the entire recall stops. Correct the mismatch or save a fresh preset. Use presets with the intended drawing or its copies. Two drawings with identical IDs and names can match even when their artwork differs.

## Windows verification

On 16 December 2026 the Windows tests saved two choices with spaces and accented text, skipped a hidden folder and one with multiple visible bases, and restored the two choices in one Undo step. Reordering preserved the matches. Changing a recorded ID, layer name or folder name blocked recall. A lock in the second folder left the first untouched. Invalid files and stale saves left the previous data intact.

A separate background check exercised the save and apply commands with all eight folders, including cancellation, repeated recall, the suggested filename, the extension filter and the overwrite flag. This check supplied the filename in place of interacting with the visible Windows picker. The drawing format and all 49 assistant tools passed their existing tests.

The example was also checked in the visible Windows editor. The native **Apply saved expression** picker loaded the supplied preset, and **Compare saved drawing** showed both versions side by side. One Undo restored the saved state. The original Lagoon and Amber Orbit drawings remain unchanged.

## Next check

Exact names protect against applying a saved choice to a replacement layer. They also mean a renamed expression layer requires saving a new preset. Revisit matching if artists need to carry existing presets across a drawing reorganization. [Phase 100](PHASE-100.md) adds a visual comparison before applying a matching preset.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
