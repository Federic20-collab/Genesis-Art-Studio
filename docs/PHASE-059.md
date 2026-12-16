<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 059 · Export one reference view

Export the Front, Side, Back or Three-quarter column of a [figure layout](PHASE-058.md) without measuring the boundaries by hand.

1. Choose the number of views with **Shift+F7**, or open a layout with **Ctrl+F7**. The guides can be hidden.
2. Press **Ctrl+R** to frame a PNG. Choose **Column** or press **C** for the menu. **Ctrl+1**, **Ctrl+2**, **Ctrl+3** and **Ctrl+4** select the available views from left to right.
3. Check the orange rectangle. Selecting a column fits the page and retains the output scale. **D** sets an exact output size. **Enter** opens the PNG save dialog and **Esc** returns to the drawing.

For a matching set, keep the same output scale or fixed height for all views and choose Transparent PNG or PNG on white. Trimming can remove different margins from each image. The suggested name includes the selected view, such as `Study - Side.png`. A changed frame uses the ordinary region name.

## Shared edges

The frame uses the full page height, including the margins. The export contains the artwork inside those bounds. The measurement lines and labels are omitted. Each shared X boundary rounds to the nearest pixel edge, with ties to the right.

| View on a 1537 × 911 page | Start X | Width | Height |
| --- | --- | --- | --- |
| Front | 0 | 512 | 911 |
| Side | 512 | 513 | 911 |
| Back | 1025 | 512 | 911 |

An evenly divisible page width gives equal pixel widths. If there are fewer pixels than views, select fewer columns or use a manual frame instead.

## Assistant previews

Each entry returned by [studio_guides](PHASE-057.md) now includes a `crop` with integer `x`, `y`, `width` and `height`. Pass it directly to **studio_preview** with `scale` set to 100 for an unscaled preview. The crop is null if the page is too narrow. Check the revision and guide settings again after changing the page or layout.

## Windows verification

On 16 December 2026 the standalone editor opened an isolated copy of Lagoon Prism with only Windows directories on PATH. **Ctrl+R**, then **Ctrl+2**, selected Side at X 533, Y 0 with a 534 × 1000 frame. Enter suggested `Lagoon Prism - Side.png`. The transparent image and the Live request `preview 533 0 534 1000 100 transparent` matched byte for byte. The 163,515 bytes arrived in 28 blocks with SHA-256 `6c59af5e2f97acf7418b7e3829ad025d03b66d6dafb710ee1e60681798b490d4`. The revision, 137 objects and zero Live edits stayed unchanged. Live was switched off after the check.

## Next check

When drawing several views, a close-up of a feature in the next column takes careful panning to find. Add a way to jump between corresponding positions in neighboring columns while preserving the vertical location and zoom. Check fractional column widths and the first and last views. [Phase 060](PHASE-060.md) adds matching navigation and pointers.

[Back to the guide](../README.md) · [Region sizing](PHASE-053.md) · [Verification](TOOLCHAIN.md)
