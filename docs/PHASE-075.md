<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 075 · Color beside grayscale

Press **Ctrl+F11** or choose **File → Compare color and grayscale**. Both panes show the same area of your drawing. The left stays editable. The right is a read-only view of the same shapes.

- Pan or zoom on the left to inspect the same detail on both sides. A fitted drawing fits each pane. A zoomed view keeps its position and scale.
- Click **Swap** over the right pane or press **Shift+F5** to switch sides. The eyedropper always samples the original color.
- **F4** temporarily shows Clean view. **Ctrl+F11** closes comparison and keeps the left side’s display setting. **Shift+F5** returns a grayscale working view to color.
- **F11** switches to [column comparison](PHASE-071.md) when the sheet has multiple columns. Color comparison also works on single-column drawings.

The two panes share the drawing, including [Live changes](LIVE.md). The reference creates no extra objects or history. To compare light and shadow through an assistant, request a [grayscale preview](PHASE-074.md).

## Windows verification

On 16 December 2026 a standalone Windows session opened an isolated Lagoon Prism copy with only Windows directories on PATH. Ctrl+F11 showed aligned full-page color and grayscale views at 35%. A Live move shifted the small highlight in both views. Clicking Swap switched the modes without moving the artwork. Shift+F5 switched them back. A second Live move restored the original SHA-256. The drawing retained 137 objects and the selection stayed empty.

## Next check

After finding a highlight or shadow that needs adjusting, an artist may need to change several gradient stops and flat colors individually. Test lightening and darkening a selection together while preserving transparency, gradient geometry and existing layer relationships. Verify one-step Undo and the behavior of locked artwork. [Phase 076](PHASE-076.md) adds an adjustable preview for selected strokes, fills and gradient stops.

[Grayscale view](PHASE-073.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
