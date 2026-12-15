<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 032 · Layer opacity

## Fade a sketch while tracing

1. Open a drawing and press **Shift+F3** to show [Layers](PHASE-031.md).
2. Select the layer containing your sketch. Unlock it first if necessary.
3. Drag **Layer opacity** down to 30%. The canvas updates as you drag. Release to keep the value or press **Esc** during the drag to cancel.
4. Lock the sketch, choose **+ New** and name the new layer **Ink** with **F2**. Draw over the sketch at full strength.
5. Use the eye beside the sketch to compare the result. Showing it again restores the 30% setting. Save with **Ctrl+S**.

The slider follows the active layer, even when the selected object belongs to a different layer. In a short window, look beside the search field for **Opacity**. Each layer below 100% shows its percentage next to the object count.

| Action | Result |
| --- | --- |
| Drag the slider | Preview a whole percentage from 0 to 100. One drag makes one Undo step. |
| Scroll over the slider | Adjust by five percentage points. |
| Click the slider, then press **Left** or **Right** | Adjust by one percentage point. |
| **Ctrl+Z** or **Ctrl+Y** | Undo or redo a change. |
| Restore 100% | Show every object at its own painted strength. |

## How overlapping marks behave

Imagine a blue square covering part of a red square on the same layer. Set the layer to 50%. The blue area fades uniformly, even where it covers the red. Studio draws the shapes together before fading the result. Strokes, fills, gradients and [shared coats](PHASE-023.md) retain their own values. For example, a 50% coat on a 50% layer contributes 25% coverage on a transparent page.

At 0%, the layer contributes no color. It keeps its eye setting and remains editable through the lists. New marks on it also start out invisible. Canvas picking, box selection and the eraser skip its transparent artwork. Use the eye to hide a layer and prevent new strokes on it. Lock a layer to protect its artwork and opacity. Finish an open path before adjusting the slider.

## File compatibility and export

Without clipping and with all layers set to Normal, a drawing with any layer below 100% uses **format 11**. [Multiply and Screen](PHASE-033.md) use format 12 at every opacity unless the drawing includes [clipping masks](PHASE-034.md), which use format 13. Open format 11 with Phase 032 or later and format 12 with Phase 033 or later. These rules include empty and hidden layers. Older files open with all layers at 100%. Setting every layer back to 100% and saving uses the earliest compatible format again. Keep a separate copy to preserve a faded version.

The PNG exporter, color sampler and Live preview use the same compositing order as the canvas. SVG wraps the visible paths of a faded layer in a group with its own opacity. Keep the **.genart** file for editing, including hidden layers, locks and names.

## Live assistants

Read `studio_layers` for the layer ID, current `opacity` and drawing revision. Use the returned values in `studio_layer`. For a drawing at revision 40, the following arguments set layer 2 to 30%.

```json
{"revision":40,"layer":2,"action":"opacity","percent":30}
```

The [native command](LIVE.md) for the same edit is `40 layer 2 opacity 30`. A successful change is saved immediately. The reply supplies the next revision. Repeating the current value returns an unchanged result. Only the artist can unlock a layer.

Both `studio_get` and `studio_objects` report `layerOpacity` alongside the individual object paints. Visibility is independent of opacity. A layer can be visible and contribute zero color.

## Verification

The [offline checks](TOOLCHAIN.md) compare alpha values at single and overlapping fills, nested coats and a separate opaque layer. They also check SVG groups, a cropped preview, canceled drags, Undo, format validation, recovery and saved assistant edits.
