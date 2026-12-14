<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 026 · Pressure-sensitive Pencil

## Try a variable line

Choose **Pencil** (`N`). Set **Width** to about 48 px and choose **Even** so the ends stay visible. A pressure-sensitive Windows pen can now make a thin line with a light touch and a thicker line when you press harder. A mouse or pen without pressure readings starts at 100%.

To vary the width with a mouse, press **W** or click **Pressure**. Drag across the nine dots. The leftmost dot controls the start of the line and the rightmost controls the end. Drag down for thinner ink and up for thicker ink. The percentage appears while you drag. Press **W** again or click **Done** to return to the taper controls. Draw a line to try the profile.

A 60 px brush at 50% pressure makes a 30 px line before taper. A physical pen reading of 50% with the same profile gives 15 px. **Reset** returns all nine points to 100%. In the smallest window the pressure button reads **W** and Reset reads **100**.

## Edit a stroke

Choose **Edit** (`V`), select one unlocked open curve and press **W**. Drag a dot or sweep across several to see the width change on the canvas. Release to keep the change in one Undo step. **Esc** during a drag restores the previous profile. **Reset** affects only the selected piece. Hidden, locked and closed objects cannot be adjusted this way.

In Pencil mode the graph sets the brush for future strokes in this window. It does not change existing artwork or add an Undo step. A long Pencil stroke may consist of several curves. The brush spans the full gesture. Each fitted curve can be edited separately afterward.

## Files and limits

Drawings with variable pressure use [format 9](ARCHITECTURE.md#pen-pressure). Use **Save as** for a separate copy before sharing with someone on an older build. Plain strokes keep the earlier format. SVG, PNG and previews follow the same outline. Erasing preserves the width of the retained portions. Closing a curve discards its pressure profile along with its taper interval.

Studio stores nine values per fitted curve. Very short changes in pressure can smooth out. The pen input uses Windows pointer messages. A driver that supplies only mouse events cannot send pressure to Studio.

## Live and assistants

For `studio_pencil`, pass one whole percentage from 1 to 100 for each point. Omit the list to use full pressure. Use the latest revision.

```json
{
  "revision": 42,
  "points": [[200,500],[800,500],[1400,500]],
  "pressure": [10,100,20],
  "color": "#345CBB",
  "width": 64,
  "taper": "even"
}
```

For `studio_pressure`, supply the current revision, an open curve ID and nine percentages in drawing order.

```json
{"revision":43,"id":12,"levels":[100,80,40,20,10,20,40,80,100]}
```

Each accepted change saves automatically. The equivalent [Live](LIVE.md) commands are shown below. Substitute the current revision and the returned curve ID before each edit.

```text
42 pencil 64 even #345CBB 100 smooth 3 200 500 800 500 1400 500 pressure 10 100 20
43 pressure 12 100 80 40 20 10 20 40 80 100
```

[Pressure tests](../tests/pressure_tests.d) cover synthetic pen readings, continuous joins, profile editing and erasing. [Document](../tests/document_tests.d), [Live](../tests/live_tests.d) and [MCP](../tests/mcp_tests.d) tests check persistence, invalid values and rendered width.
