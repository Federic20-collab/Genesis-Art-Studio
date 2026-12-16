<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 049 · Export a PNG region

Use **Ctrl+R** or **File → Export PNG region…** to save a detail while keeping the entire editable page. The exported region includes all visible artwork inside the rectangle, even if other objects are selected.

## Frame a detail

1. Open [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart) and press **Ctrl+R**. If you have an unfinished Path, finish or cancel it first.
2. Drag diagonally across the iris with the mouse or pen. The area outside the frame darkens. The top bar shows the width and height in page pixels and the X and Y coordinates of the top-left corner.
3. Drag inside the frame to move it. Pull a corner to resize it. Starting a new rectangle outside replaces the old frame. A drag with no width or height keeps the previous frame.
4. Choose **Export PNG…** or press **Enter**. Pick a filename and a file type. A named drawing suggests a filename ending in ` - Region.png`. Cancel the file dialog to adjust the same rectangle.
5. Saving returns to the editor. To leave without exporting, choose **Cancel**, press **Esc** or right-click.

### Fine adjustments

| Control | Effect |
| --- | --- |
| B | [Set exact bounds](PHASE-050.md) in Phase 050 or newer. |
| R | [Reuse the last exported region](PHASE-051.md) in Phase 051 or newer. |
| S | Cycle the [PNG scale](PHASE-052.md) in Phase 052 or newer. |
| D | Set the [PNG output width or height](PHASE-053.md) in Phase 053 or newer. |
| Arrow keys | Move the rectangle by one page pixel. |
| Shift + arrow keys | Adjust the right or bottom edge by one pixel. |
| Ctrl+A | Frame the whole page. |
| Wheel or + and − | Zoom without changing the output size. |
| Space + drag or middle button | Pan the framing view. |
| 0 or 1 | Fit the page or view at actual size. |
| F5 | Toggle the [transparency grid](PHASE-047.md). |

The frame stays within the page. Zoom in to reach the corner handles on a tiny rectangle. Exiting restores the editing view, panels, selection and tool. Framing and exporting leave the drawing and its Undo and Redo history unchanged.

## Choose a background

At 1×, **Transparent PNG** and **PNG on white** use the dimensions in the top bar. At 2× or 4×, the footer shows the scaled dimensions. **Trimmed transparent PNG** [removes clear borders](PHASE-048.md) inside the rectangle. An empty trimmed region leaves the destination untouched. The output excludes the frame, handles and grids.

## Match the region in Live

A 91 × 61 rectangle at X 37 and Y 13 covers page columns 37 through 127 and rows 13 through 73. The equivalent [Live request](LIVE.md) is `preview 37 13 91 61 100 transparent`. An assistant can request the same image with [studio_preview](PHASE-010.md).

```json
{
  "crop": { "x": 37, "y": 13, "width": 91, "height": 61 },
  "scale": 100,
  "background": "transparent"
}
```

Use `"background": "white"` for white paper or add `"trim": true` for transparent trimming. A preview returns pixels without saving a file. The artist controls the frame and destination. Live updates can appear between gestures. If an update changes the page dimensions, Studio clears the old frame so you can choose new bounds.

## Windows verification

On 16 December 2026, a reverse drag at actual size framed a 640 × 640 region of Lagoon Prism at X 417 and Y 185. Cancelling the save dialog and fitting the page preserved the frame. Exporting it as a transparent PNG restored the previous editing zoom. The saved PNG matched `preview 417 185 640 640 100 transparent` byte for byte. The Live revision and both drawing files stayed unchanged.

Studio renders the region directly. Compared with the same area in the [existing full-page PNG](../art/eye-001/Lagoon-Prism.png), all 409,600 alpha values matched. RGB values differed on 612 pixels by at most 2 levels out of 255 per channel. This matters for workflows that require exact pixel matches between separate renders. Recheck against a fresh full-page export before using regions to assemble seamless tiles.

## Exact coordinates

[Phase 050](PHASE-050.md) adds **Set bounds…**. Enter the four page values directly to reproduce a region at any zoom. Invalid entries leave the current frame intact.

[Back to the guide](../README.md) · [PNG backgrounds](PHASE-046.md) · [Verification](TOOLCHAIN.md)
