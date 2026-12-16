<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 080 · Replace a color in the selection

Select an object, choose **Stroke** or **Fill** and press **Ctrl+Shift+K**. The same command is under **File → Replace color in selection**.

1. Check **Find**. The initial value comes from the active paint or the selected gradient stop. You can type a different color.
2. Enter a new value in **With** or click **Choose…** for the Windows color picker. Both text fields accept six hexadecimal digits with an optional leading `#`.
3. Check **Matching objects** and the live canvas preview. Move the dialog aside to see the artwork. Each preview starts with the original colors.
4. Choose **Replace** to apply the change. **Cancel** or **Esc** drops the preview. One **Ctrl+Z** restores the whole change.

## Try it on Lagoon Prism

On a working copy, select the large white reflection in the iris. Choose **Fill**, then press [Ctrl+K](PHASE-078.md) to select nine matching objects. Press **Ctrl+Shift+K** and enter `#ADECFE` in **With**. The white highlights turn pale blue. Other colors in the reflection keep their original values.

For a more limited change, select just the objects you want before opening the dialog. For a particular gradient stop, press **J**, choose the stop and use the replacement command directly or expand the selection first with **Ctrl+K**.

## What stays the same

Only exact matches in the chosen channel change. Fill includes every matching stop, even at zero opacity. Each object counts once. The command keeps other colors, opacity, gradient positions, handles, geometry and unselected objects. Disabled paint stays disabled. A mask or protected object in the selection prevents the operation.

Unchanged, incomplete and unmatched values disable **Replace**. Live reports a pause while a preview is open. Save your changes normally after applying.

## Windows verification

On 16 December 2026 a hidden Windows dialog test used the native controls with a separate Lagoon Prism copy. Replacing white with `#00AACC` previewed nine matches. Changing Find to `#B2F6FB` targeted just the middle stop of reflection 67. Invalid, overlong, empty and identical colors disabled Replace and restored the original preview. Committing and undoing the stop edit restored all 137 original objects. The renderer test also verified Cancel in Compare. The Windows color chooser itself was not exercised in this hidden test.

## Next check

An assistant can find matching objects but cannot yet replace just the matching paint in a single edit. Test explicit IDs, stale revisions and an invalid target before enabling exact replacement through Live and MCP. [Phase 081](PHASE-081.md) adds the revision-checked operation and tests both gradient kinds.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
