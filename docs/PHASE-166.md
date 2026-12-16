<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 166 · High, level and low views

Studio 0.166.0 lets you compare the same [rib cage and pelvis](PHASE-165.md) from above, straight on and below. Both forms share one viewpoint. The projected curves change while the original joints, feet, floor and artwork stay fixed.

## Try it on Weight Shift

1. On a blank **1000 × 2000** page, load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Press **Ctrl+Shift+F9** to edit the pose. Choose **Feet** or press **G** to see ground contact.
2. Click **Forms** or press **V**, then choose **View** or press **W**. Compare **High**, **Level** and **Low**. Watch the near arcs change and the green support bar stay in place.
3. Press **D** to switch between pitch and perspective. Click **−** or **+**, or press **J** or **K**, to adjust by 5. Hold **Shift** for 10. **Ctrl+Z** reverses one step. **Ctrl+Y** reapplies it.
4. Choose **Back** to edit the two forms independently. **Done** returns to joint controls. Press **Ctrl+F8** while the guide is visible and choose a new filename. **Enter** returns to tracing. From drawing mode, **Ctrl+F7** reopens the layout.

| View action | Pitch | Perspective |
| --- | ---: | ---: |
| High · H | 30° | 60% |
| Level · E | 0° | 60% |
| Low · L | −30° | 60% |
| Original view · set both fields | 15° | 0% |

These shortcuts apply in **View**. Press **W** or **Esc** there to go back to Forms. Each preset replaces both values in one Undo step. Positive pitch looks down, negative pitch looks up. Pitch ranges from −60° to 60°. Perspective ranges from 0% for parallel projection to 100% for the strongest depth effect.

The cross marks the shared focus midway between neck and pelvis. With perspective enabled, a horizontal line marks eye level if it intersects the page. The horizon uses the camera before each form's local tilt. The cross and horizon disappear when you leave View. The faint tracing guide keeps the changed outlines.

## Assistant access

Enable Live on a saved document and open the pose editor. Read `studio_pose`. If `forms` is null, use `studio_pose_forms` with `action` set to `add`. With write access, pass the current revisions and either or both integer fields to `studio_pose_view`. Replace the revision numbers in this example with those from the latest reply.

```json
{
  "revision": 42,
  "poseRevision": 30,
  "pitch": 30,
  "perspective": 60
}
```

Read-only clients can inspect `forms.view` for pitch, perspective, focus, focal distance in pixels and horizon Y. The last two values are null with parallel projection. Each form's `projection.center` stays on its original anchor. Use `rimCenter + rimX × cos(t) + rimY × sin(t)` for the apparent outline. The `front` point shows the projected front pole. See [projection math](ARCHITECTURE.md) for cross sections and `depthWeights`. [Live commands](LIVE.md) · [Bridge tools](PHASE-009.md)

## Verification and limits

Both [body builds](PHASE-164.md#two-builds-on-the-same-stance) used the [same form settings](PHASE-165.md#two-builds-on-the-same-stance). For build A, the rib cage front pole moved from (566.20, 651.36) in High through (562.17, 596.91) at Level to (557.34, 544.13) in Low. Both ankles stayed at (240, 1836) and (581, 1832). The support interval stayed at x = 124 to 697. The 12 projections matched independent reference points and silhouette measurements within 0.001 document pixel.

Custom views save in layout version 7 with or without feet. The original 15° view at 0% perspective uses version 6. Keep the same page aspect ratio for proportional reuse. Drawing files, recovery copies and exports exclude these guides.

This is a construction aid for the torso. It has no depth model for the limbs, head or clothing. A large turn can put a curve beyond the page or make forms overlap. Review the silhouette before tracing.

[Next · Tilted head and eyes](PHASE-167.md) · [User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
