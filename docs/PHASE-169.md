<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 169 · Looking up and down

Studio 0.169.0 adds **Pitch** to the [Head controls](PHASE-167.md). You can nod the head through 40° in either direction while keeping the head joint, body pose and torso camera in place. The facial centerline, eye guide and optional [nose, mouth and ears](PHASE-168.md) follow the change.

## Try it on Weight Shift

1. On a blank 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Press **Ctrl+Shift+F9** to edit the pose. Zoom in on the head.
2. Choose **Head** or press **N**. For the full set of landmarks choose **Face** and then **Back**, or press **M** twice. A head with only the eyes also supports pitch.
3. Choose **Pitch** or press **U**. Press **Shift+K** three times to look up 30°. The center of the eye guide rises. Press **Shift+J** six times to look down 30°. The mouth now sits closer to the chin in the projected view.
4. To compare a three-quarter view, adjust **Turn**. **Tilt** rolls the whole frame on the page. Return just **Pitch** to 0° to preserve the other angles. **Front** resets all three angles and keeps the facial proportions.
5. Press **Ctrl+Z** or **Ctrl+Y** for pose Undo and Redo. Use **Ctrl+F8** to save a separate layout. **Enter** leaves a faint tracing guide behind the ink. Reopen the layout with **Ctrl+F7** outside the pose editor.

Use **− / +** or **J / K** for one degree, **Shift** for ten. **D** cycles settings. **Eyes** sets the eye level. **N**, **Done** or **Esc** closes the Head controls.

## Read the guide

The colored dots mark visible eye, nose and mouth positions. Hollow dots and dashed construction curves indicate the far surface. The visible eye arc bends with pitch. An ear can be partly hidden even when its center remains visible. The trace omits hidden marks and clips crossing segments at the rim. Zoom in if the markers crowd together.

Pitch changes the head independently of **Forms → View**. The head uses a fixed oval. Hair, clothing and ink do not move or determine visibility. The guide cannot judge expression, likeness or the finished anatomy.

## Assistant access

Enable Live on a saved document and open the pose editor. Read `studio_pose`. With write access use `studio_pose_head` with `action` of `add` if needed. Send `set` with `pitch` from −40 to 40. Combine it with `tilt`, `turn`, `eyeLevel` or `spacing` for one pose Undo step. Each call needs the latest drawing `revision` and `poseRevision`. The [Live protocol](LIVE.md) also accepts the new field. Use the matching bridge for pitched layouts.

Read `headGuide.pitch` and `headGuide.visible` in either mode. A false visibility flag means that the projected point is on the far surface. Its coordinates are still available for construction. The head joint stays at `center`. The `crown` and `chin` points follow the rotating head poles.

| Points | Keys in headGuide.visible |
| --- | --- |
| Head and eyes | `crown`, `chin`, `leftEye`, `eyeLineCenter`, `rightEye` |
| Optional nose and mouth | `nose`, `mouthLeft`, `mouthCenter`, `mouthRight` |
| Optional ear top, center and base | `leftEarTop`, `leftEar`, `leftEarBase`, `rightEarTop`, `rightEar`, `rightEarBase` |

For each ear, `far` describes its center. Inspect the top and base flags separately. The two sides retain their names through tilt.

## Verification and reuse

With tilt and turn at zero, Weight Shift has a head center of (471, 236). These default centerline positions are measured down the page in document pixels.

| Pitch | Eye guide Y | Nose Y | Mouth Y |
| --- | --- | --- | --- |
| +30° up | 170.82 | 222.35 | 259.91 |
| 0° level | 231.12 | 284.80 | 316.52 |
| −30° down | 292.72 | 334.17 | 351.56 |

[Tests](TOOLCHAIN.md) compare projected coordinates and surface visibility in 96 configurations. Use the same page aspect ratio for proportional reuse. Nonzero pitch requires a version 10 guide layout and Studio 0.169.0 or later. At 0° the head saves as version 8 without additional face marks or version 9 with them. Guides remain separate from drawings, recovery copies and exports.

[Previous · Facial landmarks](PHASE-168.md) · [Next · Palm guides](PHASE-170.md) · [User guide](GUIDE.md) · [Project page](../README.md)
