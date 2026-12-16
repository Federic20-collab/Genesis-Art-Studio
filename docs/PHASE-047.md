<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 047 · See through the page

Press **F5** or choose **File → Transparency grid**. The check mark beside the menu command means the grid is on. Press **F5** again to return to white.

## Check the edges of a drawing

1. Open [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart) and press **F5**. The squares around the eye show where another background would be visible. Opaque white paint stays white.
2. Zoom in on the edge of a highlight. Partly transparent pixels let some of the pattern through. The squares stay the same size on screen while the artwork grows.
3. Press **F4** for [Clean view](PHASE-010.md). Use **F5** to compare the edges against white. Leave with **F4** or **Esc**. Studio restores the editing zoom and pan and keeps your latest background choice.
4. Choose **Ctrl+E** and keep **Transparent PNG** to preserve the gaps. To fill them with white, select **PNG on white**. The [export background](PHASE-046.md) is independent of the canvas view.

## What changes

| Control | Effect |
| --- | --- |
| **F5** | Shows transparency in both editing and Clean view. The window starts on white and keeps your choice across drawings until you close it. |
| **G** | Toggles the alignment grid independently. Clean view hides the alignment lines. |
| **I** | Samples artwork. A clear pixel reads **Empty** in the [eyedropper](PHASE-020.md). |
| **Shift+I** | Samples artwork over white. A clear pixel reads `#FFFFFF`. |

You can switch the background with **F5** while the eyedropper is active. The squares never enter the drawing, Undo history, PNG or SVG files. There is no need to save after switching views.

## Watching Live edits

Turn on the checkerboard and enter Clean view to watch gaps change while an assistant paints. The assistant can use [studio_preview](PHASE-010.md) with `"background": "transparent"` to inspect alpha or `"background": "white"` to inspect the opaque result. Switching the local view leaves the Live revision unchanged.

## Next check

An icon can still have a wide transparent border after export. A useful next step is an option to trim transparent PNG margins. Test the smallest rectangle that keeps every pixel with nonzero alpha, including faint edges, and handle an empty page without changing the editable canvas.

[Back to the guide](../README.md) · [PNG backgrounds](PHASE-046.md) · [Verification](TOOLCHAIN.md)
