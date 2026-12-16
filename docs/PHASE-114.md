<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 114 · Size a selection in pixels

Resize one path or a group around its center. See the change on the canvas while you type.

## Size a drawing detail

1. Select one or more visible, unlocked paths outside masks.
2. Press **Ctrl+T** or choose **File → Size selection…**.
3. Enter a width or a height from 1 to 3200 whole drawing pixels. The canvas previews the result as you type. Clear **Keep proportions** if you want to set both dimensions yourself.
4. Choose **Apply** for one Undo step, or **Cancel** to leave the drawing as it was.

The size is measured around the combined paths. A 300 × 100 selection resized to a width of 100 displays a height of 33 while the paths keep the full one-third scale. If you clear **Keep proportions**, both fields become exact targets. The initial display values are rounded.

## What changes

All selected paths resize together around the center of their combined bounds. Spacing, Bézier handles and gradient endpoints scale along with them. Outline thickness stays fixed. To resize paths individually around their own centers, use [Match size](PHASE-113.md).

On a horizontal or vertical line, only the nonzero side is editable. The scale limits are 0.001 to 64 per axis. The editor disables **Apply** when a target is unchanged, invalid or would push an anchor off the page or a handle or gradient past its limits.

## Assistant editing

The writable [bridge](PHASE-009.md) accepts `studio_resize_objects` with `revision`, `ids` and at least one of `width` or `height`. Supply both dimensions to set them independently. A successful change is saved in one edit.

```text
42 resize-objects 2 17 20 width 400
```

This [Live](LIVE.md) example asks Studio to make the combined paths 400 pixels wide. Use `height 200` to choose a height instead, or `both 400 180` to set both dimensions.

## Windows verification

Hidden native controls checked the displayed height of 33, the fractional position of the preview, editing the other field, independent sizes and invalid text. Editor tests covered changing values repeatedly, locked parts, a mask, Cancel, Undo and Redo. Three paths with a combined center at (230, 260.5) kept that center through linked and independent bridge edits.

## Next check

A whole-selection transform cannot raise one corner of an eyelid independently. Test entering a precise anchor position directly in the editor. Its handles should travel with it, every other anchor should remain fixed, and Cancel or Undo should recover the original curve. [Phase 115](PHASE-115.md) adds precise anchor positioning with a live preview.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
