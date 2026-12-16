<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 165 · Rib cage and pelvis

Studio 0.165.0 adds two wireframe forms to the [pose editor](PHASE-160.md). The rust-colored rib cage follows the shoulder line. The blue pelvis follows the hip line. Use the curved center lines to judge the turn of each form before tracing the torso.

## Try a twist on Weight Shift

1. On a blank **1000 × 2000** page, load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Press **Ctrl+Shift+F9** to edit the pose. Press **G** to show the [feet and support bar](PHASE-163.md).
2. Click **Forms** or press **V**. Start with **Rib cage** and **Width**. Press **Shift+D** once to step back to **Turn**. Press **Shift+K** three times for a 30° turn.
3. Click **Pelvis** or press **C**. The field stays on **Turn**. Press **Shift+J** twice and **J** once for −25°. Watch the two center lines curve in opposite directions. The joints and feet stay fixed.
4. Choose **Done** to keep both shapes visible and return to joint controls. To compare [different proportions](PHASE-164.md), select the neck and change shoulder spacing. The rib cage follows it automatically.
5. Press **Ctrl+F8** while the pose is visible. Save a separate layout under a new name. Press **Enter** to draw over a faint guide. To reopen the saved layout, use **Ctrl+F7** outside the pose editor.

## Controls

| In Forms | Effect |
| --- | --- |
| **Rib cage**, **Pelvis** or **C** | Choose which form to edit. |
| Click the green value or press **D** | Cycle through width, height, depth and turn. Hold **Shift** to cycle backward. |
| **−** or **J**, **+** or **K** | Change by 5 percentage points or degrees. Hold **Shift** for 10. |
| **Done**, **V** or **Esc** | Return to the regular pose controls. |
| **Remove** | Clear both forms. **Ctrl+Z** restores their settings. |

| Field | Reference | Range | Rib cage default | Pelvis default |
| --- | --- | --- | ---: | ---: |
| Width | Shoulder or hip span | 40–160% | 85% | 125% |
| Height | Straight distance from pelvis to neck | 10–80% | 52% | 32% |
| Depth | This form's width | 10–100% | 65% | 70% |
| Turn | Rotation about the local vertical | −60° to 60° | 0° | 0° |

Positive turn moves the front toward the right endpoint of the tilted axis. Solid arcs show the near surface, dashed arcs the far surface. The tracing view omits far arcs. If an axis collapses, separate its endpoints to restore the missing form. The controls retain the values.

## Assistant access

Enable Live on a saved document. Read `studio_pose`. With write access and the pose editor open, use `studio_pose_forms` with `action` set to `add` and both current revisions. Repeating `add` preserves previous adjustments. To change one form, replace the example revisions with those in the latest reply.

```json
{
  "revision": 42,
  "poseRevision": 27,
  "action": "ribs",
  "width": 90,
  "height": 55,
  "depth": 60,
  "turn": 30
}
```

Set at least one field with `ribs` or `pelvis`. Omitted fields keep their values. Each edit is one guide Undo step. Use `remove` without settings to clear both forms.

Read-only clients can inspect `forms.ribs` and `forms.pelvis`. Each includes the four settings and a `projection` in document pixels. The projection gives the center, unprojected `size` in width, height and depth order, and three projected radius vectors named `lateral`, `vertical` and `forward`. In the original parallel view, `rimX` and `rimY` trace the outline as `center + rimX × cos(t) + rimY × sin(t)`. A missing axis gives a null projection. Disabled forms give a null `forms` field. [Live commands](LIVE.md) · [Bridge tools](PHASE-009.md)

## Two builds on the same stance

Both [Phase 164 builds](PHASE-164.md#two-builds-on-the-same-stance) used the rib cage settings above and pelvis settings of 120%, 35%, 75% and −25°. These are dimensions before projection, in document pixels.

| Build | Rib cage width × height × depth | Pelvis width × height × depth |
| --- | --- | --- |
| A | 396 × 335.5 × 237.6 | 240 × 213.5 × 180 |
| B | 306 × 368.5 × 183.6 | 316.8 × 234.5 × 237.6 |

All 16 joints and both foot contacts were unchanged. Layout version 6 stores the two forms with or without foot landmarks. Removing the forms before saving returns a visible pose to version 4 or 5. Use the same page aspect ratio for proportional reuse.

The original view looks down from 15° above with parallel projection. [Phase 166](PHASE-166.md) adds a shared adjustable viewpoint. The artist chooses depth and turn. The guides cannot infer anatomy, a perspective camera or the outline of clothing. They stay separate from the drawing, recovery files and exports.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
