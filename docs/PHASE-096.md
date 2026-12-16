<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 096 · Switch between expression variants

Use a folder for alternatives that should appear one at a time. For example, put the open and closed versions of an eye on two independent layers in an **Expression** folder. Keep the shared face outside the folder.

1. Open **Layers** with **Shift+F3**. Select the first alternative and choose **Folders → New folder from layer…**.
2. Use **Include layer above** or **Include layer below** to add the other alternative. Include the clipped shading attached to each one.
3. Select the base layer you want to see, even if its eye is off. Choose **Folders → Show only this variant**. To switch, select another base and repeat.

The command shows the folder, turns on the chosen base and hides the other independent bases. Any visible clipped shading follows its base. Mask and clipped row switches keep their own settings. The command leaves the other folders, opacity, colors and layer order alone.

## Undo and save

**Ctrl+Z** restores the whole previous combination of layer eyes and folder visibility. Repeating an already active choice adds no history entry. Saving the drawing stores the result using ordinary layer visibility, so there is no new drawing format.

If the command is unavailable, check for at least two independent base layers, a complete clipping stack inside the folder and no locks on its rows or objects. Select the base of a clipped stack. A checked command indicates the active choice.

## Live

Inspect `studio_layers` first. Use `studio_layer` with `action` set to `show-only`, the target base's `layer` ID and the current `revision`. An accepted change saves immediately in one step. The [Live command](LIVE.md) uses the same checks. A mask or clipped child cannot be the target.

## Windows verification

On 16 December 2026 Windows render tests checked the pixels of a masked base, a clipped highlight and an alternative with a bypassed mask. A single Undo restored the previous layer combination. Redo restored the serialized result. Repeating a choice left the revision alone. The tests rejected a locked object, each locked member row and clipping across either folder edge. The assistant switched both ways, checked the saved file on a repeated request and preserved six unrelated rows. These checks exercised the editor and bridge directly without opening a desktop menu.

## Next check

Selecting a layer and reopening the menu for every comparison interrupts drawing. Try stepping forward or backward through variants in a folder, including from the keyboard. Check wraparound, active layer selection, one-step Undo and the same behavior on a collapsed folder. [Phase 097](PHASE-097.md) adds keyboard, menu and Live stepping through alternatives.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
