<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 087 · Export 3D reference planes

Use this when a drawing already has its views arranged in columns. Studio prepares aligned, flat, textured surfaces for use as modeling references. You still make the model yourself.

1. Choose **Shift+F7** and set the number of views, proportions and vertical margins. Align the figure with the crown, ground and column centers.
2. Press **Ctrl+P** or choose **File → Export 3D reference planes**. Choose a new ZIP filename.
3. Extract the whole ZIP. Keep `References.obj`, `References.mtl` and the PNGs in the same folder.
4. In a separate modeling scene, import the Wavefront OBJ file. In Blender, use material preview to inspect the textures. Hide any planes that obstruct the view you want to work on.

## Coordinates

The OBJ uses Y up. The front faces +Z, the side +X, the back −Z and the three-quarter view faces halfway between front and side. Each surface sits behind the origin when viewed from its named direction. The ground is at zero and the crown is one unit above it. The vertical margins continue above and below the figure.

The exported PNGs keep their original aspect ratios. Each object uses the fractional horizontal guide center to compensate for rounding at a shared column edge. The materials use the same local PNG for color and opacity.

## Scope

This is a one-way export. Changing the drawing leaves previously exported files intact. Export another ZIP under a new name to share a later version. Keep the editable `.genart` file. For PNGs and placement data alone use [Ctrl+Shift+P](PHASE-086.md).

The archive contains your drawing’s visible views and numeric settings. Studio does not include an external model, launch Blender or connect to a network. Blender is a separate application with its own terms.

## Windows verification

On 16 December 2026 a temporary D export host used only Windows on its launch path. A separate offline Blender 5.3.1 process imported the OBJ files into empty scenes for a one-column sheet, a four-column sheet and a 1603 × 1001 sheet split four ways. All nine planes passed checks for facing direction, ground and crown alignment, UV corners, PNG dimensions, color and alpha links. A first import with only a color map left opacity disconnected. The explicit opacity map fixed that and the final files passed fresh imports. No existing model or user scene was loaded. The file picker and visual material preview were not manually exercised.

## Next check

One normalized unit is convenient for comparing proportions. A measured modeling scene needs a chosen real-world height and an explicit conversion for every landmark. Test configurable millimeter input and verify the resulting scale after import without changing the editable sheet. [Phase 088](PHASE-088.md) adds a height dialog and measured landmark coordinates.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
