<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 053 · Choose an exact PNG region size

Press **Ctrl+R**, frame a detail, then click the output dimensions in the footer or press **D**. Enter the width or height you want. Studio updates the other side as you type to preserve the frame’s proportions. Choose **Apply** to review the output dimensions, then **Enter** to save.

## Make a 1024-pixel icon

1. Open [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart) and press **Ctrl+R**.
2. Press **B** for the [page rectangle](PHASE-050.md). Set X 417, Y 185, width 640 and height 640. Apply it.
3. Press **D** for the PNG dimensions. Enter **1024** in **Output width**. The height becomes 1024. Choose **Apply**.
4. The top bar still shows 640 × 640 page pixels. The footer now shows 1024 × 1024 output pixels. Press **Enter** and choose **Transparent PNG** or **PNG on white** for the exact size. A named drawing suggests a filename ending in ` - Region Custom.png`.

The last field you edit stays fixed when you reshape the frame. The other side rounds to the nearest pixel, with half pixels rounded up and a minimum of one pixel. For example, a 91 × 61 frame gives 137 × 92 at width 137 or 151 × 101 at height 101. Studio scales the vectors uniformly and clips any extra fraction at the edge.

Each side must fit within 1 to 3200 pixels before trimming. If reshaping makes a side too large, press **D** to correct it or choose a [preset scale](PHASE-052.md). **Esc** in the dialog discards the draft. [Trimming](PHASE-048.md) removes clear margins after rendering and can reduce the saved dimensions. The next framing session starts at 1×.

## Match the result in Live

Use `preview 417 185 640 640 width 1024 transparent` for the iris. Replace `width 1024` with `height 1024` to constrain height instead. The [assistant preview](PHASE-010.md) accepts the same rectangle and one pixel dimension.

```json
{
  "crop": { "x": 417, "y": 185, "width": 640, "height": 640 },
  "pixelWidth": 1024,
  "background": "transparent"
}
```

Choose only one of `pixelWidth`, `pixelHeight` and `scale`. Omit `crop` to use the whole page. The separate `output` option still fits the whole page into two specified dimensions. The [Live](LIVE.md) transfer limit remains 8 MiB per PNG.

## Windows verification

On 16 December 2026 the standalone editor launched with only Windows directories on PATH. On an isolated copy of Lagoon Prism at 100%, a 640 × 640 frame at X 417, Y 185 opened with both sides at 640. Typing 1024 into Width updated Height to 1024 immediately. Apply showed 1024 × 1024 in the footer and Enter saved a transparent PNG.

The local Live request `preview 417 185 640 640 width 1024 transparent` returned the same 321,559 bytes in 54 blocks. Both files had SHA-256 `588a85b0ce0d6b7ad923dca2f472ca9ef26517098b34e9c4d604f0944d53e56d`. The revision, 137 objects, selection and update count stayed unchanged. Live was switched off after the comparison.

## Next check

When editing an enlarged detail, it is easy to lose its position on the page. A synchronized overview would let an artist check composition and move to another area without repeatedly zooming out. Check that the overview follows the active drawing, shows the visible page area and leaves the drawing and export pixels unchanged. [Phase 054](PHASE-054.md) adds the Navigator.

[Back to the guide](../README.md) · [Preset scales](PHASE-052.md) · [Verification](TOOLCHAIN.md)
