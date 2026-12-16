<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 163 · Feet, floor and support

Studio 0.163.0 adds two heel points, two toe points and an adjustable floor to the [pose editor](PHASE-160.md). The green bar spans the outermost points touching the floor. A vertical line projects the pelvis onto the floor. Use these marks to review a stance before tracing.

## Try it on Weight Shift

1. On a blank **1000 × 2000** page, open [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**, then press **Ctrl+Shift+F9**.
2. Click **Feet** or press **G**. The first setup places both soles on a common floor and selects the left toe. The green bar extends from x=124 to 697. The pelvis at x=523 is inside it.
3. Press **Y** or click **Lift**. Only the left heel and toe rise. The support bar now covers x=549 to 697 under the right foot. The pelvis marker turns red because it falls outside this span. Both ankles stay fixed.
4. Press **Ctrl+Z** to restore both feet. Drag the toe up to leave the heel touching. **T** or **Plant** puts both points on the floor again.
5. Press **Ctrl+F8** while the pose is visible to save a separate guide layout. **Enter** traces the figure with faint foot outlines. The floor and support checks stay in the editor.

## Controls

| In the pose editor | Effect |
| --- | --- |
| **Feet** or **G** | Add starting landmarks or remove them. Removal is reversible with Ctrl+Z. |
| Click a heel or toe, or use **Tab** | Select one of the four marks. The bottom bar shows contact for each foot. |
| Drag a foot point | Adjust that heel or toe without moving the ankle. During a drag, points within four screen units of the floor snap to its exact height. |
| **Shift-drag** a foot point | Translate its heel and toe together. This differs from Shift-dragging a body joint. |
| **Plant** or **T** | Align the selected foot's two marks to the floor without moving their horizontal positions. |
| **Lift** or **Y** | Put both marks 1.5% of the page height above the floor. |
| Drag the blue square | Move the floor vertically. The body and foot points stay in place. |
| Arrows or **Shift+arrows** | Nudge the selected mark by 1 or 10 document pixels. Use up and down for the floor. |
| **Esc** during a drag | Restore the starting pose. An off-page release also restores the whole gesture. |

Feet follow a moving ankle by translation, including [pivots and reaches](PHASE-162.md). A [pinned ankle](PHASE-161.md) keeps both marks still during hip movement. Editing the foot directly keeps the ankle in place. **Lift** sketches foot clearance independently of the leg. For a raised leg, release its pin and move the ankle as well.

## Reading contact

| State | Interpretation |
| --- | --- |
| Sole | Heel and toe both touch the floor. |
| Heel or toe | Only that point touches. One contact alone gives a single support position. |
| Air | Both marks are above the floor. |
| Below | At least one mark crosses below the floor. The whole foot is excluded until corrected. |

The bar includes the gap between supporting feet. It disappears when neither foot has a valid contact. The pelvis projection turns green inside the span and red outside it or with no support. This is a horizontal check in the drawing plane. It cannot determine weight distribution, center of mass, depth or physical balance. A figure in motion may intentionally lean outside the span.

## Saving and assistants

Visible poses with foot landmarks use layout version 5. Removing feet returns a visible pose to version 4. Earlier guide layouts 1–4 remain readable. Save a copy before sharing with an older Studio. As with other pose guides, drawing files, recovery copies and artwork exports exclude these marks.

With Live enabled on a saved document, read `studio_pose` for current revisions and the `feet` snapshot. Use `studio_pose_feet` in the open pose editor for an immediate reversible change. For example, after adding feet, pass the current drawing and pose revisions with `"action": "lift-left"`. Read the returned contacts and updated pose revision before continuing. [Live commands](LIVE.md) · [Bridge tools](PHASE-009.md)

[Next · Adjust body proportions](PHASE-164.md) · [User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
