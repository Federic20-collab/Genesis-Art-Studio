<!-- SPDX-License-Identifier: CC0-1.0 -->

# Painting and materials on Windows

Studio 0.289.1 opens maximized in Paint. The original drawing editor remains available through **Vector**. **Figure** opens its pose tools. Exit the pose editor before returning with **File → Painting studio** or **Ctrl+Tab**. Finish any active vector operation and stop the vector Live session before switching. Both workspaces retain their open documents.

Use **F6** to find visible controls, **F2** to move a keyboard cursor and **Layout** to save or reset the panels. See [workspace controls](WORKSPACE.md).

In Materials, open [Surface → 3D](PROJECTION.md) to paint on a block and inspect the texture on a sphere.

Use [task checkpoints](HANDOFF.md) to return to a named starting point in a new working copy or hand off to another local client.

## Paint

Drag on the blank 2048 × 2048 canvas to begin. The first stroke creates a local project in the Paint drafts folder inside the user's local Genesis Art Studio data. **File → Open local draft** lists these projects. Each accepted stroke, Undo or Redo is automatically journaled. Wait for the saved status before quitting. If an edit is still in progress when the window loses focus, Studio cancels it.

Use **Ctrl+N** for a named document, or choose 2400 × 3200 or 4096 × 4096 from File. **Ctrl+O** opens an existing paint document. **Ctrl+S** makes and opens a new named copy. Use an unused filename for every new project and PNG. Keep the original until the result has been checked.

