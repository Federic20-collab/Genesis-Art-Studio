<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 170 · Wrist-attached palm guides

Studio 0.170.0 gives each hand a tapered outline. The narrow end sits on the wrist. The opposite edge marks where the fingers will begin. The orange guide follows the left arm and the blue one follows the right.

## Try it on Weight Shift

1. On a 1000 × 2000 page, use **Ctrl+F7** to open [Weight Shift](../art/pose-001/Weight-Shift.gasguides).
2. Open **Edit pose guide** with **Ctrl+Shift+F9**. Click **Palms** or press **O**.
3. Choose **Left** or **Right**. Press **C** to switch hands and **D** to cycle fields. Use **J / K** or **− / +** for single steps. Hold **Shift** for ten.
4. Choose **Done** and drag the wrist. The outline follows the forearm without stretching. **Ctrl+Z** and **Ctrl+Y** step through pose changes. **Remove** in Palms clears both hands.
5. Save a new guide layout with **Ctrl+F8**. **Enter** leaves faint guides behind the ink.

| Field | Default | Range | Meaning |
| --- | ---: | ---: | --- |
| Angle | 0° | −90° to 90° | Clockwise from the elbow-to-wrist direction |
| Width | 34 | 15–65 | Knuckle span as a percentage of reference head height |
| Length | 42 | 20–75 | Wrist to knuckle midpoint as a percentage of reference head height |
| Wrist | 64 | 30–100 | Wrist span as a percentage of knuckle span |

The reference head height is 244 pixels on this page, even when the head guide is off. Set the left hand to **25, 38, 46, 60** in table order. Its wrist stays at (337, 820) and the knuckle midpoint moves to (366.14, 928.39). Changing that hand leaves the right wrist and palm alone.

## Assistant access

Use [Live](LIVE.md) with a saved working drawing and an open pose editor. Read `studio_pose`. Supply the current `revision` and `poseRevision` to `studio_pose_palms` with `action` set to `add`. Use the returned revisions for the next call. Choose `left` or `right` with at least one of `angle`, `width`, `length`, `wrist`. Omitted fields keep their values. Use `remove` to clear the pair.

Read-only clients can inspect `palms.left` and `palms.right` through `studio_pose`. Each includes the four settings and a `projection` in document pixels. The centerline runs from `wrist` to `knuckles`. The perimeter runs through `wristA`, `edgeA`, `edgeB`, `wristB`. When the elbow and wrist coincide, the panel reads **No axis** and that projection is null. Moving the joints apart brings it back. With both guides disabled, `palms` is null.

## Scope and compatibility

These flat guides help set direction and proportions. Finger bases, thumbs, bending fingers, depth and foreshortening remain open. A guide may extend beyond the page. Check its position before tracing.

Palms require a version 11 `.gasguides` layout. To share the pose with a previous version, remove the palms and save another copy in the earlier format. Pose guides stay out of drawing files, recovery copies and artwork exports. See the [verification checks](TOOLCHAIN.md).

[Previous · Head pitch](PHASE-169.md) · [Next · Finger bases](PHASE-171.md) · [User guide](GUIDE.md) · [Project page](../README.md)
