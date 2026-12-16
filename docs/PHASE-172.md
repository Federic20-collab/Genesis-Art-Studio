<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 172 · Finger lengths and spread

Studio 0.172.0 extends the four [finger bases](PHASE-171.md) on each palm into straight guides. A filled dot marks the base and a hollow circle marks the tip. Use the orange line to find the index finger. The selected guide appears thicker.

## Try it on Weight Shift

1. On a 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**.
2. Open the pose editor with **Ctrl+Shift+F9**. Press **O** for **Palms**, then **T** for **Tips**. Studio adds any missing bases. Zoom in on the left hand.
3. Choose **Left** and **Index**. Use **I** for **Length** and **T** for **Spread**. Press **J / K** or click **− / +** to decrease or increase the value. Hold **Shift** for ten steps.
4. Choose **Middle**, **Ring** or **Little**, or cycle with **D**. Switch hands with **C**. Drag a wrist and watch all four guides follow.
5. Press **Esc** or choose **Back** to return to Bases. Choose **Flip** there to turn the hand over. Press **T** to return to Tips. Use **Ctrl+Z** and **Ctrl+Y** for pose history.
6. Save a separate layout with **Ctrl+F8**. **Enter** leaves faint guides behind the ink.

## Length and spread

Length is the distance from the base to the tip, from 25% to 150% of palm length. Spread ranges from −40° to 40°. Zero points along the palm, negative angles lean toward the index side, and positive angles lean toward the little finger. **Flip** mirrors the spread along with the base positions.

The defaults are adjustable drawing guides. On Weight Shift the default palm length is 102.48 document pixels.

| Finger | Length | Spread | Left fingertip in document pixels |
| --- | ---: | ---: | ---: |
| Index | 82% | −7° | (488.58, 935.42) |
| Middle | 92% | −1° | (472.48, 963.14) |
| Ring | 85% | 4° | (445.31, 976.35) |
| Little | 66% | 12° | (410.61, 978.42) |

If a control stops early, check the neighboring finger. Studio keeps the tips in order and prevents the straight guides from touching or crossing. A change to palm width, palm length or base spacing can also reach this limit. Reduce the conflicting spread or widen the gap between the bases. A wrist directly over its elbow keeps all settings and hides that hand until the joints separate.

## Assistant access

Open [Live](LIVE.md) on a saved working drawing. In the pose editor enable palms and bases, then read `studio_pose`. Send `studio_pose_fingers` with the current `revision`, `poseRevision` and `action` of `add`. Use the returned revisions for the next call.

For `left` or `right` send one or more of `indexLength`, `middleLength`, `ringLength`, `littleLength`, `indexSpread`, `middleSpread`, `ringSpread` and `littleSpread`. Each field accepts an integer. A request changes the complete set of supplied fields in one pose Undo step. An invalid final arrangement leaves the hand unchanged. Repeating an existing setting adds no history.

Read-only clients can inspect `palms.left.fingers` and `palms.left.projection.tips`, with the same fields under `right`. The tip names match the base names. Coordinates are in document pixels. Disabled finger guides return null for both fields. A hand without a usable forearm direction has a null projection.

## Compatibility and limits

Visible finger guides save in version 13 of the `.gasguides` format. **Remove** in Tips clears both sets of lines and keeps the bases for a version 12 copy. Removing the bases also removes the attached fingers. Pose guides stay out of artwork, recovery copies and exports.

These lines describe straight fingers. Joint bends, thumbs, finger thickness, overlap, foreshortening and contact with objects remain open. Very close tips can look merged at low zoom. Inspect them up close before tracing.

[Previous · Finger bases](PHASE-171.md) · [Next · Finger bends](PHASE-173.md) · [Tests](TOOLCHAIN.md) · [User guide](GUIDE.md) · [Project page](../README.md)
