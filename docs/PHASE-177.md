<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 177 · Fit a shoe to the foot

In Studio 0.179.0 open Pose and press **3** or choose **Contact → Shoe**. **Add** creates the heel, toe and floor handles when needed. Press **C** to choose a foot. Increase **Height** once from zero for a 52% starting cuff. Click the value or press **D** to cycle the controls. Try **J / K** or hold Shift for larger steps.

| Field | Range as a percentage of heel-to-toe length |
| --- | --- |
| Height | 20–85 for the cuff. Zero hides the profile. |
| Toe | 8–32 above the sole seam |
| Sole | 2–12 from the floor to the seam |

The ankle determines the collar position along the sole. Both ends of the bottom edge sit on the original marks. **Reset** clears this shoe and preserves its floor offset. Return with **Esc** to drag heel or toe, or move the ankle with the leg. The header shows contact and measured length in page pixels. Try 53%, 14%, 6% and compare both feet.

If the ankle projects beyond the expected heel area or below the sole, check the red outline. A vertical or collapsed heel-to-toe axis has no usable side view. Move one end sideways. Extreme proportions still need a visual check. The profile represents a shoe seen from the side. It cannot establish toe anatomy, sole width or perspective.

A writable assistant uses `studio_pose_contact` with both revisions, `side`, and one or more of `height`, `toe` and `sole`. Enable feet first with `studio_pose_feet`. Read `feet.profiles.left` or `right` for length, settings, projected edge, signed ankle clearance and the warning. A missing profile leaves the settings available.

[Previous phase](PHASE-176.md) · [Next phase](PHASE-178.md) · [Tests](TOOLCHAIN.md) · [Guide](GUIDE.md) · [Project](../README.md)
