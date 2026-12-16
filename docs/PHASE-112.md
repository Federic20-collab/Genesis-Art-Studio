<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 112 · Leave equal gaps between paths

Arrange objects of different sizes with the same amount of space between their edges.

## When the objects have different sizes

Choose three or more visible, unlocked objects outside masks. Press **Ctrl+Shift+A** or choose **File → Align or distribute objects…**. Select **Equal gaps across a row** or **Equal gaps down a column**.

Studio measures the actual path edges on the chosen axis. For example, if the first shape ends at X = 180, the last starts at X = 300 and the middle shape is 60 pixels wide, Studio places the middle shape from 210 to 270. Each gap is 30 pixels.

The two outer objects by center stay fixed. Interior shapes keep their dimensions, gradients and position on the other axis. **Ctrl+Z** reverses the arrangement in one step.

- Outline thickness can change the visible amount of white space. The measurement uses the path bounds.
- If the paths exactly fill the space, the edges can touch. If there is too little space, Studio keeps every object in place. Move the outer objects farther apart and try again.
- For evenly spaced center points regardless of size, use [center spacing](PHASE-111.md).

## Live and the assistant bridge

Add `"mode":"gaps"` to `studio_distribute` with the latest revision and 3 to 512 unique object IDs. For example, the following arguments use horizontal gaps.

```json
{"revision":42,"ids":[18,12,16],"axis":"horizontal","mode":"gaps"}
```

The [Live command](LIVE.md) is `42 distribute 3 18 12 16 horizontal gaps`. Use `vertical` for a column. An impossible gap returns `crowded` and leaves the file and revision untouched. Omitting the mode or passing `centers` through the bridge keeps the original center-spacing behavior.

## Verification

The native tests checked mixed widths and heights, thirds of a pixel, exact contact, preserved gradient offsets and Undo. The bridge checked two 30-pixel gaps in a saved drawing, a repeated request, a crowded set and the original default mode.

## Next check

Several related shapes may still have inconsistent sizes. Test matching the width, height or both dimensions to a fixed reference while preserving the other objects’ centers, rejecting zero dimensions and retaining one Undo step. [Phase 113](PHASE-113.md) adds all three reference size modes.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
