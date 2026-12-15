<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 035 · Editable layer masks

## Hide part of a drawing

1. Open a drawing and press **Shift+F3**. Choose an unlocked artwork layer in [Layers](PHASE-031.md).
2. Choose **+ Mask**. The new row above the artwork is active. Its **H** badge means Hide.
3. Press **N** for Pencil and draw across the artwork. Any color works. A solid mark hides the paint behind it. Lower **Mask opacity** to soften the entire effect.
4. Choose **Reveal** to show only what you painted over. The badge changes to **R**. Choose **Hide** to switch back.
5. Click **Bypass** or the mask's eye to see the original artwork. Click **Enable** or the eye again to restore the effect. Click **Artwork** to draw on the underlying layer again. Choose **Mask** to return to its mask.

In a short window, click **Hide** or **Reveal** beside the Layers tab to switch modes. Use the eye to bypass a mask. Press **Ctrl+Z** to undo a change and **Ctrl+Y** to redo it. Save with **Ctrl+S**.

## Edit the mask

The mask contains editable vector paths. Use Pencil for a freehand edge, a filled shape for a window, or a gradient with transparent stops for a fade. Use **F3** to find individual paths. Select objects, choose the mask row and use **Move selection here** to turn existing paths into mask paint.

- Opaque mask ink has full effect. Transparent ink has none. Mask colors never tint the artwork. Overlapping shapes combine before mask opacity applies.
- An empty Hide mask leaves everything visible. An empty Reveal mask hides the whole layer. A hidden mask is bypassed in both modes.
- While the mask row is active, canvas picking and erasing target its paths. The eraser cuts open curves. Edit closed shapes with their nodes. The Objects list can select paths even outside the visible result.
- **Release** detaches the mask. Its paths remain on a hidden layer at the top. Click its eye to see them as ordinary paint. To remove an empty mask, select it and choose **Delete empty**.
- A mask uses one of 16 layer slots and shares the drawing's 512-object limit. Raise and lower the artwork to move the pair together. Lock the mask row to protect the mask paths.
- [Clipping](PHASE-034.md) and masks work together. A mask on the base changes the outline shared by its clipped layers. A mask on a clipped layer affects just that layer.

## Save, recover and share

A drawing with any attached mask and no [folders](PHASE-036.md) uses **format 14** and requires Phase 035 or later. This includes empty or bypassed masks. Older drawings open without masks. To make a copy for an earlier build, dissolve any folders, release the masks and save the copy. Release restores the source artwork. Use PNG to share the masked appearance. SVG keeps paths, masks and filters. Viewers with limited filter support can show different edges or colors.

## Use a Live assistant

Read `studio_layers` for the revision and the artwork ID. If layer 4 is the artwork at revision 52, call `studio_layer` with these arguments.

```json
{"revision":52,"layer":4,"action":"mask"}
```

Read `studio_layers` again. The new row has `maskFor` equal to 4 and `mask` equal to `hide`. Pass the new row's ID explicitly as `layer` when creating shapes or Pencil strokes. Ordinary untargeted strokes go to artwork. For mask row 9 at revision 54, invert the effect with this call.

```json
{"revision":54,"layer":9,"action":"reveal"}
```

Use `conceal` for Hide mode, `hide` to bypass the row, `show` to re-enable it and `release` to detach it. Accepted edits save immediately. Reuse the revision from each reply. See the [native Live commands](LIVE.md) and [offline checks](TOOLCHAIN.md).

## Verification and limits

The focused check uses a base and a clipped layer, each with a separate mask. It checks which pixels are visible, their opacity, selection, erasing, Undo and saved data. Mask edges in the picker and eraser use sampled geometry. Near a soft edge, a partially hidden curve may still be selectable. Revisit the hit test if soft masks require exact pixel-based selection.
