<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 161 · Fixed-length pivots and planted ankles

In Studio 0.161.0, use **Pivot** to aim a limb without stretching it. Use **Pins** to keep one or both ankles still while moving the pelvis. Both controls start off. You can still build a pose freely and trace it on the canvas.

## Try it on Weight Shift

1. On a blank **1000 × 2000** page, press **Ctrl+F7** and open [Weight Shift](../art/pose-001/Weight-Shift.gasguides). Enter the [pose editor](PHASE-160.md) with **Ctrl+Shift+F9**. Left and right refer to the displayed page.
2. Click **Pivot** or press **P**. Drag the left elbow toward the chest. The elbow follows an arc around the shoulder. The wrist swings with it. To change the bend, drag the wrist around the elbow. Try the same movement with an unpinned knee and ankle.
3. Press **Ctrl+Z** to undo each drag. Click **Pins** or press **A** to cycle through **Pin L**, **Pin R**, **Both** and off. A green bar marks each pinned ankle.
4. Choose **Both** and drag the pelvis a little down and to the right. Both knees bend. Try moving the pelvis too high. Releasing an impossible move restores the pose at the start of the drag. Press **Esc** during any drag to cancel.
5. Save a separate layout with **Ctrl+F8** while the pose is visible. Press **Enter** to trace or **Esc** while idle to hide it.

## What stays fixed

| Action | Result |
| --- | --- |
| Pivot an elbow or knee | The parent stays fixed. The two segments rotate together and keep their lengths. |
| Pivot a wrist or ankle | The elbow or knee stays fixed. Only the lower segment rotates. |
| Move the pelvis with pins | The upper body and hips translate. Pinned legs bend to reach the original ankle positions. An unpinned leg travels with the pelvis. |
| Move the hip of a pinned leg | Only that hip and knee move. The ankle stays planted. |
| Move a pinned knee or ankle directly | Release that pin first. A pinned leg takes precedence over Pivot. |

The arrow keys use the same motion rules. The pointer gives a direction during a pivot, so the resulting point can differ from the pointer. To change limb proportions with **Shift-drag**, turn off Pivot and release any pins on that limb. Enable the controls again once the lengths look right.

Undo, Redo and Reset apply to the pose. Pins refer to the ankle positions in the current pose at the start of each gesture. Changing a control takes no Undo step. The visible controls stay set while you hide and reopen the same guide. Loading a layout starts in free mode. Layout version 4 saves the resulting points. Drawing, recovery and export formats are unchanged.

## Measurements

On the original layout, aiming the left elbow from (221, 682) toward (261, 622) produced (247.152, 688.930). The wrist landed at (377.603, 813.358). The upper arm measured 246.03 px and the forearm 180.28 px before and after rounding to two decimals. The same aim in [free mode](PHASE-160.md) shortened the upper arm to 177.69 px.

With both ankles pinned, moving the pelvis from (523, 1020) to (548, 1060) kept the ankles at (240, 1836) and (581, 1832). From the original pose, moving to (403, 1020) exceeded the right leg's reach. The whole move was refused, including the reachable left side.

The [tests](../tests/pose_tests.d) also exercise 256 pairs of arm and pelvis edits on a 4096 × 8192 page. Every tested segment stayed within 0.02 px of its reference length. Undo and Redo restored the stored positions exactly.

## Live assistants

Read `studio_pose` for current revisions, joints, `pivot` and `pins`. With the pose editor open, send both revisions to `studio_pose_move`. The optional `motion` field accepts `pivot`, `plant-left`, `plant-right` or `plant-both`. Use a plant request on the pelvis. A requested constraint adds to the artist's controls for that move only. Inspect the returned positions before another move. [Live protocol](LIVE.md)

## Remaining limits

The ankle is the lowest landmark. Pins cannot place a heel or toe, establish floor contact or check balance. A nearly straight leg can bend sharply after a small hip change. An exactly straight leg initially bends toward its own side of the page. These are geometric choices. [Phase 162](PHASE-162.md) adds optional elbow and knee limits and a choice of bend side. Depth and anatomical review remain open. No drawing paths move with the guide.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
