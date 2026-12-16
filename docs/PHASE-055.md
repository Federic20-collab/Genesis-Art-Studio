<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 055 · Figure guides

Use a common height scale for several views of a figure on one page. Press **F7** to show or hide the guides. Start with a blank landscape canvas to see the whole sheet.

## Set up the sheet

Choose **File → Figure guides → Set proportions…** or press **Shift+F7**. **Apply** shows the new layout. **Cancel** leaves the previous layout and visibility alone.

| Setting | Range | Starting value |
| --- | --- | --- |
| View columns | 1 to 4, in order from Front to Side, Back and Three-quarter | 3 |
| Height in heads | 2 to 12 in half steps, such as 7.5 or 7,5 | 7.5 |
| Top and bottom margin | 0 to 25% at each end | 6% |
| Half-head divisions | On or off | On |

The stronger horizontal lines mark the top and the ground. Numbered marks count heads down from the top. Fainter lines mark half steps. Each column has a center line. The units are a drawing aid and you choose the proportions. For instance, on a 1600 × 1000 page with 10% margins and eight heads, the figure spans Y 100 to 900. Each head takes 100 pixels. Four column centers sit at X 200, 600, 1000 and 1400.

## While drawing

Zoom or pan as usual. The lines stay at drawing coordinates. Labels and subdivisions disappear when there is too little room for them. The guides follow the current page size. They never move or snap objects. Changing proportions repositions only the guides.

Artwork covers the guides. Use **F4** to review the drawing by itself. The [Navigator](PHASE-054.md), eyedropper, PNG framing, Live previews and exported files omit the guides. These settings last for this editor session and apply across pages. Reopening the app starts with the guides hidden. From Phase 058, [save the layout](PHASE-058.md) with **Ctrl+F8** and reopen it with **Ctrl+F7**.

## Windows verification

On 16 December 2026 the standalone editor opened on a blank page with only Windows directories on PATH. **F7** showed three columns and 7.5 heads. **Shift+F7** opened the settings. A fifth column disabled Apply and displayed the allowed range. Setting four columns and eight heads enabled Apply. The page then showed Front, Side, Back and Three-quarter with common marks from 0 to 8. The object count stayed at zero and Undo stayed disabled.

## Next check

Uniform head units do not mark individual landmarks such as a shoulder or knee height between divisions. Let the artist set shared landmark lines independently, then check whether changing one preserves every other level and the underlying drawing. [Phase 056](PHASE-056.md) adds adjustable landmarks.

[Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
