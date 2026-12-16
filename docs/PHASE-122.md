<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 122 · Select through overlapping artwork

Point to a stack of painted objects and step through the editable parts underneath.

## Pick a part without moving it

1. Choose **Edit** (**V**) and move the pointer over the overlap. You do not need to click.
2. Press **Q**. With no selected part under the pointer, Studio starts at the front. Each press goes one object deeper and wraps at the back. **Shift+Q** works in reverse.
3. Check the position, object ID and name in the status bar. Use **Shift+F** to frame the selection. You can also move the object with **Ctrl+arrow**.

The command replaces a multi-selection with one object. If a primary object is already under the pointer, the next step starts from it. Moving the pointer changes which objects qualify. Empty space keeps the current selection.

## Visibility and editing

The [ordinary picker](../source/studio/editor.d) applies the same fill, outline, lock, mask and clipping rules here as for a click. A fully opaque object in front does not prevent you from reaching a lower object. An active mask limits the command to its own editable shapes. The command leaves the active layer and drawing order alone. It adds no Undo step and creates no Live edit.

Use the main canvas. Preview, picking a color, an active drag and the Navigator take precedence. Repeated key-down messages from holding Q do not race through the list.

## Verification

The [workspace tests](../tests/workspace_tests.d) exercise a full drawing of overlapping paths, long IDs, both directions, wraparound and the position readout. They verify the selected style, drawing contents and history. The [document tests](../tests/document_tests.d) exercise clipping and mask focus.

## Next check

Drawing straight axes and diagonals by eye still takes repeated point adjustments. Check a temporary angle constraint for new Curve strokes, including starts close to a page edge. [Phase 123](PHASE-123.md) adds temporary 15° drawing constraints for Curve and Path.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
