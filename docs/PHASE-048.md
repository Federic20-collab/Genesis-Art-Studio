<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 048 · Trim transparent PNG margins

Use this option to export a sticker or icon that fits tightly around the visible paint. Studio removes only fully transparent rows and columns along the outside. It keeps holes between marks, white paint and even the faintest nonzero edge pixels.

## Export at the current scale

1. Open a drawing such as [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart). Press **F5** to [see the clear space](PHASE-047.md) around the artwork.
2. Press **Ctrl+E**. Under **Save as type**, choose **Trimmed transparent PNG**.
3. Pick a filename and save. The status bar reports the final width and height in pixels.

Each export starts with the full transparent page selected. Choose **Transparent PNG** to keep the margins or **PNG on white** for a full opaque image.

## Fit first, then trim

Choose **File → Export PNG at size…**. Enter the [dimensions and alignment](PHASE-045.md), keep **Transparent** selected and check **Trim transparent margins**. Choose **Next…**. The file dialog shows your choice under **Save as type**. You can change it there before saving. Selecting **White** clears the trim checkbox.

For example, fitting a 1600 × 1000 page in an 800 × 800 square scales the drawing to 50%. Trimming removes the 150 px margins above and below the centered page plus any clear space inside the page edges. The scale stays at 50%. Leave trimming off when a destination requires exactly 800 × 800 pixels.

## Empty drawings and soft edges

Studio checks the finished pixels after applying visibility, masks, layer effects and antialiasing. A pixel with alpha 1 out of 255 counts as paint. One visible pixel gives a 1 × 1 PNG. A drawing that reaches all four sides keeps its full dimensions.

If no pixels are visible at the chosen size, Studio leaves the destination untouched. Show a layer, try a larger size or choose a regular transparent export for a blank PNG. Your editable canvas, Undo history, Live revision and SVG output remain unchanged.

## Live and assistants

For a read-only preview in Studio 0.48.0 or newer, call [studio_preview](PHASE-010.md) with the following arguments.

```json
{
  "output": { "width": 800, "height": 800, "anchor": "center" },
  "trim": true
}
```

The [Live command](LIVE.md) is `preview fit 800 800 center transparent trim`. Use the original page dimensions in place of 800 × 800 to match **Ctrl+E**. You can also add `trim` after `transparent` in a scaled crop request.

The response keeps the requested framing and reports the final PNG dimensions in `pixels`. Trimming implies a transparent background. An explicit white background conflicts with trimming. An empty preview returns `empty-preview REV` without an image. The 8 MiB limit applies to the encoded preview. Assistants receive the image without choosing a local file path.

## Next check

Trimming keeps every visible mark, including distant objects. A useful next step is to export a rectangular region of the page. Check that the artist can frame a detail without hiding other objects or resizing the page, and compare the result with a Live crop of the same region.

[Back to the guide](../README.md) · [PNG backgrounds](PHASE-046.md) · [Verification](TOOLCHAIN.md)