- **B** selects the brush. Click the shelf heading to switch between two sets of five tips. Right click or select the tip name in the toolbar for all ten. **[** and **]** adjust diameter. The second pair of minus and plus buttons changes opacity.
- **E** erases the active plane. **I** samples a color or value. Choose a palette chip or open Color to mix a custom color.
- **R** starts a rectangular selection. Choose the brush again to paint inside it. **Ctrl+D** clears the selection. **Escape** cancels a stroke.
- **H** pans. You can also drag with Space or the middle mouse button. The wheel zooms at the pointer. Click the Navigator thumbnail to center a detail. **F** fits the page. At reduced zoom the display filters up to nine samples per pixel in linear light. Inspect fine marks at actual size.
- **F11** toggles borderless full screen on the current monitor in Paint and Materials. **Tab** independently hides and restores the docks. **Swap** exchanges the sides. Switching to Vector restores the window and its existing shortcuts, including F11 for Compare.
- Choose from 16 paint layers with the arrows above the four visible slots. Press **L** or select **Layers** for [masks, blend modes, adjustments, area edits and stroke revision](FINISH.md). Layer 1 is at the bottom. On and Off control visibility. Lock protects a layer during the current session. Free unlocks it. **Ctrl+Z** and **Ctrl+Y** undo and redo. Unlock protected layers before traveling through history.
- **File → Paint over a vector copy** takes an existing drawing and a new paint filename. The exact vector file is retained as a protected base. Open the original separately in Vector to change its paths. The two views do not propagate changes between those copies.
- **File → Import PNG as painting** makes a new paint project with the decoded image on Layer 1. Treat the source as sRGB. For details see [Color and exchange](FINISH.md#color-and-exchange).
- **Ctrl+E** exports the visible composite to a new PNG. Blank pixels appear white on screen and retain transparency on export.

## Neri at drawing scale

![Detail of Neri at native pixel size. The irises, fringe and face are on separate paint layers.](Studio-289-Detail.png)

[See the complete painting in Studio](Studio-289-Neri.png). Neri is an original star courier painted from a blank 2640 × 3840 page. A private D test client sent art-directed pressure strokes to Studio's Live interface. It mirrored selected strokes and filled contours with closely spaced brush passes. These shortcuts belonged to the test client. Studio applied the marks and saved the editable journal. No imported picture, vector base or image generator was used.

The study used 1,205 accepted strokes on 15 layers. At full size the shadow beneath the belt and pouch extended into the background. A 42-stroke repair changed 15,910 pixels and left all 9,584,928 pixels outside the rectangle identical. The test reopened the painting, resumed a checkpoint with sharing off, undid the repair and redid it. Both exported PNGs matched the saved versions byte for byte.

For a similar edit, keep shading and line work on separate layers. Press **R** to draw a selection, zoom in and inspect the edge. Save a [task checkpoint](HANDOFF.md) before a longer correction. Each accepted Live stroke adds a separate undo step. Only the approved screenshots are published here under [CC0](../LICENSE-CC0).

## Brush setup

Press **P** or choose **Settings**. **Done** returns to the palette and layer list. At narrow widths the tip menu also opens the settings. **Flow** changes paint per dab. **Opacity** limits the amount built up during one stroke. **Edge** controls hardness. **Spacing** controls distance between dabs. Turn up **Smooth** to steady a shaky path. The endpoint is completed on release. For deliberate pressure taper, reduce pressure as you end the stroke.

| Purpose | Starting tip and controls |
| --- | --- |
| Ink and sharp shapes | Studio ink or Fine liner. Lower Edge for a softer boundary. |
| Shade and glaze | Soft round follows movement. Airbrush also sprays while held still. Try a wide tip with low Flow and a partial opacity ceiling. |
| Pull existing color | Smudge starts clean. Touch painted pixels and drag. Choose Wet paint to load the selected color first. Pickup changes how readily a dab takes on the local color. |
| Texture | Dry grain and Flat bristle use the original patterns. Try Split nib or Pencil for a custom pattern. Toggle the 16 strips under Nib, rotate Angle, adjust Scatter and change Seed. |

Smudge and Wet paint sample the active color layer by default. Choose **Pick up visible paint** to include other visible pixel layers, including locked ones. Both tools read the image as it stood at the start of the stroke and respect the selection. They exclude the vector base, the white paper and numerical maps. End a stroke and start another to pick up paint you just laid down. These tools simulate local paint pickup. They do not model drying or fluid transport.

On tall enough panels, choose **Fixed nib angle** to enable **Pen tilt on contact** for Split nib and Pencil. The angle locks at pen down in 22.5° steps. Without valid tilt, Studio uses the selected angle. The preview strokes on the shelf identify brush families. Make a test mark to check the exact preset.

Use **Save** and **Open** in brush setup to store a new `.gasbrush` preset or load one. It includes the tip, color, size, opacity, texture, seed and dynamics. The target layer, selection, tilt switch and visible layer pickup stay local to the workspace. Loading a preset starts with fixed angle and active layer pickup. Use a new filename to preserve older presets.

## Materials

Choose **Materials** for a separate document. Select **Surface** above the map list to repeat the tile, offset its seams, set physical scale, change the light or paint linked values alongside the base color. See [Material authoring](MATERIALS.md) for all channels, orientation and export conventions. Choose **Surface → Land** for [terrain weights and tile packs](TERRAIN.md).

## Native storage and current boundaries

The Windows application and tests use the shared BetterC raster module and the existing Direct2D and Windows PNG interfaces. New documents use a separate .gaspaint container. Existing .genart versions and command formats retain their own readers. A new paint file holds a versioned header, optional embedded vector or decoded PNG bytes and a sequence of checksummed records. Each record contains its base revision, operation and any brush settings and timed samples needed for replay. Undo and redo change the same reversible history. Recognized short tails allow inspection and saving a new copy of the complete prefix. Corrupt complete records and unknown versions are refused. No repair is written to the source.

The current working format uses 16-bit normalized linear premultiplied RGBA and independent scalar planes, with 128-pixel tiles allocated on demand. A document has a 512 MiB journal limit, a 128 MiB undo budget and a 1.5 GiB tile and stroke staging limit. A stroke has at most 65,536 samples and a bounded dab workload. Limits reject edits instead of silently flattening work. Large journals replay on open. Saving a copy preserves journal size. Layer locks, visibility, selection, zoom and brush presets are session settings. Keep backups before testing new builds.

This build reads earlier paint journals and extends them with layer settings, masks, area edits, material settings and linked strokes. Earlier builds may refuse a file containing new records or PNG source data. Save a working copy before editing an older project.

See [Live painting](PAINT-LIVE.md) for scoped inspection, proposals, direct painting and takeover with a compatible local client. The native tests use a scripted input route and simulated pressure and tilt samples. Physical pen validation, freeform selection, material exchange and finished illustration trials require their own checks. See [the existing vector guide](GUIDE.md) for the earlier workflow.
