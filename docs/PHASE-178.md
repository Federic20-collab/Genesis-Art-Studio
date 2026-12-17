<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 178 · Stagger the support lines

Studio 0.179.0 supports a shared reference floor and a separate offset for each foot. In Pose press **4** or choose **Contact → Depth**. **Add** enables feet. Choose a side with **C**. Press **J** to move its floor up and **K** to move it down. Hold Shift to step by ten. **Zero** brings this side back to the shared line.

Each unit is a thousandth of page height. On a 2000 px page, set the right foot to −10 to raise its support line by 20 px. The sole stays where it was and now reads **below**. Press **Esc**, select the right heel or toe, then **T** to plant both marks. The left foot stays put. Moving the main floor shifts both references. A line outside the page blocks the edit.

The green projected span under the pelvis is shown only on a common floor. The horizontal support calculation still uses all supported x coordinates. Each side compares its marks to its own line. A heel or toe below that line excludes this whole foot from support. A floating foot also contributes nothing. Read the contact labels before tracing.

Use `studio_pose_contact` with both revisions, `side` and `depth` from −200 to 200. Read `feet.floorY` for the shared origin, `feet.profiles.right.levelY` for the right line in pixels and `feet.right` for contact. The offset is a page-space cue. It does not solve a ground plane, camera or physical balance.

[Previous phase](PHASE-177.md) · [Next phase](PHASE-179.md) · [Tests](TOOLCHAIN.md) · [Guide](GUIDE.md) · [Project](../README.md)
