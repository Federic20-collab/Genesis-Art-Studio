<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 160 · An editable pose guide

Use the pose guide in Studio 0.160.0 to try a stance before drawing the figure. Move the 16 joints over the page, keep one pose in a guide file and trace it on the canvas. The guide has its own Undo history.

## Try Weight Shift

1. Start a blank **1000 × 2000** page. Press **Ctrl+F7** and open [Weight Shift](../art/pose-001/Weight-Shift.gasguides). The shoulder and hip axes tilt in opposite directions. The figure leans toward the right side of the page.
2. Open **File → Figure guides → Edit pose guide…** or press **Ctrl+Shift+F9**. Drag the left elbow toward the chest. Watch the wrist follow. Press **Ctrl+Z**, then **Shift-drag** the elbow to leave the wrist in place.
3. Save your version under a separate name with **Ctrl+F8**. Press **Enter** to draw over a faint guide. To hide it, reopen the pose editor and press **Esc**. **F7** controls the separate column and head-division lines.

Without a loaded layout, opening the tool creates one centered standing figure from the current margins and shoulder, waist, hip and knee levels. **Reset** rebuilds it using the current levels. You can undo a reset.

## Controls

| In the pose editor | Effect |
| --- | --- |
| Drag a joint | Move it and every joint connected below it. Moving the pelvis translates the entire figure. |
| Shift-drag | Move only the selected point. Hold Shift when starting the drag. |
| Tab or Shift+Tab | Cycle through points, including overlapping ones. |
| Arrow keys or Shift+arrows | Move the selected branch by 1 or 10 document pixels, subject to layout precision. |
| Drag empty space, Space-drag or middle-drag | Pan the pose view. |
| Wheel, +, −, F or 1 | Zoom, fit the page or use actual size. Leaving the tool restores the drawing view. |
| Ctrl+Z, Ctrl+Y, R | Undo, redo or reset the guide. A completed drag counts once. Up to 32 changes are retained. |
| Esc during a drag | Restore all points at the start of the drag. Releasing outside the allowed range also rolls back the drag. |
| Enter or Esc when idle | Return to drawing with a tracing guide or hide the guide. |

### Joint names

Left and right follow the displayed page. The pelvis owns both hip branches and the waist. The waist carries the neck, which carries the head and both shoulders.

- Spine — `pelvis`, `waist`, `neck`, `head`
- Arms — `left-shoulder`, `left-elbow`, `left-wrist`, `right-shoulder`, `right-elbow`, `right-wrist`
- Legs — `left-hip`, `left-knee`, `left-ankle`, `right-hip`, `right-knee`, `right-ankle`

## Saving and sharing

Use **Save** inside the pose editor or **Ctrl+F8** while tracing to save one visible pose in a version 4 guide layout. Save before opening another layout, starting a new drawing or closing Studio. Hiding keeps the pose in memory but excludes it from subsequent guide saves. Loading a guide replaces the current layout and begins a new pose history. Earlier layouts remain readable. Saving without a visible pose retains the existing format rules for versions 1–3.

The guide stores positions in millionths of page width and height. Coordinates follow a new page size. Preserve the aspect ratio to keep the figure's proportions. One guide spans the page, even in a multi-column layout. Drawing files, recovery copies, PNG, SVG and 3D exports exclude these points.

## Live assistants

Enable Live on a saved drawing before opening the pose editor. The drawing reports `paused` during posing. Use `studio_pose` to read both revisions. A writable client can call `studio_pose_move` while the artist is in the editor. For example, with matching revisions on the sample page, send `{"revision":42,"poseRevision":3,"joint":"left-elbow","position":[261,622]}`. The reply includes all joints and the latest pose revision. A newer manual pose or an off-page move prevents the change. Use **Ctrl+L** to disconnect. [Live details](LIVE.md)

## What the tests show

On the original layout the left elbow moved from (221, 682) to (261, 622). The wrist followed from (337, 820) to (377, 760). All 14 other points stayed fixed. Moving the right knee to (570, 1444) brought its ankle to (541, 1802). A separate single-joint edit kept the ankle in place. The saved pose reopened exactly.

This first guide translates points. The connection to the parent can stretch or shorten. Joint angles, segment lengths, supporting-foot contact and balance still need review. The guide does not deform existing artwork.

## Next check

Test a fixed-length limb pivot and a planted-foot constraint on an independent pose. Compare joint spacing before and after each change and check Undo.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
