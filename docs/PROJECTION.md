<!-- SPDX-License-Identifier: CC0-1.0 -->

# Painting a material on a block

Use **Materials → Surface → 3D** in Studio 0.289.1. Start on a new material or a copy. The texture you already have becomes the surface of the block. Edits change that texture. A 3∶2 document such as 1536 × 1024 gives each face a square region.

## Try a seam

1. Select **Base color**. Clear any rectangle with **Ctrl+D**. Choose Studio ink or Soft round. For a raised stripe, first link height and roughness in [Surface → Link](MATERIALS.md).
2. Choose **Block**. At **View 1**, drag across the lower half of the vertical edge in the middle. Both faces should receive one continuous stripe. **Ctrl+Z** removes the entire stroke, including linked values. Redo brings them back together.
3. Switch to **UV layout** to see where the stripe landed. The top row contains Front, Right and Back. The bottom row contains Left, Top and Bottom. Right has a mirrored horizontal axis. The first seam joins the right edges of the first two cells.
4. Return to **Block**, choose **Front** with the face arrows and enable **Paint this face only**. Make a correction at the edge. Check Right at another angle. Turn the restriction off to paint across edges again.
5. The **View** arrows cycle through eight fixed cameras, four above and four below. Change **Light** separately. Zoom in to inspect an edge, then zoom out to check the silhouette. Use **Sphere** to inspect the whole texture under curved lighting. It uses latitude and longitude and will show the atlas if you use the same material.
6. Enable **Use opacity map** to inspect cutouts. A zero value makes a surface transparent. If the view disappears, turn off the option or paint the opacity map. **Export view** saves the lit PNG with a transparent background. In **UV layout**, **Export texture** omits the guides. Keep the editable project for later changes.

## Limits and history

![The Studio Materials test paints one orange stripe over the visible edge of a block.](Studio-289-Block.png)

The brush crosses two faces in this example. The surface light changes the apparent brightness on each side. Select **UV layout** to inspect the painted regions in the texture.

Block projection supports ink, soft round, fine liner and timed airbrush, including erasure. It covers the visible faces within the projected brush. Choose a color layer, a mask or a material map. Use the flat texture for other brushes, rectangular selections and terrain work. The sphere is for inspection only.

The built-in atlas needs at least 12 × 8 pixels. At 192 × 128 and above, each island reserves four pixels on each side. Smaller layouts reserve one. The projected stroke extends its edge into the padding. Direct edits on the flat texture can change padding independently. Check the edge again after such edits. The renderer accounts for the mirrored tangent direction when shading the right face.

Stroke records store the camera and texture bounds so changing the view does not change replay. Keep a separate copy before sharing with an older build that may reject projected records. See [Live projection](PAINT-LIVE.md#surface-coordinates) for client permissions.

This tool uses the built-in block and sphere. Imported meshes, custom UV packing, arbitrary cameras and game-engine material validation remain separate work. The native checks cover a two-face stripe, isolated repair, cutouts, map alignment, replay and the eight camera positions. They measure Studio's own renderer.
