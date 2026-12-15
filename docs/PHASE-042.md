<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 042 · Custom canvas dimensions

Choose **File → New canvas size → Custom…**. Enter a width and a height in whole pixels, then choose **Create**. Each side can be **1 to 3200 pixels**. For example, enter 1537 × 911 for a landscape page. **Swap** changes it to 911 × 1537.

The fields start with the dimensions of the current page. Tab moves between fields and buttons. Create and Swap are available when both numbers are valid. Press **Esc** to cancel. After Create, save the previous drawing if asked. Cancelling either step keeps the previous drawing open.

## What changes on the page

Zoom and pan affect the view. PNG and SVG exports keep the exact width and height you entered. When a dimension is odd, symmetry and mirror copy use its exact center. A centered vertical guide on a 1537-pixel page sits at X = 768.5. Arrow keys move the guide by whole pixels while preserving that half-pixel offset.

## Live and assistants

Start with an empty saved drawing, enable Live and inspect the current revision. Send `studio_canvas` with that revision, `width` and `height`. The [Live command](LIVE.md) for the example is `REV canvas 1537 911`. The [D assistant bridge](PHASE-009.md) reports the new dimensions and revision. Each change saves immediately. Repeating the current size leaves the revision unchanged.

A locked layer or any existing object prevents this change. Undo and Redo restore the dimensions and centered guides. The default half-size preview rounds each dimension up, so the example returns 769 × 456 pixels. The last full-size pixel is at (1536, 910).

## Compatibility

Custom sizes use drawing format 18. Open them with Phase 042 or newer. Entering a [preset](PHASE-041.md) through Custom writes the same format as choosing it from the menu. The original 1600 × 1000 size still uses formats 1–16 and the five other presets use format 17.

## Scope and next check

The dialog starts a new drawing. Resizing existing artwork would need a choice of how to place or scale the contents. Before adding it, test a drawing with masks, gradients and several stroke widths and verify that Undo restores the original coordinates and appearance. At 3200 × 3200, one full-color buffer uses about 39 MiB. Check memory use on layered drawings before increasing the maximum edge.

[Back to the guide](../README.md) · [Canvas presets](PHASE-041.md)
