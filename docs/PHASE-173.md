<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 173 · Finger joints and controlled bends

Studio 0.173.0 adds two movable joints to each of the four [finger guides](PHASE-172.md) on either hand. The green dot is the **Near** joint, closest to the palm. The purple dot is the **Far** joint, closest to the hollow fingertip. The selected joint has a dark outline.

## Try it on Weight Shift

1. On a 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**.
2. Open the pose editor with **Ctrl+Shift+F9**. Press **O** for **Palms**, **T** for **Tips**, then **B** for **Bend**. Zoom in on the left hand.
3. Choose **Left** and **Index**. Select **Near** with **I** and set it to −25°. Select **Far** with **T** and set it to −15°. Use **J / K** or **− / +** for one degree. Hold **Shift** for up to ten.
4. Switch fingers with **D** and hands with **C**. Drag a wrist. The whole hand follows, keeping the three segment lengths of each finger.
5. Press **B**, **Esc** or **Back** to return to Tips. **Ctrl+Z** and **Ctrl+Y** step through pose changes. **Ctrl+F8** saves the visible pose separately. **Enter** leaves faint tracing guides behind the ink.

## How the joints turn

Each turn is relative to the previous segment. Positive turns lean toward the little finger, negative turns toward the index side. **Flip** in Bases mirrors the hand and its bends. Near accepts −90° to 90°. Far accepts −65° to 65°. Changing Far moves only the tip. Changing Near moves the far joint and tip together.

The guides divide the original finger length into 45%, 32% and 23%. This drawing convention preserves the total length along the finger as the straight distance to the fingertip changes. The example above gives the following left index coordinates in document pixels.

| Point | X | Y |
| --- | ---: | ---: |
| Base | 427.07 | 878.16 |
| Near | 454.75 | 903.93 |
| Far | 480.33 | 912.22 |
| Tip | 499.64 | 913.21 |

If the control stops early, check neighboring lines. The guides must stay beyond the knuckle edge with the tips in order. Finger lines cannot cross or touch, even when their tips appear correctly ordered. The underlying straight pose must also remain valid. Adjust spacing, spread or a neighboring turn to make room.

## Assistant access

Open [Live](LIVE.md) on a saved working drawing. In the pose editor enable palms, bases and fingers. Read `studio_pose`. Supply the current `revision` and `poseRevision` to `studio_pose_finger_bends` with `action` of `add`. Use the returned revisions for the next call.

For `left` or `right`, supply one or more integer fields from `indexNear`, `middleNear`, `ringNear`, `littleNear`, `indexFar`, `middleFar`, `ringFar` and `littleFar`. The final arrangement must pass all checks. A successful change takes one pose Undo step. Repeating the same settings leaves history unchanged.

Read-only clients can inspect `palms.left.fingerBends` and `palms.left.projection.fingerJoints.index.near` or `.far`. Each finger has both joint positions. Read its endpoint under `projection.tips`. The right hand has the same fields. A collapsed forearm hides that projection until the elbow and wrist separate.

## Compatibility and limits

Bends save in version 14 of the `.gasguides` format. **Remove** in Bend clears the turns on both hands. Save a separate copy for version 13 readers. Removing Tips also removes the attached bends. Pose guides stay out of artwork, recovery copies and exports.

These joints turn in the plane of the page. A clenched fist, fingers wrapping behind an object, thumb opposition, depth and foreshortening still require further work. Zoom in if adjacent markers look merged.

[Previous · Finger lengths and spread](PHASE-172.md) · [Next · Thumb placement and opposition](PHASE-174.md) · [Tests](TOOLCHAIN.md) · [User guide](GUIDE.md) · [Project page](../README.md)
