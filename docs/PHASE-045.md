<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 045 · Export PNG at size

Choose **File → Export PNG at size…** to make a smaller or larger image while keeping your drawing editable at its current size.

1. Enter a width and height from **1 to 3200 pixels** each. The fields start with the drawing's dimensions. **Swap** exchanges them.
2. Choose where the page should sit inside the PNG. **Center** distributes extra space evenly. The other eight buttons align the page to an edge or corner.
3. In Phase 046 or newer, choose a [PNG background](PHASE-046.md) or keep **Transparent** selected. Choose **Next…**, pick a filename and save. **Esc** cancels either dialog.

In Phase 048 or newer, leave [Trim transparent margins](PHASE-048.md) off to keep the exact size you entered. If enabled, Studio fits the page first, then removes clear outer rows and columns.

The whole page fits without stretching. By default any extra space is transparent. The export uses the visible artwork inside the original page, including masks, gradients and layer effects. Even a wide stroke at the edge stays inside the page. Zoom, guides, selection handles and the white workspace stay out of the image.

## Try it with Lagoon Prism

Open [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart), a 1600 × 1000 drawing. Compare these output choices.

| PNG size | Alignment | Result |
| --- | --- | --- |
| 800 × 500 | Center | Half size, with no added margin. |
| 800 × 800 | Center | An 800 × 500 page with 150 clear pixels above and below. |
| 800 × 800 | Bottom | An 800 × 500 page with 300 clear pixels above it. |
| 1920 × 1000 | Right | Original size with 320 clear pixels on the left. |
| 3200 × 2000 | Center | Twice the original width and height. |

Studio renders at the requested size from the vector paths. For example, a 5 px line at half scale covers 2.5 pixels. The editable line stays 5 px wide. PNG files use 96 DPI metadata.

**Ctrl+E** still exports at the current page size. To change the drawing itself, use [Resize canvas](PHASE-044.md). Export leaves the page, file, selected objects, Undo and Redo unchanged. If you have unsaved edits, the PNG includes them and the title keeps its star. Save the editable drawing separately with **Ctrl+S**.

## Assistants and Live

In Studio 0.45.0 or newer, request the same image through [studio_preview](PHASE-010.md) with the following arguments.

```json
{
  "output": { "width": 800, "height": 800, "anchor": "center" }
}
```

The anchor defaults to `center`. Use any of the nine [resize anchors](PHASE-043.md). The background defaults to `transparent` for sized output. Add `"background": "white"` at the top level for a paper preview. Use `crop` and `scale` separately from `output`.

The [Live protocol](LIVE.md) accepts `preview fit 800 800 center transparent`. Read the PNG using the existing revision and block offsets. The assistant receives pixels only. Studio accepts no destination path from the assistant and the drawing revision stays unchanged. The 8 MiB transfer limit still applies. If a detailed PNG exceeds it, request a smaller image or export the file locally.

## Next check

[Phase 046](PHASE-046.md) adds white paper to the export options and checks translucent edges and blended layers against the Live preview.

[Back to the guide](../README.md) · [File commands](PHASE-004.md) · [Assistant tools](PHASE-009.md)
