<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 034 · Clipping masks

## Paint stripes inside a circle

1. Press **Shift+F3** to open [Layers](PHASE-031.md). Create a layer named **Planet** and draw a filled circle. Keep the sky on a separate layer below it.
2. Select **+ New**, press **F2** and name the new layer **Clouds**. Choose **Clip below** beside the layer search box. In a short window, choose **Clip** in the bottom row.
3. Draw a wide Pencil stroke across the edge of the planet. Only the paint inside the circle shows. The bent arrow beside **Clouds** points toward its base.
4. Add another layer, choose **Clip below** and set it to [Multiply](PHASE-033.md). Paint a shadow and soften it with [Layer opacity](PHASE-032.md). Both layers follow the same planet.
5. Choose **Unclip** on the shadow layer to see the entire stroke. Press **Ctrl+Z** to restore the mask or **Ctrl+Y** to redo. Use **Ctrl+S** to save.

A clipping mask keeps the original paths intact. Move the planet to reveal a different part of the clouds. Move the clouds to slide them across the planet. Locking the planet keeps it steady while you work on the layers above.

## What supplies the mask

- Each clipped layer uses the first layer below it without a clipping arrow. Adjacent clipped layers share this base. The bottom layer always remains independent.
- Visible fills, outlines, gradients and open strokes all supply coverage. A hollow circle masks only its outline. An empty, hidden or fully transparent base hides every attached layer. To see the paint again, restore the base or unclip the paint.
- The base controls the combined transparency. A 50% base stays at 50% under overlapping opaque stripes. Each stripe layer keeps its own blend mode and opacity. The base blend mode applies to the finished group.
- Press **F3** to find and edit a path outside the visible mask. Canvas clicks pass through masked extensions. Handles and selection bounds refer to the full paths. The eraser cuts open curves and checks the mask along the sampled stroke. Near the edge, a cut can include part of a hidden segment. Use **Undo** to reverse the gesture.
- Reordering a layer, releasing a mask or removing an empty base can change the base for layers above. Studio prevents changes that would leave a clipped bottom layer or switch the base of a locked clip. Finish open paths and unlock the affected layer before changing clipping.

## Save and share

A drawing with clipping and no [folders](PHASE-036.md) or attached [layer masks](PHASE-035.md) uses **format 13**, including when the clipped layer is hidden or empty. It opens in Phase 034 or later. Attached layer masks require at least format 14. Drawings in formats 1–12 open with clipping off. To save for an older version, make a copy and unclip every layer. This can reveal hidden artwork. Studio chooses the earliest compatible format automatically.

**PNG** preserves the rendered result. **SVG** keeps the vector paths and uses alpha masks, filters and blend groups. Viewers with limited support for these effects may show different colors or edges.

## Edit with a Live assistant

Read `studio_layers` for the layer IDs, order and current revision. A `clipBase` of 0 means the layer is independent. A positive value identifies the base layer. `studio_get` and `studio_objects` report the same value for each object.

To clip layer 4 at revision 52, call `studio_layer` with these arguments.

```json
{"revision":52,"layer":4,"action":"clip"}
```

Use the revision in the reply for the next edit. Choose `unclip` to release. Accepted changes save immediately. Repeating the current setting leaves the file and revision unchanged. For the [native Live protocol](LIVE.md), send `52 layer 4 clip` or `53 layer 4 unclip` with the current revision.

The [offline checks](TOOLCHAIN.md) cover the mask controls, rendering, saved edits and recovery.
