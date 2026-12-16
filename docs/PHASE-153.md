<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 153 · Find the editable paths behind a preview pixel

A local assistant can now inspect a point in the PNG returned by `studio_preview`. Use `studio_inspect_pixel` to get its location in the drawing and a front-to-back list of paths and masks that can affect it. Both calls work in read-only mode.

## Try it on a copy

1. Open a drawing, use **Save as** to make a working copy and enable Live. Use matching Phase 153 or newer builds of the editor and [assistant bridge](PHASE-009.md).
2. Request `studio_preview`. Its PNG and text belong together. Read `revision`, `mapping.previewId` and `pixels`. Use the original PNG, even if a chat window displays a smaller thumbnail.
3. Call `studio_inspect_pixel` with that revision, preview ID and zero-based PNG column and row. For example, an image with revision 42 and ID 3 accepts the following input if it is at least 162 × 102 pixels.

```json
{"revision":42,"previewId":3,"x":161,"y":101}
```

4. Read `document` for the center of the pixel in page coordinates. Check `state` before using `contributors`. Use `studio_get` for detailed geometry and `studio_layers` for layer names and mask settings. If `nextOffset` is a number, repeat the same query with that value in `offset`.

In Phase 153 the latest successfully mapped preview replaces the previous one, even at the same revision. [Phase 154](PHASE-154.md) adds an independent slot for a raw component. A drawing change or new Live session also invalidates the mapping. After a stale response, request a fresh preview and locate the point again. A preview of expression alternatives uses those alternatives for inspection without applying them.

## Understand a result

| State | Meaning |
| --- | --- |
| `padding` | This pixel lies entirely in the margin around a fitted page. |
| `transparent` | The artwork contributes no alpha here, even if the image has white paper. |
| `single` | One path covers the point without an ambiguous overlap. |
| `ambiguous` | Multiple paths, partial coverage or a shared or blended stroke need closer inspection. |

The result includes the requested pixel, page location, artwork alpha from 0 to 255 before paper, total candidate count and up to 96 records per page. Each record includes a stable object ID, layer ID, group if present, mask target, mask mode, clipping base, blend, row opacity and isolated path alpha. A mask changes coverage. Its RGB does not paint the image. A clipping base can supply coverage under opaque clipped paint.

This is a coverage test. A contributor may have the same color as a neighboring path. Shared brush coats, antialiasing and blend modes can involve several objects. Isolated alpha is measured before the layer opacity, masks and clipping. Do not interpret it as a percentage of the final color. A single pixel cannot establish the artist's intended shape or an anatomy defect.

## Coordinate convention

The source rectangle uses document units. The scalar `mapping.scale` is output pixels per document unit. `mapping.framePixels` gives the size before trimming. Padding and trim offsets measure pixels from the top left of that frame. Use the exact scale for both axes even when the PNG dimensions round differently.

```text
documentX = source.x + (x + trimOffset.x + 0.5 - padding.x) / scale
documentY = source.y + (y + trimOffset.y + 0.5 - padding.y) / scale
```

For a crop at (100, 60) scaled to 200% without trim or padding, PNG pixel (161, 101) maps to (180.75, 110.75). An 800 × 800 centered fit of a 1600 × 1000 page adds 150 pixels above the drawing. Padding coordinates can fall outside the page. Zoom in again near an edge.

## Live protocol

Use the usual `preview` or `preview-variants` options with `preview-map` or `preview-map-variants`. The initial reply inserts `map ID X Y W H ZOOM PAD_X PAD_Y TRIM_X TRIM_Y` between the byte offset and Base64 data. The existing `preview-next` format and plain preview commands stay unchanged. Finish a PNG transfer on one connection. Inspection can use another connection in the same Live session.

```text
inspect-pixel REV ID X Y OFFSET
ok REV pixel ID DOC_X DOC_Y ALPHA STATE TOTAL OFFSET RECORDS…
```

Start at offset zero. Each record carries `OBJECT LAYER MASK_FOR MASK_MODE CLIP_BASE BLEND LAYER_OPACITY PATH_ALPHA "GROUP"`. A zero target or base means none. An empty quoted group means no group. Use the same point and mapped preview for each page. Invalid coordinates, paused sessions and stale previews do not write to the drawing.

## Verification

The [bridge tests](../tests/mcp_tests.d) render an isolated overlap, compare five framings, check a 100-path stack and inspect an unapplied expression. The [Live tests](../tests/live_tests.d) also cover malformed input, missing rendering support, a paused session and revision changes. The test compares the saved drawing, status and Undo and Redo counts before and after read-only inspection. No external model is required.

## Next check

Inspect a separate path or mask next to the full composite. Test one deliberate gap and one intentional overlap before considering automatic corrections. [Phase 154](PHASE-154.md) keeps separate maps for the composite and a raw component and checks a seam.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
