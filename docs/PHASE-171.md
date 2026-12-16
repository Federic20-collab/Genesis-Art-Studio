<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 171 · Finger bases and knuckle spacing

Studio 0.171.0 places four finger starts on each [palm guide](PHASE-170.md). The orange dot is the index finger. The three teal dots mark the middle, ring and little fingers. A dark ring identifies the selected marker. Both hands follow their own wrists.

## Try it on Weight Shift

1. On a 1000 × 2000 page load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**.
2. Open the pose editor with **Ctrl+Shift+F9**. Press **O** for **Palms**, then **I** for **Bases**. Zoom in on a hand if the markers are close together.
3. Choose **Left** or **Right** with **C**. Select a finger by name or press **D** to cycle. Click **− / +** or press **J / K** for one percentage point. Hold **Shift** for ten.
4. Choose **Flip** or press **I** again if the index belongs on the opposite edge. The current hand reverses while keeping its spacing. Drag the wrist and check that the markers turn with the palm.
5. **Back** or **Esc** returns to Palms. **O** closes the hand controls. **Enter** leaves faint tracing marks behind the drawing. Save a separate layout with **Ctrl+F8**.

## How spacing works

Distances are measured along the straight knuckle edge, starting at the index side of the hand. The first and last centers stay at least 5% from the ends. Adjacent centers stay at least 10% of the palm width apart. The controls stop at the nearest allowed position.

| Finger | Default | Overall range | Default left position in document pixels |
| --- | ---: | ---: | ---: |
| Index | 12% | 5–65% | (427.07, 878.16) |
| Middle | 38% | 15–75% | (410.56, 892.04) |
| Ring | 64% | 25–85% | (394.05, 905.92) |
| Little | 88% | 35–95% | (378.81, 918.73) |

On this pose the default palm is 82.96 pixels wide. Its minimum gap is 8.296 pixels. The two hands start mirrored. The index side is an artist's choice, especially if one hand turns over.

## Assistant access

Open [Live](LIVE.md) on a saved working drawing. In the pose editor, enable palms and read `studio_pose`. Supply the current `revision` and `poseRevision` to `studio_pose_bases` with `action` set to `add`. Use the returned revisions for the next call.

For `left` or `right`, supply one or more of `index`, `middle`, `ring`, `little` and `flip`. Send an integer for each. With `flip` at 0, the left hand starts at `edgeA` and the right at `edgeB`. Set it to 1 to exchange the endpoints for that hand. Positions always increase from index to little. A single request can move several fingers in one Undo step. For example, changing the default index alone to 29 would put it too close to the middle. Setting index to 29 and middle to 45 together works.

Read-only clients can inspect `palms.left.bases` and `palms.left.projection.bases` for the settings and named document coordinates. The right hand has the same fields. The bases are null until enabled. A wrist exactly over its elbow has a null projection until those joints separate.

## Saving and limitations

Bases use version 12 of the `.gasguides` format. **Remove** in Bases clears the markers from both hands. Save another copy for version 11 readers. **Remove** in Palms clears both hands and their markers. Use **Ctrl+Z** and **Ctrl+Y** for pose history. These guides stay out of artwork, recovery copies and exports.

The four markers align on a straight edge. Finger lengths, bends, thumb placement, depth, contact and final linework remain for later studies. At small scales adjacent dots may overlap on screen. Zoom in before judging the gaps.

[Previous · Palm guides](PHASE-170.md) · [Next · Finger lengths and spread](PHASE-172.md) · [Tests](TOOLCHAIN.md) · [User guide](GUIDE.md) · [Project page](../README.md)
