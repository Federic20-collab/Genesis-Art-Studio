<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 179 · Roll around a planted heel or toe

Studio 0.179.0 brings together [card contact](PHASE-176.md), [shoe profiles](PHASE-177.md), [staggered floors](PHASE-178.md) and ankle rolls.

1. Open a 1000 × 2000 page. Load [Weight Shift](../art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7** and enter Pose with **Ctrl+Shift+F9**.
2. Choose **Contact → Shoe** or **3**. Add feet if needed and increase Height. Press **5** for **Roll** and select a side with **C**.
3. With both marks on the local floor, press **K** to raise the heel about the toe. Hold Shift for ten degrees. Compare 0° and 21°. The planted end stays fixed while the ankle moves and the knee bends. Use **Zero** to flatten the sole before pressing **J** to lift the toe about the heel.
4. Check the other leg, contact label and silhouette. **Ctrl+Z** undoes a pose edit. **Ctrl+Y** restores it. **Esc** closes Contact. **Enter** traces the guide. Save a separate layout with **Ctrl+F8**.

## Why a roll may stop

The selected pivot must touch its own floor. Check for an end below the line, a pinned ankle, a collapsed or vertical axis, knee constraints, leg reach and page edges. A blocked request preserves the current pose. A nearly straight leg can move its knee a long way for a small ankle change. Review the bend side at full-figure scale.

**Zero** rotates the ankle back with the sole. **Plant** and **Lift** position the marks without moving the ankle. With a visible shoe they retain the measured length when flattening a tilted sole. Recheck the cuff after manual changes. Contact guides leave artwork alone.

## Assistant and file checks

Send `studio_pose_contact` with current `revision`, `poseRevision`, `side` and absolute `roll` in degrees (−60 to 60). The response includes the measured integer roll in `feet.profiles`. A hand setting and a foot setting on one side can share one request. A failed field cancels the entire request.

Layout 17 saves non-default contact settings with the corresponding hand or foot guides. Roll itself uses the existing ankle, knee, heel and toe positions. For older readers reset both cards, both shoes and both depths, then save another copy. This restores the older layout format, retaining any changed joint coordinates. See [the layout description](ARCHITECTURE.md).

[Previous phase](PHASE-178.md) · [Next · Limb frame](PHASE-180.md) · [Tests](TOOLCHAIN.md) · [Guide](GUIDE.md) · [Project](../README.md)
