<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 107 · Shift the hue of a selection

Try a different color scheme across several paths and gradients in one live preview.

## Try another color scheme

Select one or more visible, unlocked objects outside masks. Press **Shift+U** or choose **File → Shift hue of selection…**.

1. Choose **Stroke**, **Fill and stops** or both. Unavailable channels are disabled.
2. Enter an angle from 1 to 180 degrees. The **− 5** and **+ 5** buttons step through the range. Choose **Positive** or **Negative** and watch the canvas.
3. Click **Apply** to commit the preview as one edit, or **Cancel** to keep the original colors. **Ctrl+Z** restores the whole selection’s prior paint.

| Starting color | Positive 120° | Negative 120° |
| --- | --- | --- |
| Red | Green | Blue |
| Green | Blue | Red |
| Blue | Red | Green |

For example, select the iris paths and leave **Stroke** unchecked to keep their outlines. Use **Shift+F5** after applying to check the [grayscale view](PHASE-074.md). Different hues can look brighter or darker even when their channel range stays the same.

## What stays intact

Each preview starts from the committed colors. Trying several angles does not accumulate rounding. A separate Apply starts a new edit from the previous result. To reverse an edit exactly, use Undo.

Neutral grays, disabled paint, object geometry, pressure, opacity, gradient positions and stop opacity stay unchanged. Both linear and radial gradients use the same angle at every active stop. [Lighten or darken](PHASE-076.md) remains available with **Shift+K**.

## Verification

The selection tests checked positive and negative turns, half turns, all 256 grays and a mixed selection of open paths, shapes and gradients. The hidden dialog checked invalid input, direction changes and cancellation. The renderer sampled the changed and unchanged paths independently at 96, 144 and 192 DPI.

## Next check

Live clients can adjust tone but would need separate paint edits to rotate a palette. Test one revision-checked command for the same angle, channels and gradient stops, including refusal of a mixed locked selection. [Phase 108](PHASE-108.md) adds the same rotation to Live and the writable assistant bridge.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
