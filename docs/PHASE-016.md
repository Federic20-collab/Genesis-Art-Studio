<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 016 · Paint opacity

## Try a softer fill

1. On a new page press **O** and drag an oval. Leave **Both** on for a filled shape with an outline.
2. Select **Fill** at the bottom and drag **Opacity** toward 50%. The outline keeps its original strength. A narrow window shows the track and percentage without the word Opacity.
3. Select **Stroke** and adjust it separately. The wheel over the slider or **Shift+[** and **Shift+]** change the active paint by five percentage points. Tab to the slider and use the left and right arrows for one point at a time.
4. **Esc** cancels a drag. **Ctrl+Z** reverses the last completed change. Press **Ctrl+S** to save manual changes to the drawing.

Both percentages start at 100. With no selection the slider sets the current drawing tool. Select one unlocked part to edit its active paint. Open curves use Stroke. For a disabled paint, enable the channel before using the slider. Switching a paint off and on preserves its opacity.

At 0% the paint lets you click through to a visible part underneath. A shape with a clear fill can still be picked by its outline. Use **F3** to find any fully transparent object in **Objects**. Opacity applies to individual paints. Group members still overlap and blend separately.

## Working with an assistant

Open a saved working copy and enable [Live](LIVE.md). To reduce a highlight without recoloring it, inspect it with `studio_get`. Use the reported revision and object ID with `studio_opacity`, setting `channel` to `fill` and `percent` to 50. Read the resulting artwork with `studio_preview`. The bridge reports both `stroke.opacity` and `fill.opacity` on inspection.

For a new object, set `strokeOpacity` on `studio_create_curve` or `strokeOpacity` and/or `fillOpacity` on `studio_create_shape`. The requested percentages take effect in the same save as the geometry. Studio redraws each accepted edit and returns the new revision. Locks, file checks and Undo still apply.

## Saving and export

A drawing with any stored percentage below 100 uses `GenesisArtStudio 4`. After each object's state and group, a line such as `opacity 25 50` sets stroke to 25% and fill to 50%. Values must be whole numbers from 0 to 100. Earlier Studio versions cannot open format 4. Fully opaque drawings continue using the earliest compatible format. All older files open at full opacity.

PNG and Live previews use the same painting code as the canvas. SVG paths use `fill-opacity` and `stroke-opacity` where needed. An open stroke exports as a filled outline with its own fill opacity. Recovery also keeps the percentages of an unfinished path.

## Verification

The [editor tests](../tests/opacity_tests.d) cover cancellation, Undo, Redo, duplication, locks, selection and click-through. [File tests](../tests/document_tests.d) reject invalid percentages and round-trip full capacity. [Export checks](../check.ps1) sample a translucent red rectangle, its overlap with blue, a green outline and a separate black stroke. The overlap should be about 75% opaque with approximately twice as much blue as red. File and Live tests also cover long Unicode group names.

In a temporary Studio window a drag to 51% lightened an oval's fill and left its dark outline unchanged. One Undo restored 100% and a second returned to the blank canvas. No project artwork changed.
