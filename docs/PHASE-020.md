<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 020 · Canvas eyedropper

![The Pick tool showing a magnified mint highlight in Lagoon Prism](Studio-020.jpg)

## Pick a color

1. Choose **Stroke** or **Fill**. With no object selected the color goes to the drawing tool. Select one editable object to recolor it. On a gradient, press **J** and choose a stop to edit just that color.
2. Click **Pick** beside the swatches or press **I**. A crosshair marks the pixel. The magnifier shows a 9 × 9 neighborhood, the RGB value, alpha and destination. Use the wheel to zoom or the middle button to pan.
3. Click or drag and release on a painted pixel. **Esc** or right-click cancels. **Ctrl+Z** undoes a change to an object in one step. Save manual edits with **Ctrl+S**.
4. To keep the sampled color, open **Library → Personal** and Shift-click a color slot. This replaces the previous slot immediately. [Phase 019](PHASE-019.md) explains the personal palette.

## Artwork or white page

**I** samples the visible layers on transparency. **Shift+I** or Shift-clicking **Pick** includes the white page. Switch between modes while the eyedropper is active. Transparent pixels show **Empty** and leave the tool active. On white, a blank area yields `#FFFFFF`.

The sample comes from the same 1600 × 1000 render as PNG export. It excludes the interface, grid, selection handles and hidden objects. Locked objects remain visible and can supply colors. Picking changes only RGB and enables the chosen paint. It preserves opacity and gradient geometry. On a gradient, **Fill** changes its first color. In **J** mode the active stop takes priority. Open curves accept stroke colors only.

## Live and assistants

**studio_sample** is read-only. Pass integer `x` from 0 to 1599 and `y` from 0 to 999, measured from the top left. The optional `background` defaults to `transparent`. Use `white` for the page color. The result includes a revision, coordinates, background, RGB color or null, and alpha from 0 to 255.

**studio_pick** accepts the same coordinates and background plus a revision, object ID and `target` of `stroke`, `fill` or `stop`. For a stop, include the one-based `slot`. For example, to apply a color to the second stop of object 25 at revision 42, use

```json
{ "revision": 42, "id": 25, "target": "stop", "slot": 2, "x": 899, "y": 655 }
```

The [Live client](LIVE.md) can read the pixel directly with `.\build\studio-mcp.exe --live "sample 899 655 transparent"`. A single pick command samples and applies the color against the same revision. A changed drawing saves and redraws immediately. Empty pixels, locked targets, stale revisions and invalid stops leave the drawing unchanged. Inspect the current state before retrying.

[Pixel tests](../tests/sample_tests.d) cover transparency, compositing, view conversion and Undo. [Live tests](../tests/live_tests.d) check revision handling, rendering errors and map reuse. [Bridge tests](../tests/mcp_tests.d) exercise both tools on an isolated drawing.
