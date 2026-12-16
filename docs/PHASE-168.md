<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 168 · Nose, mouth and ear landmarks

Studio 0.168.0 adds a **Face** row inside [Head](PHASE-167.md). The marks move with the head joint, tilt and turn. Set the proportions once and compare different angles while keeping the eyes and the body in place during facial edits.

## Try it on Weight Shift

1. On a blank 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Open the pose editor with **Ctrl+Shift+F9**. Zoom in on the head.
2. Choose **Head → Face** or press **N** then **M**. The orange dot is the nose. The rose line shows the mouth center and corners. Green arcs mark both ears.
3. Choose **Width** and press **Shift+K**. The mouth widens from 32% to 42%. Check that the center stays on the facial centerline. **Ctrl+Z** reverses the change and **Ctrl+Y** restores it.
4. Choose **Back** and set **Tilt** to 30° and **Turn** to 25°. The right ear is now on the far side. Its dashed arc helps with construction. **Enter** shows a faint tracing guide without the far ear.
5. Save a separate layout with **Ctrl+F8** while the pose is visible. Outside the pose editor, reopen it with **Ctrl+F7**. Keep the same page aspect ratio for proportional reuse.

Choose a field directly or cycle with **D**. **J / K** or **− / +** changes one percentage point. Hold **Shift** for ten. **M**, **Back** or **Esc** returns from Face to Head. **Done** closes the controls. **Remove** in Face preserves the head and eyes. **Remove** in Head clears the head and all its landmarks.

| Control | Default | Range | Measurement |
| --- | --- | --- | --- |
| Nose | 70% | 50–80% | Down from the crown |
| Mouth | 83% | 60–94% | Down from the crown |
| Width | 32% | 10–60% | Corner span relative to frontal width at mouth level |
| Ears | 59% | 40–75% | Center of both ears down from the crown |
| Ear size | 22% | 8–36% | Full ear height relative to head height |

Eyes, nose and mouth stay in that order. The editor stops at a four-percentage-point gap between adjacent levels. To move the nose lower, move the mouth first if needed. These are construction limits for this guide. A turned mouth can have unequal distances from the center to the two corners.

## Assistant access

Enable Live on a saved document and open the pose editor. Read `studio_pose`. With write access use `studio_pose_head` with `action` of `add` if needed. Add the marks using `studio_pose_face` with `action` of `add`. Always send the latest drawing `revision` and `poseRevision`.

Use `set` with any of `noseLevel`, `mouthLevel`, `mouthWidth`, `earLevel` and `earHeight`. One combined change uses one pose Undo step. Invalid combinations leave the guide alone. Use `remove` without settings to clear the marks. See [Live commands](LIVE.md) for pipe syntax.

Read `headGuide.features` for the settings and ten document-pixel points. These are `nose`, `mouthLeft`, `mouthCenter`, `mouthRight`, and the `top`, `center` and `base` of each of `leftEar` and `rightEar`. Each ear has a `far` flag. Left and right refer to the untilted page. Inspection also works in read-only mode. The value of `features` is null on a head without marks.

## Verification and limits

Weight Shift has a head center of (471, 236). These default landmarks are in document pixels, rounded to two decimals.

| Tilt and turn | Nose | Mouth center | Left ear center | Right ear center |
| --- | --- | --- | --- | --- |
| 0°, 0° | 471.00, 284.80 | 471.00, 316.52 | 377.39, 257.96 | 564.61, 257.96 |
| 30°, 25° | 478.52, 296.69 | 456.91, 320.84 | 386.55, 212.60 | 533.49, 297.44 |
| −30°, −25° | 463.48, 296.69 | 485.09, 320.84 | 408.51, 297.44 | 555.45, 212.60 |

The [tests](TOOLCHAIN.md) compare independent coordinates at five settings with feet on and off, each with absent, parallel or perspective torso forms. Layout version 9 requires Studio 0.168.0 or later. Removing only the face marks restores version 8. The drawings, recovery files and exports exclude these guides.

The guide uses a fixed oval, a straight mouth span and paired ears. It has no nose depth, expression shapes, independent ear asymmetry or upward and downward head pitch. At low zoom marks can overlap. Zoom in to judge placement and check the full silhouette before tracing. Existing ink remains unchanged.

[Previous · Tilted head and eyes](PHASE-167.md) · [Next · Head pitch](PHASE-169.md) · [User guide](GUIDE.md) · [Project page](../README.md)
