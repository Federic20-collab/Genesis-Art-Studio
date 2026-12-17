<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 174 · Thumb placement and opposition

Studio 0.174.0 adds two thumb segments to each hand. Use **Free** to place a relaxed thumb. Choose **Pinch** to see whether it can meet the index fingertip as you move the wrist or bend the finger.

## Try it on Weight Shift

1. On a 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Open the pose editor with **Ctrl+Shift+F9** and zoom in on a wrist.
2. Choose **Palms → Bases → Thumb** or press **O**, then **H**. Studio adds missing bases and finger guides. **C** switches hands. If the thumb sits on the wrong side, return to **Bases**, choose **Flip** and reopen **Thumb**.
3. Choose **Free** with **I**. Cycle the four settings with **D**. **J / K** subtracts or adds one. Hold **Shift** for ten.
4. Choose **Pinch** with **T**. Try **Root** 85% and **Length** 175% on the default hand, then shorten the thumb. Green indicates contact. Orange indicates a gap. On wide windows the toolbar gives the gap rounded to page pixels. Both angles show **Auto** until you switch back to Free.
5. Press **Esc** or **Back** to return to Bases. **Enter** traces the pose behind the ink. Use **Ctrl+F8** to save a new guide file separately from your drawing.

| Setting | Range | Meaning |
| --- | --- | --- |
| Root | 10–85% | Distance along the index edge from wrist to knuckles |
| Length | 40–175% | Total thumb length relative to palm length |
| Angle | −100° to 60° | First segment relative to the palm axis. Negative turns outward. |
| Bend | −90° to 110° | Second segment relative to the first |

Pinch keeps 55% of the total length before the joint and 45% after it. For a 100 px thumb the tip can reach a target 10–100 px away. A target 115 px away leaves a 15 px gap. These proportions are drawing conventions. A meeting of guide points says nothing about overlap, joint comfort or how a hand would grip an object.

## Assistant access

Read `studio_pose` in the open pose editor. Enable palms, bases and fingers first. Send `studio_pose_thumbs` with `action` of `add` for both hands. Then send `left` or `right` with one or more absolute integer fields from the table in lowercase, or `pinch` (0 for free, 1 for pinch). Use the latest drawing `revision` and `poseRevision` on each write. Each change uses one pose Undo step. Repeating identical settings leaves history unchanged.

Read `palms.left.thumb` for settings and `palms.left.projection.thumb` for `root`, `joint`, `tip`, `contact` and the unrounded `gap` to the index tip in page pixels. The right hand has the same fields. Thumb records are null when disabled. Separate coincident wrist and elbow points to restore a missing hand projection.

## Compatibility and limits

Thumbs require version 15 of the `.gasguides` format. **Remove** in Thumb clears both thumbs. **Remove** in Tips clears the fingers and attached thumbs and bends. Without thumbs Studio saves version 14 for bent fingers or version 13 for straight fingers. Guides stay outside artwork, recovery copies and exports.

The thumb can cross other guides. Inspect the hand at detail scale before tracing. Silhouette, finger thickness, perspective and foreground order remain artistic decisions.

[Previous · Finger joints](PHASE-173.md) · [Next · Hand contours](PHASE-175.md) · [Tests](TOOLCHAIN.md) · [User guide](GUIDE.md) · [Project page](../README.md)
