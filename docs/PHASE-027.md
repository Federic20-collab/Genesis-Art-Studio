<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 027 · Pencil brush library

## Try a brush

Press **Shift+B** or choose **Library → Brushes**. Each sample shows the color, taper, opacity and pressure of a stroke. Width is scaled to fit the sample. The number under each sample identifies its slot. Click a brush, draw on the page and press **W** to adjust how the width changes from start to finish.

| Slot | Starting width | Ink | Opacity | Steady | Suggested use |
| --- | ---: | --- | ---: | --- | --- |
| 1 | 5 px | Graphite | 100% | Off | Fine outlines |
| 2 | 18 px | Navy | 100% | Low | Pointed ends |
| 3 | 36 px | Blue | 100% | High | Long, smooth accents |
| 4 | 54 px | Teal | 68% | Low | Two broad strokes of color in one line |
| 5 | 28 px | Coral | 92% | Off | A line that narrows to a point |
| 6 | 76 px | Violet | 32% | High | Translucent shading |

## Use your own settings

| Action | Result |
| --- | --- |
| Click a sample | Switch to Pencil with the brush settings. Existing artwork stays unchanged. |
| **Shift-click** a sample | Replace that slot with the current Pencil settings or the selected open curve's appearance and current stabilizer. |
| **Ctrl-click** a sample | Apply it to one visible, unlocked open curve selected in Edit mode. **Ctrl+Z** restores the previous appearance. |
| **Ctrl+Shift-click** a sample | Replace just that slot with its starter brush. |
| **L** | Open or close the library. |

**Keyboard** — **Shift+B** focuses the first slot when available. Move between slots with **Tab** or **Shift+Tab**. Use **Enter** to choose, **Shift+Enter** to save, **Ctrl+Enter** to apply or **Ctrl+Shift+Enter** to restore the starter brush.

For a custom brush, choose slot 3, set a new width, change the stroke color and drag down a few dots on the pressure graph. Press **S** to cycle stabilization. **Shift-click** the slot where you want to keep those settings. Switching palette tabs leaves the saved brushes intact.

A brush stores width, stroke RGB, opacity, taper, nine pressure values and stabilization. A cut curve supplies the pressure values along its surviving piece. The chosen taper runs across the entire new line. Stabilization affects drawing only. Applying a brush preserves the existing anchors, handles, name, layer order, group and coat.

## Saving

**A slot replacement takes effect immediately and cannot be undone with drawing Undo.** Studio saves the library under `%LOCALAPPDATA%\Genesis Art Studio\Brushes.gasbrushes`. The library is shared across drawings on this Windows account. Each open window loads its own copy at startup. If another window has changed the file, reopen Studio before saving more brushes. A damaged file stays intact and Studio shows the starter brushes until you repair the file and reopen the program.

Changing a brush leaves existing artwork alone. Drawings store the resulting ink and geometry. No brush file is needed to open them. Pressure data requires [Phase 026](PHASE-026.md) or later. Manual drawing edits still use **Ctrl+S**.

## Live and assistants

Call `studio_brushes` to read the six slots and the current revision. Use the actual revision for each request. The artist controls saved slots. An assistant can use them without changing active Pencil settings. In Edit mode the toolbar follows the selected curve when an assistant restyles it.

For example, `studio_brush_stroke` draws a line in one saved edit. Optional per-point pressure values from 1 to 100 multiply the slot's pressure profile.

```json
{"revision":42,"slot":3,"points":[[180,450],[800,320],[1420,460]],"pressure":[70,100,80]}
```

To restyle an existing open curve, supply its ID and the latest revision to `studio_apply_brush`.

```json
{"revision":43,"id":12,"slot":4}
```

The [Live pipe](LIVE.md) accepts `brushes`, `42 brush-stroke 3 smooth 3 180 450 800 320 1420 460 pressure 70 100 80` and `43 apply-brush 12 4`. Check the returned IDs and revision before editing again. Saving a slot in Studio changes the revision, so inspect the library again if a command reports `stale`.

[Brush tests](../tests/brush_tests.d) cover reusable settings, drawing, Undo and file conflicts. [Live](../tests/live_tests.d) and [MCP](../tests/mcp_tests.d) tests cover all three brush operations.
