<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 180 · Move a path with a limb

Studio 0.181.0 combines a rigid joint frame with the [selection preview](PHASE-181.md). The binding lasts for one pose edit. A good first test is a stripe along a sleeve.

1. Select the stripe in Edit. Open Pose with **Ctrl+Shift+F9**. Line up the elbow and wrist with the artwork before attaching the stripe.
2. Select the wrist with a click or **Tab**. Choose **Bind** or press **Z**. The bottom bar shows the bound joint and number of paths. A wrist uses the elbow as its origin.
3. Turn on **Pivot** with **P** to keep the forearm length fixed. Drag the wrist through a short arc. Watch the stripe turn around the elbow. Release the pointer and check both ends.
4. Choose **Cancel** or press **Esc** to release the artwork without editing it. The pose keeps its own changes. **Ctrl+Z** in Pose steps through guide edits.
5. To keep the preview, choose **Apply** or press **Shift+Enter**. Studio returns to drawing with the guide behind the ink. Use drawing Undo to restore the path. Save the drawing and guide separately.

| Selected joint | Origin | Direction |
| --- | --- | --- |
| Elbow | Shoulder | Upper arm |
| Wrist | Elbow | Forearm |
| Knee | Hip | Thigh |
| Ankle | Knee | Lower leg |

## What follows the joint

The original path follows the origin and rotation in document pixels. Its size, handles relative to the path, line widths and paint travel together. Shortening a guide in Free mode can leave the artwork past the endpoint. Use Pivot if the end must stay aligned.

The selected joint stays bound while you adjust other handles. A limb shorter than 0.01 px has no usable direction. A collapsed limb or off-page anchor blocks application. Move the guide back to a valid position or cancel. An unbound guide still works as a tracing aid.

[Previous · Foot roll](PHASE-179.md) · [Next · Selection preview](PHASE-181.md) · [Tests](TOOLCHAIN.md)
