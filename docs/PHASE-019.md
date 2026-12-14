<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 019 · Reusable palettes and gradients

## Try a preset

1. Draw an oval with **O**. Leave **Fill** or **Both** enabled. Click **Library** by the color swatches or press **L**.
2. Choose **Lagoon** and click **Prism**. The six colors run down the shape. Press **J** and drag the endpoints to tilt the gradient.
3. Click **Iris**. The colors change and the handles stay where you put them. Choose **Halo** to try a radial fill. **Ctrl+Z** returns to the previous gradient in one step.
4. Click a stop and choose a swatch below to change its RGB. **J** exits stop editing. Outside stop editing, choose **Stroke** or **Fill** to set that paint's color.
5. Press **L** to close the library. Your chosen swatches remain in the bottom bar. **F4** temporarily hides all controls for a clean preview.

Switching tabs alone leaves the drawing unchanged. Each palette has sixteen color swatches and six gradient presets. An arrow marks a linear preset and a ring marks a radial one. The checkerboard shows transparency. The orange border identifies a matching gradient, independent of its position on the canvas.

| Palette | Gradient slots from left to right |
| --- | --- |
| Studio | Sky, Petal, Mint, Pearl, Glow, Shade |
| Lagoon | Pupil, Iris, Tide, Prism, Halo, Gleam |
| Ember | Dusk, Clay, Silk, Honey, Flame, Blush |
| Personal | Slots 1–6, initially copies of Studio |

The [Lagoon Prism study](../art/eye-001/Lagoon-Prism.genart) supplies the six Lagoon gradients from objects 31, 22, 24, 25, 26 and 67. To explore them, open a working copy and use **Ctrl+F**, enter an ID such as `#25`, then press **Enter**, **L** and **J**.

## Keep your own colors

Choose **Personal** with the library open. **Shift-click a round swatch** to replace it with the current RGB. In gradient mode this samples the selected stop. **Shift-click a gradient card** to replace it with the selected shape's gradient. A normal click uses the slot. The same actions work with Tab and Enter or Shift+Enter when the button has focus.

Saving a slot immediately replaces its previous value in `%LOCALAPPDATA%\Genesis Art Studio\Personal.gaspalette`. The library is shared across drawings on this Windows account. Saving a slot leaves the drawing and its Undo history alone. Drawing Undo cannot reverse a slot replacement. The three built-in palettes are permanent.

Studio loads the personal file when it starts. Another window changing the file causes a stale save to fail. Reopen Studio to load the newer palette. An unreadable or damaged file stays intact. The library then shows the Studio defaults in Personal and blocks writes until you restore the file and reopen Studio.

## What a preset changes

- Choose a single visible, unlocked, filled shape. A gradient copies its type, RGB colors, stop positions and individual stop opacity. It keeps the outline, overall fill opacity, geometry and object name.
- Matching gradient types retain the destination handles. A solid shape or a change of type fits the gradient to the shape. Use **J → Reset** to refit a gradient by hand.
- Each drawing keeps its own copy of the applied colors. Updating a slot leaves existing artwork unchanged. Save manual drawing changes with **Ctrl+S**. PNG, SVG and drawing formats 1–6 continue to use the existing export paths.

## Live and assistant tools

[Live](LIVE.md) exposes the four palettes for inspection. The read-only tool **studio_palette** takes `{ "palette": "lagoon" }` and returns a revision, color slots and gradient stop lists. Use **studio_preset** with the current revision, object ID, palette, target and slot. The following example applies Prism to shape 25 when the inspected revision is 42.

```json
{ "revision": 42, "id": 25, "palette": "lagoon", "target": "gradient", "slot": 4 }
```

Use `stroke` or `fill` for RGB slots 1–16 and `gradient` for presets 1–6. On an existing gradient, a fill swatch changes the first RGB. Live saves each changed drawing immediately. A personal slot save advances the revision so an assistant must inspect the new palette before reusing a stale request. Live clients can read the colors and stops in Personal and apply them to the active drawing. Only the artist in Studio can replace a personal slot.

[Preset tests](../tests/preset_tests.d) cover fitting, stop data, Undo, persistence, corrupted data and competing writers. [Live tests](../tests/live_tests.d) check revision and lock handling. [Bridge tests](../tests/mcp_tests.mjs) exercise palette inspection, preset changes and invalid input against an isolated native session.
