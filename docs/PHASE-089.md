<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 089 · Import height guides in a modeling scene

Press **Ctrl+P**, enter the [figure height](PHASE-088.md) and save a 3D ZIP. Extract the files together. For a scene with both artwork and guides, import `References.obj` and then import `Landmarks.obj` separately. Use the same axis settings and unit scale for both imports. You can also import either file on its own.

In Blender, keep the OBJ option to split by object enabled. Look in the Outliner for **Crown**, **Shoulders**, **Waist**, **Hips**, **Knees** and **Ground**. Hide individual levels as needed. Each cross spans one average column width and meets the vertical center line at its middle vertex.

## Check the alignment

In the OBJ files the vertical coordinate is Y. With Blender's usual OBJ conversion, the vertical coordinate becomes Z. Ground is at zero. For a 1,725 mm figure the crown is at 1.725 m. If shoulders are 15% down from the crown, their cross is at 1.46625 m. Use the `model` section in `Views.json` to check your own measurements.

The crosses are line meshes with no material or faces. They carry no rig or animation. **Shift+F8** adjusts the layout for the next export. Existing scenes stay independent. The PNG files remain free of guides and **Ctrl+Shift+P** still makes a [2D pack](PHASE-086.md).

## Windows verification

On 16 December 2026 the Windows tests checked the six names, five vertices and four edges per level. Offline Blender 5.3.1 imported nine textured planes and eighteen separate wire crosses across three empty scenes. A single view and four equal views used 1,000 mm. The uneven 1603 × 1001 sheet used 1,725 mm and a shoulder guide at 15%. All heights, arm lengths, centers, axes and texture links matched, including the 1.46625 m shoulder level. Two exports of the same four views had identical SHA-256 values. The checks called the exporter directly and left the save picker closed.

## Next check

Extracted files from different exports can have the same names. A mismatched texture or layout can silently change the reference. Include an automatic list of file sizes and fingerprints in each export so a recipient can check which files belong together. [Phase 090](PHASE-090.md) records the contents of both pack types automatically.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
