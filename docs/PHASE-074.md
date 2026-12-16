<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 074 · Read-only grayscale previews

Use `studio_preview` with `"grayscale": true` to check a drawing’s light and shadow. The editor and bridge both need Phase 074 or newer. This option is available in read-only mode.

For a 320 × 320 preview of a 640 × 640 region, pass these arguments.

```json
{
  "crop": { "x": 417, "y": 185, "width": 640, "height": 640 },
  "pixelWidth": 320,
  "background": "transparent",
  "grayscale": true
}
```

Omit `grayscale` or set it to `false` for the regular color image. A grayscale response includes `"grayscale": true`. The setting is independent of the artist’s [Shift+F5 display](PHASE-073.md).

## Live protocol

Append `grayscale` after the background and any optional `trim`. The examples below use the local pipe protocol.

```text
preview 417 185 640 640 width 320 transparent grayscale
preview fit 800 600 center transparent trim grayscale
preview 0 0 1600 1000 50 white grayscale
```

Color is converted after layer blending. Transparent margins and partial coverage stay intact. The same [size limits and chunk rules](PHASE-010.md) apply. The request makes no edit, changes no selection and leaves the drawing revision alone.

## Windows verification

On 16 December 2026 the standalone Windows editor and the compiled bridge in read-only mode ran with only Windows directories on PATH. The same 320 × 320 crop of Lagoon Prism returned 79,556 PNG bytes in color and 49,279 in grayscale. All 102,400 pixel pairs matched in alpha, including 1,966 partially covered pixels and 8,039 transparent ones. All grayscale pixels had equal channels, and all 92,395 opaque pixels matched the weighted conversion. The editor stayed in color with 137 objects and zero Live edits. The revision, selection and file SHA-256 stayed unchanged.

## Next check

An artist currently switches back and forth to compare the same detail in color and grayscale. Test a synchronized grayscale copy alongside the editable color view, including on a single-column drawing. Check edits, pan and zoom in both views without affecting the document or ordinary color previews. [Phase 075](PHASE-075.md) adds this comparison and checks synchronized navigation, scene changes and display swaps.

[Live protocol](LIVE.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
