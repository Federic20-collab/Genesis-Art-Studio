<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 083 · Compare a saved drawing

Use **File → Compare saved drawing** or **Ctrl+Shift+F11**. Choose a `.genart` file. The file picker starts with the working filename if the drawing has one. Choose that file to see the last saved state alongside your unsaved changes, or choose [a version you kept earlier](PHASE-082.md).

- **Left** is your editable drawing. Pan and zoom here. Your tools, selection, Undo and Live edits still affect only this drawing.
- **Right** is a read-only snapshot of the chosen file. Its filename appears above the artwork. Both sides follow the same page coordinates, even if the pages have different sizes. The reference stays fixed when either file is saved again.
- **Shift+F5** shows both drawings in grayscale. **F4** temporarily shows just the working drawing. If the panes disappear in a narrow window, hide Objects with **F3** or widen the window.
- Click **Close** on the reference label or press **Ctrl+Shift+F11** again. Reopen to load a newer saved version. Switching to another comparison or opening a new drawing clears the reference.

The comparison stays local. It is separate from the saved artwork, PNG and SVG exports and the assistant’s view of the active drawing.

## A detail to compare

Open [Lagoon A](../art/eye-001/Lagoon-A.genart) and choose [Lagoon B](../art/eye-001/Lagoon-B.genart) as the saved comparison. Zoom in on the outer wing. Its tip is 90 canvas pixels higher in B. The remaining 136 objects match.

## Windows verification

On 16 December 2026 a background Windows renderer loaded Lagoon A and B, focused on the changed tip of object 100 and detected different pixels across the two panes. After accepting the B scene on the working side, all 2,496 sampled pixel pairs agreed. Undo restored A while the reference remained B. Separate workspace probes checked the two views at 96, 144 and 192 DPI and confirmed identical export bytes before and during comparison. The Windows file picker itself was not opened.

## Next check

On a complex sheet, small edits can be hard to locate even with both drawings visible. Test finding changed, new and missing object IDs in related versions. Keep hidden or locked artwork protected and make it possible to review the differences without changing the saved drawing. [Phase 084](PHASE-084.md) adds navigation by stable object ID and covers related versions and fully disjoint drawings.

[Compare columns](PHASE-071.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
