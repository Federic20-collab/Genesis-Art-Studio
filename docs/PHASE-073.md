<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 073 · Grayscale view

Press **Shift+F5** or choose **File → Grayscale view** to check how well an outline, highlight or shadow stands out without hue. Press **Shift+F5** again to return to full color. The title bar identifies grayscale mode.

Try this with [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart). Look at the bright rim near the bottom of the iris. Switch between color and grayscale to compare it with the white reflections.

- Studio combines layers, opacity, masks, Multiply and Screen before converting the displayed artwork. The weighted average uses 21.26% red, 71.52% green and 7.22% blue. The original alpha stays intact.
- The [Navigator](PHASE-054.md), [reference pane](PHASE-071.md) and Clean view follow the same setting. **F5** still toggles the transparency grid. Tools and guides keep their colors.
- Picking a color still samples the original drawing. You can edit and watch Live changes in grayscale. Returning to color shows all the edits.
- The display setting creates no Undo entry. Saved drawings, PNG and SVG exports and ordinary assistant previews keep their colors.

## Windows verification

On 16 December 2026 the Windows candidate opened the isolated Lagoon Prism test drawing with only Windows directories on PATH. With Navigator open, Shift+F5 switched the drawing and its thumbnail to grayscale together. The palette stayed in color, Undo remained disabled and the title displayed the shortcut. Shift+F5 in Clean view brought the full colors back. The file kept its original SHA-256.

## Next check

An assistant evaluating the same shadows still receives a color preview. Test an optional grayscale request for local Live and MCP previews. Keep the default preview in color, preserve alpha and confirm that a read-only request leaves the artist’s display and drawing untouched. [Phase 074](PHASE-074.md) adds opt-in grayscale to both read-only preview paths.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
