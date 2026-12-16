<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 050 · Set exact PNG region bounds

Press **Ctrl+R**, then **B**, to define a PNG region using page pixels. You can also choose **File → Export PNG region… → Set bounds…**. The fields show the current rectangle. If you have not drawn one yet, they show the whole page.

## Export the iris in Lagoon Prism

1. Open [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart) and press **Ctrl+R**, then **B**.
2. Enter the values below. Use **Tab** to move between fields.
3. Press **Enter** or choose **Apply** to review the rectangle. Press **0** to see it on the whole page or **1** for actual size. The coordinates stay the same at every zoom.
4. Press **Enter** again to export. Choose **Transparent PNG** to keep the 640 × 640 dimensions and clear pixels.

| Field | Value | How to measure |
| --- | ---: | --- |
| X | 417 | Pixels from the left edge |
| Y | 185 | Pixels from the top edge |
| Width | 640 | Columns to include, starting at X |
| Height | 640 | Rows to include, starting at Y |

This rectangle covers columns 417 through 1056 and rows 185 through 824. For an opaque background choose **PNG on white**. [Trimmed transparent PNG](PHASE-048.md) may produce a smaller file.

## Correct or cancel an entry

The top-left pixel is (0, 0). Enter whole numbers without signs or units. Width and height must each be at least one pixel. X plus width must fit the page width and Y plus height must fit the page height. On a 1600 × 1000 page, the last pixel is X 1599, Y 999, width 1 and height 1.

When a value is invalid, the dialog explains what to change and disables **Apply**. **Esc** in the dialog discards the typed changes. **Esc** in the framing view returns to the editor. Cancelling the save dialog lets you keep adjusting the frame.

Applying a rectangle entirely outside the viewport brings it into view at the current zoom. You can still [drag the frame or nudge its edges](PHASE-049.md). Neither applying bounds nor exporting changes the drawing, selection or Undo history.

## Match a Live preview

A local assistant can request `preview 417 185 640 640 100 transparent` through [Live](LIVE.md). In [studio_preview](PHASE-010.md), use the same four numbers in `crop`, set `scale` to 100 and choose the transparent background. Close the bounds dialog before making a Live request. The artist controls the frame and where to save the PNG.

## Windows verification

On 16 December 2026, the bounds dialog opened with the full 1600 × 1000 page. Applying the iris values above, switching from 64.5% to 100% zoom and reopening **Set bounds…** preserved all four numbers. Changing X to 961 put the right edge one pixel beyond the page. Studio disabled **Apply**, ignored **Enter** and kept the original frame after **Esc**.

At fitted zoom, the transparent PNG matched the [Phase 049](PHASE-049.md) hand-framed export and its Live preview byte for byte. The editor returned to 54.1% zoom. Both the sample and the working copy kept their original checksums.

## Next check

Each new export session starts without a frame. Artists who need several files of the same detail must enter the coordinates again. A useful next step is an explicit option to reuse the last successful region on the same drawing. Check that opening another file or changing the page size clears the saved bounds.

[Back to the guide](../README.md) · [Framing with the mouse](PHASE-049.md) · [Verification](TOOLCHAIN.md)
