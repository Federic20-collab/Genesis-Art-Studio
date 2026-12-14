<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 018 · Multi-stop gradients

## Make a translucent band

1. Draw an oval with **O**. Press **J** to open the gradient editor. **Linear** follows the line between the handles. **Radial** uses the first handle as the center and the second to set the radius.
2. Click near the middle of the top color bar. A new stop samples the existing gradient. Choose a contrasting swatch in the bottom palette or press **K** for a custom color.
3. Drag the bottom **Stop α** slider to 40%. The checkerboard in the top bar shows where the fill becomes transparent. The number beside the bar is the selected stop's position.
4. Drag the new dot on the bar or canvas. Moving an interior dot keeps the axis in place. Drag either endpoint on the canvas to change the axis. Drag away from handles to draw a new axis. **F4** previews the result without guides.
5. Press **J** or choose **Done** to return to regular editing. Choose **Fill** for the overall opacity. A 40% stop inside a 50% fill gives 20% opacity at that position. The outline retains its own opacity.

## Explore Lagoon Prism

[View the Phase 018 editor with the Objects panel open](Studio-018.jpg).

![Lagoon Prism with a violet pupil, turquoise iris and warm reflection](../art/eye-001/Lagoon-Prism.png)

Open the [editable drawing](../art/eye-001/Lagoon-Prism.genart) and choose **Save as** to make a working copy outside the project. Press **Ctrl+F**, enter `#31`, press **Enter**, then **J**. Press **X** to cycle through the five stops in the pupil. The final blue stop has 84% opacity. Press **J** to finish. Repeat with `#67` to explore a radial highlight or `#25` for the six-stop band in the lower iris.

Studio saved seven individual Live edits on a copy of [Lagoon B](../art/eye-001/Lagoon-B.genart). The [example tests](../tests/eye_tests.d) reopen the drawing and check that all 137 original objects keep their geometry, order and other properties. Five linear and two radial gradients contain 36 stops in the [SVG](../art/eye-001/Lagoon-Prism.svg). The exported 1600 × 1000 transparent PNG matched the full-size Live preview byte for byte.

## Controls

| Action | How |
| --- | --- |
| Add at a chosen position | Click between stops on the top bar. Drag in the same gesture to position it. |
| Add in the widest gap | Click **+** or press **Insert**. |
| Select | Click a dot or press **X** repeatedly to cycle through all stops, even when they overlap on screen. **Start** and **End** select the endpoints. |
| Fine adjustment | Use the wheel over the color bar or the left and right arrows for one position point. When the opacity slider has keyboard focus the arrows adjust opacity. |
| Remove | Click **−** or press **Delete** in gradient mode. Only interior stops can be removed. |
| Reverse | **Swap** mirrors the positions and reverses the order of colors and their opacities. |
| Refit | **Reset** fits the axis to the shape. It leaves the stop list intact. |
| Cancel or undo | **Esc** during a drag restores its starting state. **Ctrl+Z** reverses one completed edit. **Ctrl+Y** restores it. |
| Return to a single color | **Solid** keeps the start RGB and the overall fill opacity. |

A gradient holds two to eight colors. Endpoints stay at 0% and 100%. Interior positions are whole percentages and cannot cross a neighbor. Only filled, unlocked closed shapes support gradient editing. Use Objects to select a fully transparent shape.

## Assistant editing

Connect a compatible assistant to [Live](LIVE.md) on a saved working copy. Read `studio_get` and inspect `object.gradient.stops`. Use `studio_stops` to replace the complete list on an existing gradient in one save. Read the updated preview with `studio_preview`. Example arguments use an illustrative revision and ID.

```json
{
  "revision": 42,
  "id": 67,
  "stops": [
    { "position": 0, "color": "#FFFFFF", "opacity": 100 },
    { "position": 42, "color": "#CCEEFF", "opacity": 75 },
    { "position": 100, "color": "#0077AA", "opacity": 0 }
  ]
}
```

Use the same `stops` array with `studio_gradient` alongside mode, start and end, or within `studio_create_shape.gradient`. The two endpoint colors then come from the list. Any explicit endpoint colors must match. Changing only the axis with the older gradient command preserves the existing interior stops and endpoint opacities. Stop replacement preserves the fill switch, axis, shape geometry and overall opacity. Locks and Live revision checks still apply.

## File compatibility and verification

Files with interior stops or reduced stop opacity use `GenesisArtStudio 6`. Each active gradient has a `stops` line giving the total count and ordered triples of position, RGB and opacity. Endpoint colors must match the paint and gradient records. The writer selects the earliest compatible format. Studio continues to read versions 1–5. Older builds cannot read version 6.

The [stop tests](../tests/stop_tests.d) cover insertion, clamping, transparency, hit testing, reversal, lock protection and history. [Document tests](../tests/document_tests.d) check invalid lists, maximum capacity and round trips. [Export checks](../check.ps1) compare actual linear and radial pixels, a zoomed preview and SVG stop attributes. Recovery and assistant tests use isolated files.

A manual test added a yellow stop at 41%, set its opacity to 33%, then moved it to 66% on the canvas. Delete removed the stop and one Undo restored the exact color, position and opacity.
