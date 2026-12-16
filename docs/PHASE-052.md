<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 052 · Export a region at 2× or 4×

Press **Ctrl+R** and [frame a detail](PHASE-049.md). Choose **1×**, **2×** or **4×** beside **PNG** in the footer. **S** cycles through the three scales. The top bar shows the rectangle on the page. The footer shows how many pixels Studio will render before trimming. Zooming or panning only changes your view.

## Export the same iris at three sizes

1. Open [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart), press **Ctrl+R**, then press **B**.
2. [Set the bounds](PHASE-050.md) to X 417, Y 185, width 640 and height 640. Choose **Apply**.
3. Choose a scale and press **Enter** to export. The suggested filenames below keep the three sizes separate for a drawing named `Lagoon Prism.genart`.
4. For another size, press **Ctrl+R**, release Ctrl and press **R** to [reuse the last frame](PHASE-051.md). Pick the next scale and export.

| Scale | PNG dimensions | Suggested filename |
| --- | --- | --- |
| 1× | 640 × 640 | Lagoon Prism - Region.png |
| 2× | 1280 × 1280 | Lagoon Prism - Region 2x.png |
| 4× | 2560 × 2560 | Lagoon Prism - Region 4x.png |

Studio renders the original paths, strokes, masks and gradients at the selected resolution. Transparent PNG and PNG on white keep the displayed output dimensions. [Trimmed transparent PNG](PHASE-048.md) removes clear margins after rendering, so its final size can be smaller.

## Limits and changes of frame

Each output side can be at most **3200 pixels** before trimming. At 2× the frame can be up to 1600 pixels per side. At 4× each side can be up to 800 pixels. The frame must still fit on the page. If **Max 3200 px** appears, shrink the frame or lower the scale to enable **Export PNG…** again.

Each framing session starts at 1×. Reusing the last region restores the page coordinates and keeps the scale you have selected in this session. Cancelling the save dialog keeps both the frame and the scale. Switching drawings or changing the page size clears the region. Exporting leaves the drawing, selection and Undo history intact.

## Match the result in Live

The matching transparent 2× request is `preview 417 185 640 640 200 transparent`. For [studio_preview](PHASE-010.md) use the same page coordinates and a percentage.

```json
{
  "crop": { "x": 417, "y": 185, "width": 640, "height": 640 },
  "scale": 200,
  "background": "transparent"
}
```

[Live](LIVE.md) accepts 50, 100, 200 or 400 percent. Studio and the assistant bridge from Phase 052 support scaled images larger than the drawing, up to 3200 pixels per side. Older versions require the scaled crop to fit the page dimensions. The 8 MiB limit on an encoded Live preview still applies. If a preview is too large to transfer, request a smaller area or a lower scale. Local PNG exports have no 8 MiB transfer limit.

## Windows verification

On 16 December 2026, selecting 4× for the full 1600 × 1000 Lagoon Prism page disabled export. Enter left the frame in place. A fresh 640 × 640 frame at X 417, Y 185 stayed fixed when switching from 100% viewing zoom to 64.5%. At 2×, the saved 1280 × 1280 PNG and the Live preview matched byte for byte. The Live revision stayed unchanged.

The automated checks also compared a 2× masked gradient with the Live renderer. Decoding the files independently confirmed the mask edge, the gradient, ten fully covered rows for a five-pixel stroke at 2× and a 4 × 4 result from the bottom-right page pixel at 4×.

## Next check

The three export scales cover common enlargements. A 640-pixel square still needs a separate resize to become a 1024-pixel icon. A useful next step is an exact output width or height for a region, keeping proportions. Check rounding on odd source dimensions and compare a masked gradient at a fractional scale.

[Back to the guide](../README.md) · [Reuse a region](PHASE-051.md) · [Verification](TOOLCHAIN.md)
