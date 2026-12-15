<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 033 · Layer blend modes

## Shade a drawing and add light

1. Open a drawing with some color on the page. Press **Shift+F3** to open [Layers](PHASE-031.md).
2. Choose **+ New**, press **F2** and name the layer **Shadow**. Select **Multiply** above the opacity slider. Draw a blue or violet stroke across a colored shape.
3. Drag **Layer opacity** down to soften the shadow. Switch between **Normal** and **Multiply** to compare the same stroke.
4. Add a layer named **Light**. Select **Screen** and draw a warm highlight. Reduce the opacity to keep detail in bright areas.
5. Save with **Ctrl+S**. Use **Ctrl+Z** and **Ctrl+Y** to undo and redo mode changes.

| Mode | Result where artwork overlaps | Useful for |
| --- | --- | --- |
| **Normal** | The upper layer covers the lower artwork according to its opacity. | Opaque paint, outlines and backgrounds |
| **Multiply** | Multiplies the color channels. White leaves the lower color unchanged. | Shadows, ink and colored washes |
| **Screen** | Lightens by multiplying the inverted channels and inverting the result. Black leaves the lower color unchanged. | Beams, reflections and glows |

The mode applies to the active layer. Each **M** or **S** badge identifies a Multiply or Screen layer. In a short window, click the mode beside the Layers tab to cycle between the three settings. Finish an open path and unlock the layer before changing its mode. You can set a mode on an empty layer before drawing.

## Where the effect appears

Studio combines the shapes on a layer, applies its [opacity](PHASE-032.md) and blends the result once with the artwork below. Overlapping opaque shapes on one Multiply layer darken the underlying artwork once. Move one shape to a second Multiply layer to apply the effect again.

The white page sits behind the drawing. A mark over an empty area keeps its original color in all three modes. To blend with a white or colored background, draw a filled rectangle on the bottom layer. The grid and guides stay outside the artwork.

## Saving and sharing

- Keep the **.genart** file for editing. Without clipping, a drawing with any Multiply or Screen layer uses **format 12**, including hidden and empty layers. It requires Phase 033 or later. [Clipping masks](PHASE-034.md) require format 13. Drawings in formats 1–11 open with Normal blending.
- Set every layer to **Normal** to return to the earliest compatible format. This can change the appearance, so keep a copy of the blended original.
- **PNG** preserves the rendered colors and transparency. It is the safest choice for sharing a finished image.
- **SVG** keeps the paths and uses CSS `mix-blend-mode` on layer groups inside an isolated drawing. Viewers that ignore these properties may show Normal colors.

## Editing with an assistant

Read `studio_layers` for the layer ID, current revision and `blend` value. To make layer 8 a light source in a drawing at revision 40, call `studio_layer` with these arguments.

```json
{"revision":40,"layer":8,"action":"blend","mode":"screen"}
```

The [native Live request](LIVE.md) is `40 layer 8 blend screen`. Use `normal`, `multiply` or `screen`. Only the `blend` action takes a `mode` in this tool. Each accepted change saves immediately. Reuse the returned revision for the next edit. Repeating the current mode leaves the revision unchanged. Locked layers reject changes.

`studio_get` and `studio_objects` report `layerBlend` and `layerOpacity` separately from the object's own paints. A mode change preserves those paints, layer order, object IDs and selection.

## Verification

The [offline checks](TOOLCHAIN.md) compare known colors in overlapping and transparent regions, a white cropped preview, the sampler, PNG output and SVG groups. They also cover compact controls, locked layers, malformed files, Undo, recovery of an unfinished path and saved Live edits.
