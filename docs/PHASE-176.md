<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 176 · Hold a thin card

The contact controls for Phases 176–179 ship together in Studio 0.179.0. Use a separate [Weight Shift](../art/pose-001/Weight-Shift.gasguides) layout on a 1000 × 2000 page. Open guides with **Ctrl+F7**, then enter Pose with **Ctrl+Shift+F9**.

## Compare the two contacts

1. Press **2** or choose **Contact → Card**. Choose **Add** if the pose needs hand guides. Select **Left** or **Right** with **C**. Use **D** to cycle fields and **J / K** or **− / +** to adjust. Shift reverses the field cycle or takes a larger step.
2. On **Order**, choose **Thumb back** or **Index back**. The first target stays at the index tip. A second target appears on the opposite face. Green confirms reach. An orange line shows the distance left when the thumb is too short or too close to its root.
3. Set **Tilt** between −80° and 80°. **Gap** is the projected distance between the faces, 2–40% of palm length. **Slide** moves the thumb target along the card by −60% to 60% of palm length. Compare a 20% gap with a 14% slide. The two thumb segments retain their lengths.
4. Switch **Order** off to recover the prior free thumb or pinch. **Reset** clears all four card settings on this side. **Esc** returns to the main pose controls. Change thumb length and finger pose there if the gap stays open. Use **Enter** to trace or **Ctrl+F8** to save separately.

## Check the outline

Zoom in to inspect the two pads, then fit the page with **F**. A small lip extends beyond the targets. Only the rear digit is clipped against this strip. Other fingers and body lines can cross it. This is a construction aid for a thin object. It does not insert a painted envelope, infer depth or change ink. New grip settings require layout 17. Removing Shape removes its grip.

## Assistant access

With Live on and Shape enabled, read `studio_pose`. Call `studio_pose_contact` with both current revisions, `side` and any of `order` (0 off, 1 thumb behind, 2 index behind), `tilt`, `gap` or `slide`. Inspect the palm's `grip`, `projection.card` and `projection.thumb`. The latter reports the residual in pixels. The configured gap and outstanding reach are different measurements.

[Previous phase](PHASE-175.md) · [Next phase](PHASE-177.md) · [Tests](TOOLCHAIN.md) · [Guide](GUIDE.md) · [Project](../README.md)
