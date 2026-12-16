<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 167 · Tilted head and eyes

Studio 0.167.0 adds a facial centerline and two eye landmarks to the pose editor. The head follows its joint. You can compare orientations without changing the stance, moving the torso camera or drawing any ink.

## Try it on Weight Shift

1. On a blank 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Open the pose editor with **Ctrl+Shift+F9**.
2. Choose **Head** or press **N**. Zoom in on the head. The rose curve joins crown and chin. The blue line crosses it at eye level. Its two dots mark eye centers.
3. Select **Tilt** and press **Shift+K** three times for 30° clockwise. Set **Turn** to 25° with two large steps and five small steps. The eye on the turned side approaches the outline. The centerline crossing need not be halfway between the eyes.
4. Choose **Front** to reset both angles. Press **Ctrl+Z** to recover the tilted view. **Ctrl+Y** restores the frontal view. Move the head joint to move the whole frame.
5. Choose **Done** to keep the guide or **Remove** to restore the simple oval. Use **Ctrl+F8** to save a new layout separately. **Enter** traces behind the drawing, and **Hide** returns to the drawing without the guide.

Select a field directly or cycle with **D**. Use **− / +** or **J / K** for one unit, **Shift** for ten. **N** or **Esc** closes the row. Each changed value is one pose Undo step.

| Field | Default | Range and meaning |
| --- | --- | --- |
| Tilt | 0° | −60° to 60° clockwise on the page |
| Turn | 0° | −45° to 45° toward the head’s right as seen on the untilted page |
| Eye line | 48% | 35–65% of crown-to-chin height |
| Spacing | 50% | 25–65% of the frontal eye line width between centers |

## Assistant access

Enable Live on a saved document and enter the pose editor. Read `studio_pose`. With write access call `studio_pose_head` with `action` set to `add`. Use the latest `revision` and `poseRevision` on every call. Use `set` with any of `tilt`, `turn`, `eyeLevel` and `spacing` for one combined change. Omitted values stay as they were. Use `remove` without settings to disable the guide.

Read `headGuide` for those four values and the document-pixel points `center`, `crown`, `chin`, `leftEye`, `eyeLineCenter` and `rightEye`. It is null when disabled. Left and right follow the page before tilt. The assistant can read these points in read-only mode. See the [Live protocol](LIVE.md) for pipe commands.

## Verification and limits

On the separate Weight Shift guide the head joint is (471, 236). At the default proportions these are reference coordinates in document pixels, rounded to two decimals.

| Tilt and turn | Left eye | Centerline crossing | Right eye |
| --- | --- | --- | --- |
| 0°, 0° | 423.46, 231.12 | 471.00, 231.12 | 518.54, 231.12 |
| 30°, 25° | 466.26, 227.63 | 508.24, 251.87 | 540.89, 270.72 |
| −30°, −25° | 401.11, 270.72 | 433.76, 251.87 | 475.74, 227.63 |

The [tests](TOOLCHAIN.md) also cover the angle and proportion limits, movement and reuse at half size. With the new head enabled, save a version 8 layout for Studio 0.167.0 or later. Removing it restores the earlier layout format. Use the same page aspect ratio for proportional reuse. Drawing files, recovery copies and exports exclude these guides.

The guide uses a fixed oval and an independent turn. It has no upward or downward head pitch, profile view, eyelids, nose, mouth or ears. The separate sheet face grid remains unchanged. Marks can overlap at low zoom or fall outside the page near an edge. Zoom in and check the shape before tracing. These measurements establish guide placement only. Character appearance still needs artistic review.

[Previous · Torso viewpoint](PHASE-166.md) · [Next · Facial landmarks](PHASE-168.md) · [User guide](GUIDE.md) · [Project page](../README.md)
