<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 164 · Adjust body proportions

Studio 0.164.0 lets you change shoulder spacing, hip spacing and torso length in the [pose editor](PHASE-160.md). Compare different builds on the same stance before tracing. Moving a hip this way reshapes the leg. Both ankles, every [foot landmark](PHASE-163.md) and the floor stay in place.

## Try it on Weight Shift

1. On a blank **1000 × 2000** page, load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Press **Ctrl+Shift+F9** to edit the pose.
2. Press **G** to add the feet. With a foot point selected, press **S** to select the neck. The blue highlight spans the shoulders. The bottom button reads **Shoulders 388 px**.
3. Press **Shift+K** twice. The shoulders now read **408 px**. Each elbow and wrist follows its shoulder. The feet stay on the green support bar.
4. Press **S** twice to reach **Hips**. Press **Shift+J** to reduce the span from **219 px** to **209 px**. The knees move slightly. Press **Ctrl+Z** to undo just that change.
5. Press **Ctrl+F8** with the guide visible. Choose a **new filename** to keep the original layout. To reuse it, return to drawing with **Enter**, then load it with **Ctrl+F7**. Use the same page aspect ratio to preserve the proportions.

## Controls

| Selection | Measured distance | What moves |
| --- | --- | --- |
| Neck | Shoulder to shoulder | Each shoulder moves along the tilted axis and carries its arm. |
| Waist or head | Pelvis to neck in a straight line | The waist scales from the pelvis. The neck, head and arms move together. |
| Pelvis | Hip to hip | Each knee follows half its hip movement. The leg takes on new segment lengths. |

Click the blue measurement button or press **S** to cycle through shoulders, torso and hips. From a limb, foot or the floor, **S** starts at shoulders. Use **−** or **J** to reduce the distance and **+** or **K** to increase it. Each step is 1 document pixel, or 10 with **Shift**. The button rounds the display to whole pixels. A tilted span can be longer than the horizontal distance between its endpoints.

A hip edit keeps both ankles fixed even with pins off. Later pivots and pinned moves use the new leg lengths. If a change fails, check [knee rules](PHASE-162.md) and page edges, including elbows, wrists and head. Separate coincident endpoints by dragging before sizing that axis. Failed edits preserve the previous pose and Redo history.

## Live editing

Enable Live on a saved document. Read `studio_pose` for current `revision`, `poseRevision`, joint positions, `proportions` and foot state. With write access and the pose editor open, use `studio_pose_proportions`. Replace both example revisions with the current values.

```json
{
  "revision": 42,
  "poseRevision": 8,
  "shoulders": 440,
  "hips": 200,
  "torso": 610
}
```

Include one or more measurements. Values are absolute distances in document pixels. The three changes above share one guide Undo step. Inspect the returned measurements, contacts and new pose revision before another edit. [Live commands](LIVE.md) · [Bridge tools](PHASE-009.md)

## Two builds on the same stance

Both edits started from the original guide with feet enabled and both ankles pinned. Values below are measured distances in pixels, rounded to two decimals.

| Guide | Shoulders | Hips | Torso | Support along x |
| --- | ---: | ---: | ---: | --- |
| Weight Shift | 388.32 | 218.98 | 639.07 | 124–697 |
| A | 440.00 | 200.00 | 610.00 | 124–697 |
| B | 340.00 | 264.00 | 670.00 | 124–697 |

Both ankles stayed at (240, 1836) and (581, 1832). Build B reopened exactly. On a 500 × 1000 page its three measurements were 170, 132 and 335 px to the nearest pixel.

The guide stores the resulting landmarks in the existing layout format. It does not resize ink, estimate depth or establish anatomical correctness. A different page aspect ratio can stretch it. Save the visible guide separately from the drawing.

[Next · Rib cage and pelvis](PHASE-165.md) · [User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
