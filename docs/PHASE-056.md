<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 056 · Shared landmark heights

Press **F8** to add four orange lines to the [figure guides](PHASE-055.md). They line up the same feature across separate views on the page. These are adjustable starting marks for drawing.

| Label | Starting height from the top |
| --- | --- |
| Shoulders | 18% |
| Waist | 38% |
| Hips | 51% |
| Knees | 75% |

## Adjust a line

Drag its label up or down. A change to one label applies across every column. Press **Esc** during a drag to restore the previous height. Labels move apart if their lines get close. Follow the short connector to the actual line. When the Navigator covers a label, press **F6** to hide it. In a very small window use the numeric controls.

Choose **File → Figure guides → Set landmark heights…** or **Shift+F8** for exact positions. Enter whole percentages from 1 to 99 in increasing order. **Defaults** fills in the original values. **Apply** shows the result. **Cancel** discards all changes made in the dialog.

The top guide is 0% and the ground line is 100%. On a 1000-pixel-high canvas with 10% margins the figure spans Y 100 to 900. Changing Waist from 38% to 44% moves only that line from Y 404 to Y 452.

**F8** hides the landmarks while leaving the head measurements available. **F7** hides the whole sheet and brings it back with your previous choices. The labels stay out of Clean view, mirror placement, color picking, PNG framing and the Navigator. Guide positions are session settings. In Phase 058 or newer, [save a layout](PHASE-058.md) to use it in another session. No artwork moves, and no Undo step, drawing data or exported pixel changes.

## Windows verification

On 16 December 2026 the standalone Windows build opened a blank page with only Windows directories on PATH. **F8** showed Shoulders, Waist, Hips and Knees at 18%, 38%, 51% and 75%. Dragging Waist to 44% moved its line across all three columns. **Shift+F8** reported the new values. Making Shoulders equal to Waist disabled Apply. After Escape and reopening, the four fields showed 18%, 44%, 51% and 75%. The page had zero objects and Undo stayed disabled.

## Next check

An assistant can see the artwork through Live but cannot read the artist's guide positions. Give it a read-only way to report the actual column centers, head measurements and landmark coordinates, with the same page size and revision as the drawing. [Phase 057](PHASE-057.md) adds this read-only request.

[Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
