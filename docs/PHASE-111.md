<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 111 · Space object centers evenly

Distribute details along a row or column while keeping the two outer objects in place.

## Arrange a row of details

1. Place the leftmost and rightmost objects where you want them. Put the remaining objects somewhere in between.
2. Select at least three visible, unlocked objects outside masks. Use **Ctrl+Shift+A** or **File → Align or distribute objects…**. This menu also contains the [primary alignment controls](PHASE-110.md).
3. Choose **Evenly across a row**. Studio keeps each object’s height on the page. Choose **Evenly down a column** to preserve its horizontal position instead.

For a straight row, first use **Centers on Y** to align the heights, then **Evenly across a row**. Each action can be undone separately.

## How Studio measures the spacing

The operation uses the centers of the actual paths, excluding stroke thickness. If three centers start at 100, 200 and 401 pixels, the middle one moves to 250.5. Objects with different widths can have unequal gaps between edges. The outer centers stay fixed. Equal starting coordinates use drawing order to resolve ties.

Studio moves gradient handles with the paths and leaves unselected objects alone. If any object cannot fit, the whole request stops without changing the drawing. Repeating an already satisfied spacing adds no Undo step.

## Live and the assistant bridge

Use `studio_distribute` with the latest revision, 3 to 512 unique IDs and an axis. The order of IDs does not set the spatial order.

```json
{"revision":42,"ids":[18,12,16],"axis":"horizontal"}
```

The [Live command](LIVE.md) is `42 distribute 3 18 12 16 horizontal`. Substitute `vertical` to space down a column. A changed request saves once.

## Verification

Native tests covered both axes, fractional intervals, tied centers, translated gradients, preserved extremes, Undo and Redo. They also checked that a wide path could block a move without shifting any other path. The bridge checked half-pixel spacing and an unchanged result when repeating the request with a different ID order.

## Next check

Mixed widths can leave visibly uneven gaps even when the centers are equidistant. Test equal clear gaps between path bounds, including an explicit refusal when there is too little space to avoid overlap. [Phase 112](PHASE-112.md) adds equal gaps between path bounds.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
