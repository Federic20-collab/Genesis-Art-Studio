<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 093 · Keep face guides with a figure layout

Set the [face levels](PHASE-092.md) with **Ctrl+Shift+F8**. Save the [figure layout](PHASE-058.md) with **Ctrl+F8**. Use **Ctrl+F7** to load it on another drawing. The lines adjust to the new page height and head count. The drawing stays editable and its Undo history stays intact.

## Which settings travel

The layout stores the three percentages and whether **Show face guides** is checked. Hiding just the face with **Ctrl+Shift+F7** preserves custom percentages. Hiding the entire guide system with **F7** leaves the face setting alone. Opening a layout shows the guide system again.

When the face is disabled and the three values are at their defaults, Studio keeps writing the original version 1 layout. Opening version 1 resets the face to hidden with the defaults of 50%, 70% and 82%. Other layouts use version 2 and need Phase 093 or later. They add four fields after the knee line.

```text
face 1
eyes 42
nose 68
mouth 85
```

## Bring the levels into a modeling scene

Both [view packs](PHASE-090.md) include `Layout.gasguides`. With face guides enabled, `Views.json` includes the three page positions under `face`. The 3D pack also records heights in meters under `model.face`. Import [Landmarks.obj](PHASE-089.md) to see **Eyes**, **Nose** and **Mouth** as separate wire crosses. Each matches the corresponding line length on the sheet.

To export only the six body crosses, switch off the face overlay before exporting. The transparent images stay free of all guides.

## Windows verification

On 16 December 2026 both visible and hidden custom values survived a save and reload. Invalid face data left a valid file intact, and returning to the original body-only layout reproduced the original bytes. Offline Blender 5.3.1 imported two six-guide and two nine-guide packs. The 1,725 mm figure at 7.5 heads placed the eye, nose and mouth crosses at 1.6284, 1.5686 and 1.5295 m. A narrow 301 × 1001 sheet verified the width limit on all three crosses. Matching 2D and 3D packs had identical image and layout bytes. The checks exercised file operations directly and left the desktop pickers closed.

## Next check

An assistant can read body landmarks but lacks the custom face levels. Include current facial percentages and exact page positions in Live inspection so an assistant can place an edit without estimating heights from an image. Check read-only access and existing clients. [Phase 094](PHASE-094.md) adds an optional read and guarded alignment to those levels.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
