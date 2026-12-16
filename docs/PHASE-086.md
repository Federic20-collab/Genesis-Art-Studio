<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 086 · Export all figure views

Set the number of views with **Shift+F7**, or load a layout with **Ctrl+F7**. Press **Ctrl+Shift+P** or choose **File → Export figure views as ZIP**. Pick a new `.zip` name. Studio suggests the drawing name followed by ` - Views`. Extract the ZIP to use its files.

| File | Contents |
| --- | --- |
| `Front.png`, `Side.png`, `Back.png`, `Three-quarter.png` | One transparent PNG per configured column, in order from the left. A three-column layout ends at Back. |
| `Layout.gasguides` | The [reusable figure proportions and landmarks](PHASE-058.md). |
| `Views.json` | Original sheet size, crown, ground, landmark heights and the position of each image. |

Each PNG keeps the complete page height, including transparent margins. Blank columns are included. Only the artwork in the working scene is rendered. The saved comparison, guides, handles, checkerboard and grayscale display stay out of these PNGs.

## Alignment

All sizes and positions use pixels measured right and down. The JSON fields `x` and `y` give the top-left corner on the original sheet. The `axisX` of each view is local to that PNG. Add `x` to recover the exact center on the sheet.

The crop uses [shared integer edges](PHASE-059.md) at the original resolution. For example, a 103-pixel sheet split three ways gives widths of 34, 35 and 34. No column overlaps the next. If the page has fewer pixels than views, choose fewer views or widen the page.

Use a new archive name each time. The export leaves existing files, guide settings, the open drawing and its Live connection alone. Keep the editable `.genart` file separately.

## Windows verification

On 16 December 2026 a temporary D exporter loaded a separate Lagoon Prism copy with only Windows on the launch path. Two four-view exports produced the same SHA-256. The Windows archive reader found four 400 × 1000 PNGs at X offsets 0, 400, 800 and 1200. A single-column run recorded a 1600 × 1000 front view. The build separately decoded all three PNGs in an odd-width test archive and checked both shared edges, their fractional centers and the transparent margins. The save dialog was not manually exercised.

## Next check

Placing the PNGs on reference planes in a modeling application still takes manual alignment. Test a separate optional export with textured planes, a shared ground level and one scale for all views. Keep it independent of external programs and existing models. [Phase 087](PHASE-087.md) adds an optional OBJ and material handoff with a shared ground and scale.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
