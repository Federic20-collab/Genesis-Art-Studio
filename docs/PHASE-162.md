<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 162 · Choose how elbows and knees bend

Studio 0.162.0 lets you try both bend directions with the hand or foot landmark held still. Each limb has its own optional angle limit. The controls start off so existing poses keep their [free movement](PHASE-160.md).

## Try a smaller knee bend

1. On a blank **1000 × 2000** page, open [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**, then enter the pose editor with **Ctrl+Shift+F9**.
2. Select the left knee. The bottom bar shows the current angle and side. Choose **Side left** with **B**, then **Limit 30°** by pressing **L** twice. A straight limb measures 0°. The displayed angle rounds to the nearest degree.
3. Press **A** three times to [pin both ankles](PHASE-161.md). Drag the pelvis from (523, 1020) toward (548, 1060). The left knee would need about 32.24°. Release there and the whole gesture rolls back. Instead, move toward (548, 1030). This needs about 11.46° and fits the limit.
4. Select the left knee again. Press **B** for **Side right**, then **X** or **Apply**. Both endpoints stay still while the knee changes side. Press **Ctrl+Z** to recover the previous pose.
5. Press **Ctrl+F8** while the guide is visible to save the resulting points. **Enter** returns to the drawing with the guide behind the ink.

## Controls

Select a shoulder, elbow or wrist for that arm. Select a hip, knee or ankle for that leg. Use **Tab** to reach overlapping joints.

| Control | Effect |
| --- | --- |
| **B** or **Side** | Cycle Auto, left and right. Left means the page's left side when the shoulder-to-wrist or hip-to-ankle line points down. The side rotates with that line. Auto follows the current bend and chooses outward for a perfectly straight limb. |
| **L** or **Limit** | Cycle off and maximum bends from 15° to 165° in 15° steps. Hold Shift to step backward through either setting. |
| **X** or **Apply** | Place the elbow or knee on the chosen side without moving the root or tip. Requires a specific side. Applying the same side costs no Undo step. A fully straight limb has only one position until its endpoints move closer. |
| Drag a wrist or free ankle with a rule active | With Pivot off, the endpoint follows the pointer while the two segments keep their lengths. With Pivot on, the lower segment swings about its joint. |
| Move a hip or the pelvis with ankle pins | Each pinned knee must satisfy its own rule. An impossible result leaves both legs and the rest of the pose untouched. |

Changing settings leaves the pose alone. **Outside rule** means the current points disagree with a setting. Try another side, a smaller movement, or a wider limit. To reshape a limb freely, choose **Side auto** and **Limit off**, turn off Pivot and release its pin.

Undo and Redo restore the exact stored points. The active settings stay in effect through history changes, Trace and Hide. Loading a layout clears them. The version 4 layout saves visible points. Save separately from your drawing.

## Measured example

With both ankles fixed and the pelvis at (548, 1060), a 45° limit permitted either left-knee solution. With **Side left** the knee landed at (218.822, 1437.828). With **Side right** it landed at (447.273, 1495.374). Only the knee moved when switching sides with Apply. Pinning the ankle and choosing a direction still leaves the artist responsible for checking weight, balance and depth.

## Live assistants

Read `studio_pose` for current revisions, joints and the four `bends` records. The following `studio_pose_move` example illustrates reaching with a wrist. Replace both example revisions with the current values.

```json
{
  "revision": 42,
  "poseRevision": 13,
  "joint": "left-wrist",
  "position": [351, 859],
  "motion": "reach",
  "bend": {"joint": "left-elbow", "side": "right", "maxDegrees": 60}
}
```

To switch sides with both endpoints fixed, use the existing wrist or ankle position. A client cannot move a pinned ankle. A request can tighten one limb's rule for a single move. A conflicting side fails and the stricter maximum always wins. The reply reports the artist's ongoing controls. [Live protocol](LIVE.md) · [Bridge tools](PHASE-009.md)

## Remaining limits

The angle limits are drawing aids chosen by the artist. They do not measure anatomical correctness. Near full extension, small changes of endpoint spacing can still move a knee a long way. [Phase 163](PHASE-163.md) adds heels, toes and a floor contact check. Hands, foot shape and body balance still need review. The guide does not deform existing artwork.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
