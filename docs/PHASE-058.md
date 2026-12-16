<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 058 · Save and reopen figure layouts

Keep a set of proportions for a character or a project and use it on several drawings.

1. Choose [figure proportions](PHASE-055.md) with **Shift+F7**. Use **F8** to show the [landmarks](PHASE-056.md) and drag their labels into position.
2. Choose **File → Figure guides → Save layout as…** or **Ctrl+F8**. Give the layout a name, such as `Front and side.gasguides`.
3. With any drawing open, choose **File → Figure guides → Open layout…** or **Ctrl+F7**. The guides appear on the current page. **F7** hides them again.

The layout stores the column count, height, margin, half-head division preference, four landmark percentages and whether to show the landmarks. You can save while the sheet is hidden. Loading always shows the sheet and restores the landmark preference.

Coordinates adapt to the page. A waist at 44% with 10% margins falls at Y 452 on a 1000-pixel page and Y 904 on a 2000-pixel page. A connected assistant can read the adjusted positions using [studio_guides](PHASE-057.md).

The file holds no artwork, object names, paths, page dimensions or zoom. Save an edited drawing separately with **Ctrl+S**. Applying a layout leaves the drawing's Undo history intact. Changes to a layout stay in the current session until you save them. A canceled or unreadable file leaves the current settings alone.

## Layout file

Version 1 uses a short text record with the following fields in order. The height counts half heads, so 16 means eight heads. The two display switches use 0 for off and 1 for on.

```text
GenesisArtStudioGuides 1
columns 4
halfHeads 16
margin 10
divisions 0
landmarks 1
shoulders 18
waist 44
hips 51
knees 75
```

## Windows verification

On 16 December 2026 the standalone editor opened a copy of Lagoon Prism with only Windows directories on PATH. With Shoulders set to 23%, **Ctrl+F8** suggested `Lagoon Prism.gasguides` beside the drawing. The saved text recorded 23%. After changing the active height to 18%, **Ctrl+F7** restored the 23% label and the editor reported that the layout loaded. The original drawing stayed open with 137 objects, no Undo entry and the same SHA-256.

## Next check

Preparing individual reference views still requires typing each column's bounds. Offer the current layout's columns directly in PNG region framing. Check that adjacent columns cover odd page widths exactly once, share the same vertical alignment and leave guides out of the image. [Phase 059](PHASE-059.md) adds column framing.

[Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
