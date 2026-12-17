<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 181 · Preview and apply a selection

Use this for parts that should move as one piece, such as a sleeve, its seam and a colored cuff. Keep objects on the other side of a joint out of the selection.

## Try a reversible edit

1. Select the visible, unlocked paths together before entering Pose. Include any separate highlight or shadow that should travel with them. Exclude dedicated mask paths.
2. Open **Ctrl+Shift+F9** and select an [elbow, wrist, knee or ankle](PHASE-180.md). Choose **Bind** or press **Z**. Check the joint and selection count along the bottom.
3. Drag the joint. Zoom in on the seam, then press **F** to see the whole figure. **Ctrl+Z** and **Ctrl+Y** change the guide while the preview is open. Each preview uses the same original paths.
4. Choose **Apply** or press **Shift+Enter** after a valid change. This creates one drawing edit. **Ctrl+Z** in the drawing restores every changed path. **Ctrl+Y** restores the result. Inspect the visible guide separately because drawing Undo leaves it in its new pose.
5. To discard the artwork preview instead, choose **Cancel**, **Z** or **Esc**. **Hide** leaves Pose and drops the preview. Save a separate layout after ending the binding.

## Boundaries

The preview uses temporary memory. Invalid motion shows the unchanged drawing. The editor checks the selection, drawing revision, canvas and both bound joints before accepting. A selection that would put any anchor outside the page is rejected as a whole. A guide edit on its own cannot save the preview into the drawing. Applying the artwork is a local editor action. Save the new drawing normally.

This version moves all selected paths by one rigid transform. It preserves drawing order and identifiers and carries active gradient endpoints along with the contour. It does not infer a mask, attach unselected paths, blend across a joint or store a rig. Check for a gap or overlap at the join and compare the result with your original. See [Live](LIVE.md) for what an assistant can inspect.

[Previous · Limb frame](PHASE-180.md) · [Next](PHASE-182.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
