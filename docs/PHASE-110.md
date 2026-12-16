<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 110 · Align paths to a fixed object

Center a pupil on an iris, line up several edges or match a row of details without moving the reference.

## Center a pupil on an iris

1. Press **V** and select the pupil. Hold **Shift** and click the iris on a visible part outside the pupil. In Objects, you can Ctrl-click individual rows instead.
2. Press **Ctrl+Shift+A** or choose **File → Align objects to primary…**. The first line shows the name and ID of the **Fixed** object. Check that it is the iris. Press **Esc** to cancel if another object is primary.
3. Choose **Center both axes**. The pupil and its gradient move together. The iris stays fixed. **Ctrl+Z** restores the whole edit.

Adding an object individually makes it primary. A range or a search selection can have a different primary, so check the menu before applying. Use visible, unlocked objects outside masks.

| Choice | Movement |
| --- | --- |
| Left edges, Centers on X, Right edges | Horizontal only |
| Top edges, Centers on Y, Bottom edges | Vertical only |
| Center both axes | Horizontal and vertical |

## What moves

Each selected object aligns independently to the fixed path. This can overlap objects. To move a drawing as a unit while preserving its internal spacing, use [guide alignment](GUIDE.md#drawing-a-reference-sheet) instead.

The bounds follow the actual Bézier curves. Handle positions beyond the curve and outline thickness do not expand them. A translation keeps the path, its handles and active gradient together. If any move would place an anchor outside the canvas or a control beyond the drawing limits, Studio leaves the selection where it was. Repeating an alignment that is already satisfied adds no history entry.

## Live and the assistant bridge

Use `studio_align_objects` with the latest revision. Include the fixed reference in the list of 2 to 512 unique IDs. For example, to center object 12 on object 18 at revision 42, send the following arguments.

```json
{"revision":42,"ids":[12,18],"reference":18,"alignment":"center"}
```

The [Live command](LIVE.md) is `42 align-objects 2 12 18 18 center`. Other targets are `left`, `center-x`, `right`, `top`, `center-y` and `bottom`. A changed request saves once.

## Verification

The native tests moved an oval with a radial gradient and an arched path to a fixed shape in all seven modes. They checked the unchanged reference, a separate unselected object, Undo, Redo and a repeated command. A workspace check verified linear gradient translation. The bridge checked the written positions, a missing reference, stale input and a move that would cross the page boundary.

## Next check

Alignment can place several parts on one axis. Test equal spacing for three or more details along a row or column, leaving the two extremes fixed. Include a reversed selection order and fractional centers. [Phase 111](PHASE-111.md) adds spacing under **File → Align or distribute objects…** using the same shortcut.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
