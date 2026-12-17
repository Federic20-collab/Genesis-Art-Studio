<!-- SPDX-License-Identifier: CC0-1.0 -->

# Painting and materials on Windows

This local development build opens maximized in Paint. The original drawing editor remains available through **Vector**. **Figure** opens its pose tools. Exit the pose editor before returning with **File → Painting studio** or **Ctrl+Tab**. Finish any active vector operation and stop the vector Live session before switching. Both workspaces retain their open documents.

## Paint

Drag on the blank 2048 × 2048 canvas to begin. The first stroke creates a local project in the Paint drafts folder inside the user's local Genesis Art Studio data. **File → Open local draft** lists these projects. Each accepted stroke, Undo or Redo is automatically journaled. Wait for the saved status before quitting. If an edit is still in progress when the window loses focus, Studio cancels it.

Use **Ctrl+N** for a named document, or choose 2400 × 3200 or 4096 × 4096 from File. **Ctrl+O** opens an existing paint document. **Ctrl+S** makes and opens a new named copy. Use an unused filename for every new project and PNG. Keep the original until the result has been checked.

- **B** selects the brush. Pick one of five tips on the left or use the tip name in the toolbar. Right click opens the same list. **[** and **]** adjust diameter. The second pair of minus and plus buttons changes opacity.
- **E** erases the active plane. **I** samples a color or value. Choose a palette chip or open Color to mix a custom color.
- **R** starts a rectangular selection. Choose the brush again to paint inside it. **Ctrl+D** clears the selection. **Escape** cancels a stroke.
- **H** pans. You can also drag with Space or the middle mouse button. The wheel zooms at the pointer. **F** fits the page. Tab or F11 hides the side panels. Swap exchanges the sides.
- Choose one of four visible paint layers. Layer 1 is at the bottom. On and Off control visibility. Lock protects a layer during the current session. Free unlocks it. **Ctrl+Z** and **Ctrl+Y** undo and redo. Unlock protected layers before traveling through history.
- **File → Paint over a vector copy** takes an existing drawing and a new paint filename. The exact vector file is retained as a protected base. Open the original separately in Vector to change its paths. The two views do not propagate changes between those copies.
- **Ctrl+E** exports the visible composite to a new PNG. Blank pixels appear white on screen and retain transparency on export.

## Materials

Choose **Materials** for a separate document. Paint the base color. Choose Height or Roughness and select a grayscale value, then paint again. Metallic and occlusion are independent numerical planes. Light preview toggles a simple relief view while retaining the selected paint target. Export an individual map with Light preview off. The numerical planes store 16-bit values. PNG output currently uses eight bits per channel. This preview is an inspection aid. Calibrated physically based shading and game-engine import testing remain open.

## Native storage and current boundaries

The Windows application and tests use the shared BetterC raster module and the existing Direct2D and Windows PNG interfaces. New documents use a separate .gaspaint container. Existing .genart versions and command formats retain their own readers. A new paint file holds a versioned header, optional embedded vector bytes and a sequence of checksummed records. Each record contains its base revision, operation and any brush settings and timed samples needed for replay. Undo and redo change the same reversible history. Recognized short tails allow inspection and saving a new copy of the complete prefix. Corrupt complete records and unknown versions are refused. No repair is written to the source.

The current working format uses 16-bit normalized linear premultiplied RGBA and independent scalar planes, with 128-pixel tiles allocated on demand. A document has a 512 MiB journal limit, a 128 MiB undo budget and a 1.5 GiB tile and stroke staging limit. A stroke has at most 65,536 samples and a bounded dab workload. Limits reject edits instead of silently flattening work. Large journals replay on open. Saving a copy preserves journal size. Layer locks, visibility, selection, zoom and brush presets are session settings. Keep backups before testing new builds.

See [Live painting](PAINT-LIVE.md) for scoped inspection, proposals, direct painting and takeover with a compatible local client. The native tests use a scripted input route and simulated pressure samples. Physical pen validation, editable masks for raster layers, wet mixing, material exchange and finished illustration trials require their own checks. See [the existing vector guide](GUIDE.md) for the earlier workflow.
