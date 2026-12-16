<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 082 · Save a copy

Before trying a different outline or palette, use **File → Save a copy** or **Ctrl+Shift+V**. Studio suggests a new name using your local date and time, for example `Lagoon Prism - 2026-12-16 123000.genart`. Choose a folder and edit the name if you like.

The copy includes all completed edits, even if the working file has a star. It includes the canvas, layers and editable objects. Finish an open Path first. Your selection, view, Undo history and Live session stay with the open window. They are outside the saved drawing.

| Command | What happens after saving |
| --- | --- |
| **Save** · Ctrl+S | The active drawing is up to date. |
| **Save as** · Ctrl+Shift+S | You continue working under the chosen name. Enable Live again for that file. |
| **Save a copy** · Ctrl+Shift+V | You keep working on the original. Its name and unsaved state stay as they were. Live stays attached to the original. |

Choose an unused name. Studio refuses to overwrite a file with this command. If the drawing is untitled, the proposed name begins with `Untitled` and the working canvas stays untitled. After a successful copy, **Ctrl+S** still saves the working drawing.

Use **File → Open** to work on a version later. Keep private drawings outside the source repository.

## Windows verification

On 16 December 2026 a temporary Windows test with only Windows on the launch path moved reflection 67 down five pixels and saved a version. All 137 objects reopened with the edit. The original still matched its baseline. Undo removed the movement and another copy preserved Redo. A subsequent Live edit changed the working file and left the pre-edit copy at the original Lagoon Prism hash. A name with multiple dots and non-ASCII characters, the untitled default, a case variant of the working name and a repeated destination were checked. The native file picker itself was not opened.

## Next check

Opening an earlier version to compare a detail interrupts editing. Test displaying a saved drawing beside the working canvas at the same zoom and center. Verify that only the working side responds to drawing tools and that the reference never enters a save or export. [Phase 083](PHASE-083.md) adds a separate saved comparison at the same zoom and center.

[Recovery](PHASE-007.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
