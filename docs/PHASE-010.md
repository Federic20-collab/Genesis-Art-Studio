<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 010 · Watching and inspecting the drawing

## Clean view

Press **F4** or choose **File → Clean view** to give the drawing the whole client area. A wide window also has a Clean view button in the bottom bar. The view initially fits the page. Zoom with the wheel, drag to pan, press **1** for actual size or **0** to fit again. **Esc** or **F4** returns to the previous editing view, including the panel, zoom, selected object and grid setting.

Clean view hides menus, editing handles, the alignment grid and unfinished paths. Local pointer input navigates the view. Live can keep applying saved edits while you watch. The title bar indicates when Live is connected or on hold. Ctrl+L toggles it. An in-progress gesture or an unsaved edit still protects the drawing.

In Phase 047 and later, **F5** switches between white and a [transparency grid](PHASE-047.md) while you watch. The editor keeps that choice when you leave Clean view.

## Assistant preview

The optional [MCP bridge](PHASE-009.md) exposes `studio_preview` in both inspection and editing mode. The tool returns the current revision, framing, dimensions and a PNG [image result](https://modelcontextprotocol.io/specification/2026-07-28/server/tools). A client needs image support to display or interpret it. The bridge only returns artwork pixels and never captures the desktop. As with other drawing data, choose a client you trust to see that content.

Call it without arguments for a half-size view on white, or 800 × 500 on the default page. To look at the outer wing of Lagoon, try the following arguments.

```json
{
  "crop": { "x": 1200, "y": 120, "width": 360, "height": 400 },
  "scale": 200,
  "background": "white"
}
```

This returns 720 × 800 pixels. The scale is a percentage. Choose 50, 100, 200 or 400. The source rectangle must fit the page. [Phase 052](PHASE-052.md) allows the scaled output to reach 3200 pixels per side. Older versions also limit it to the page dimensions. At half scale an odd size rounds up to the next output pixel. Choose `transparent` to see the same alpha as a PNG export. The preview excludes hidden objects, toolbars, controls, grid and guides. It does not navigate the artist's viewport, write a file or advance the drawing revision.

In [Phase 053](PHASE-053.md) you can choose `pixelWidth` or `pixelHeight` for the crop in place of `scale`. The other dimension rounds to the nearest pixel. The Live command uses `width N` or `height N` in the scale position.

For [exact PNG dimensions](PHASE-045.md) in Studio 0.45.0 or newer, send an `output` object with `width`, `height` and an optional `anchor`. Omit `crop` and `scale`. This mode defaults to a transparent background and centers the whole page. The Live command is `preview fit WIDTH HEIGHT ANCHOR BACKGROUND`. Both modes use the same response and transfer limits.

In Studio 0.48.0 or newer, add `"trim": true` to [remove transparent margins](PHASE-048.md) after rendering. This works for a fitted page or a scaled crop. Trimming defaults to transparent and requires it. Read the actual dimensions from `pixels`. An empty region returns an error.

To match **File → [Export PNG region…](PHASE-049.md)**, use the displayed X, Y, width and height in `crop`, set `scale` to 100 and choose the same background and trimming option. Zooming the editor has no effect on the preview.

## Local wire protocol

Use the [Live connection](LIVE.md) for the entire transfer. The bridge does this automatically. An initial request is `preview X Y WIDTH HEIGHT SCALE BACKGROUND`. A successful reply has the form `ok REV png PIXEL_WIDTH PIXEL_HEIGHT TOTAL OFFSET DATA`. TOTAL and OFFSET count bytes of the PNG before base64 encoding. Decode DATA and append its bytes. Each block contains 6,000 bytes except possibly the last.

If fewer than TOTAL bytes have arrived, send `preview-next REV OFFSET` where OFFSET is the accumulated byte count. Check that the revision, dimensions, total and expected offset match on every reply. A revision change invalidates an incomplete image. Drop a partial result on any error or disconnection. The ephemeral buffer is capped at 8 MiB.

## Checks

The document test decodes a reduced white page and a transparent 2× crop. Both must show the expected visible fill under a hidden rectangle. Protocol tests cover malformed bounds, unsupported scales, incorrect offsets, holds and revision changes during transfer. The assistant test uses the real D renderer, checks the PNG dimensions, exercises multiple chunks and verifies that the revision remains unchanged.
