<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 024 · Pencil stabilization

## Draw a steadier line

Choose **Pencil** (`N`). Click **Steady** beside the opacity slider or press **S** to cycle through the three settings. In a narrow window, the button reads **S Off**, **S Low** or **S High**.

| Setting | When to use it |
| --- | --- |
| **Off** | Keep the original Pencil response for small accents and sharp turns. Studio starts here. |
| **Low** | Reduce small hand movements on shorter lines. |
| **High** | Smooth a longer outline. Tight bends can become rounder. |

Start a drag and watch the line follow the pointer. The first and last points stay where you place them on the page. A short section near the tip can change as new points arrive. Hold **Shift** when you start to fit the resulting line more closely. Zoom in for finer control. **Esc** cancels a stroke. **Ctrl+Z** removes a finished stroke in one step.

The setting stays in the current Studio window when you switch tools. Changing it leaves existing strokes and history untouched. **Ctrl+S** still saves your drawing. Only the resulting editable curves go into the file. The stabilizer adds no new file format or pressure data.

## Live and assistants

For `studio_pencil`, set the optional `stabilizer` to `off`, `low` or `high`. Omit it for the original behavior. A request never changes the artist's controls. Each accepted stroke saves and redraws in one operation.

```json
{
  "revision": 42,
  "color": "#1675AE",
  "width": 7,
  "mode": "fine",
  "taper": "even",
  "stabilizer": "high",
  "points": [[10,100],[14,103],[18,97],[22,103],[26,97],[30,103],[34,97],[38,103],[42,100]]
}
```

The [Live pipe](LIVE.md) accepts an optional `steady LEVEL` after the last coordinate. Replace 42 with the current revision.

```text
42 pencil 7 even #1675AE 100 fine 9 10 100 14 103 18 97 22 103 26 97 30 103 34 97 38 103 42 100 steady high
```

Low averages up to 10 units of travel on either side of a sample. High uses up to 24. Manual strokes use screen units adjusted for display scaling. Live uses drawing pixels regardless of the artist's view. The window shrinks near either end. A point between two edges that each span at least the chosen radius is preserved, so widely spaced corners remain sharp.

## Checks

The [Pencil tests](../tests/pencil_tests.d) measure up-and-down travel on fitted curves from a deliberately shaky trace. They also check repeated previews, exact endpoints, a long drag, a sharp corner, display scaling, cancellation, Undo and Redo. [Live](../tests/live_tests.d) and [assistant](../tests/mcp_tests.d) tests cover both smoothing levels, original commands, invalid input and the saved curves.
