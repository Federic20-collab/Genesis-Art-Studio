<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 175 · Hand contours

Studio 0.175.0 adds a tracing guide that runs from one edge of the forearm around all five digits and back to the other edge. Each hand has its own outline. Adjust a width or the knuckle arc, then zoom out to judge the silhouette.

## Try it on Weight Shift

1. On a 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Open the pose editor with **Ctrl+Shift+F9**.
2. Choose **Palms → Shape** or press **O**, then **Q**. Studio enables missing bases, fingers and thumbs. Zoom in on the wrist. **C** switches hands.
3. Choose **Form** with **I**. Use **D** to select a field and **J / K** to decrease or increase it. Hold **Shift** for up to ten points. Try an **Arc** of 20%, **Taper** of 67% and **Flare** of 30%.
4. Choose **Digits** with **T** and compare the middle finger at 21% with the little finger at 16%. **Axes** shows the curved base row and joints. **Clean** hides the construction lines inside the hand. **Q** toggles the two views.
5. Press **Back** or **Esc** to return to Palms. Adjust **Bases**, **Tips**, **Bend** or **Thumb** to pose the hand. Press **Enter** to trace the outline behind your ink. Save guides separately with **Ctrl+F8**.

| Control | Range | Measurement |
| --- | --- | --- |
| Arc | 0–30% | Maximum rise above the knuckle bar relative to palm length. The high point is 40% across from the index edge. |
| Taper | 40–100% | Width at each fingertip cap relative to that digit’s base width. Smaller values make slimmer tips. |
| Flare | 0–60% | Extra forearm width relative to the wrist span. |
| Thumb | 8–38% | Thumb base width relative to palm width. |
| Index, Middle, Ring, Little | 8–32% each | Each finger’s base width relative to palm width. |

Raising the row moves each finger as a unit. The free thumb keeps its pose. A pinching thumb follows the new index target within reach. If the default arc would make axes cross, that hand starts at zero rise. Spread the fingers or adjust their bases before increasing the arc.

## Assistant access

On a saved drawing with [Live](LIVE.md) active, open the pose editor and enable palms, bases, fingers and thumbs. Read `studio_pose`. Call `studio_pose_hand_shape` with `action` of `add` for both outlines. Supply the current drawing `revision` and `poseRevision` with each write. Use `left` or `right` to set any combination of `arc`, `taper`, `flare`, `thumbWidth`, `indexWidth`, `middleWidth`, `ringWidth` and `littleWidth`. Repeated values preserve history.

Read `palms.left.handShape` for settings and `palms.left.projection.outline` for geometry. The right hand has the same fields. Each of the 51 ordered knots has `at`, `incoming` and `outgoing` page coordinates. Connect each consecutive pair with the first knot’s outgoing control and the second knot’s incoming control. Leave the forearm end open. Disabled shapes return null. Coincident elbows and wrists suppress the corresponding hand projection.

## Limits and compatibility

**Tight bases** on wide windows and `tightBases` in the assistant reply flag neighboring finger bases whose center distance is at most the sum of their radii. Narrow the fingers or move their bases apart. Inspect the outline at two sizes. Bent fingers, a pinch or a sharp wrist turn can still cross the outline. Check grip depth and overlap with props separately.

Shape is a two-dimensional guide. Moving it leaves the drawing paths in place. **Remove** inside Shape clears both outlines and restores the flat row. **Remove** inside Thumb also clears Shape. Layouts with Shape require version 16. Remove Shape and save a separate layout for version 15 readers. Guides stay outside artwork, exports and recovery copies.

[Previous · Thumb placement](PHASE-174.md) · [Next · Card grip](PHASE-176.md) · [Tests](TOOLCHAIN.md) · [User guide](GUIDE.md) · [Project page](../README.md)
