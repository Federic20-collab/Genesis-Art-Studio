<!-- SPDX-License-Identifier: CC0-1.0 -->

# Material authoring

Choose **Materials**. The first edit saves a local draft. For a named document, use **Ctrl+N**. **Paint** returns to the separate painting. **Surface** above the material channels opens the Tile, Link, Maps, [Land](TERRAIN.md) and [3D](PROJECTION.md) panels. **Edit** opens the [area, mask and history tools](FINISH.md).

## Paint through a seam

1. Open **Surface → Tile**. Enable **Wrap brush**. Brush samples now continue across opposite edges and corners. Pickup for wet paint and smudge follows the same rule.
2. Choose **Offset** to move the original corner to the middle of the canvas. Paint across it. Choose **3 × 3** to inspect and edit nine repetitions of the same tile. No copies are created. A wide brush can cross the same pixel more than once.
3. Choose **Single** for the original coordinates and rectangular selection. Clear any selection before switching to Offset or 3 × 3. Wrapping still respects a selection in Single view. Repeated views without Wrap brush are for inspection.
4. Choose **Normals** to check slope direction or use the arrows around **Light** to move between eight light directions. **Channel** returns to the current paint target. View changes and scale changes leave the source pixels intact.

## Paint several maps with one stroke

Open **Link**. Click Height and Roughness and adjust their target percentages. Choose **Paint base color** and **Back to tools**. Choose a color and paint. The linked values share the color dab's coverage, shape, opacity, selection and edge protection. The base eraser clears the linked values. A locked target blocks the whole group. **Ctrl+Z** restores all affected planes together.

To make something glossier without changing its surface, choose **Roughness**, select a dark value and paint. Links apply only to brush and eraser operations on Base color. Area operations and individual map strokes affect just their target. **Unlink all** restores independent base strokes. Links, values, wrapping and physical settings are saved with the document and support undo. Earlier builds can reject new records. Use a copy when upgrading.

## Read the data

Each numerical plane stores 16-bit unsigned data, separate from linear color. **Maps** selects all eight numerical channels and controls their locks. **Back to tools** exposes the current value and sampler. Base color uses the same paint controls as an illustration.

| Target | Interpretation |
| --- | --- |
| Base color | Linear premultiplied RGBA. PNG color uses sRGB. |
| Height | Zero through 65535 span the chosen relief range. Zero height sets the reference level. |
| Roughness | Low values are smooth and high values are rough. |
| Metallic | Zero is dielectric. The maximum is metal. |
| Occlusion | Shadow amount. Zero is unoccluded. Invert for applications expecting white in open areas. |
| Opacity | Separate coverage data for a cutout. Export this map separately from base color alpha. |
| Emission | Scalar strength for the simple light preview. |
| Normal X and Y | Optional per-component overrides. Zero releases the override. 32768 is neutral. Erase fully to restore derivation. |

The declared width is in millimeters. The height of the tile follows its aspect ratio with square texels. Density is 1000 times pixel width divided by millimeter width. Relief is in micrometers. The surface height in millimeters is (sample − reference) × relief / 65,535,000. The default width is one meter and the default full relief range is ten millimeters.

The normal preview derives central differences at the current physical scale on demand. A change to height or scale affects the next render. There is no stored derived copy to go stale. Turning off wrapping clamps edge samples. The horizontal tangent points right. The vertical tangent points up while texture rows run down. **Normal Y down** flips green in the preview and exported normal image. Manual components persist across height edits. Studio reconstructs positive Z and normalizes. A flat normal exports as RGB (128, 128, 255).

## Export and checks

Choose **Channel** and the desired map, or choose **Normals**, then **Export PNG**. An active Light view exports the lit inspection image. Export always writes one tile in original coordinates, including when Offset or 3 × 3 is visible. Scalar PNGs use 8-bit grayscale codes in RGB channels. Import numerical maps as linear data. The working journal retains the 16-bit values. The light preview is a directional approximation. It has no environment lighting, calibrated emission, opacity compositing or engine-specific material conversion.

[Live painting](PAINT-LIVE.md) explains separate grants for a single channel and linked channels. The local checks compare a wrapped test tile with a continuous surface at corners, edges and center. They cover wet pickup, alpha, masks, derivatives, repeating views, lock rejection, group cancellation, undo, replay, independent roughness edits and normal PNG reading. [Terrain](TERRAIN.md) has its own tile checks. UV layout, game-engine imports and calibrated export packs require separate validation.
