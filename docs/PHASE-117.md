<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 117 · Bend a curve directly

Pull one edge of an open curve or a closed shape while keeping its ends fixed.

## Reshape a single edge

1. Choose **Edit** (**V**) and select one visible, unlocked path.
2. Hold **Ctrl**, press on the line between anchors and drag. Start away from the squares and round handles. Those controls keep their own actions.
3. The marked point moves with the pointer. Release to keep the bend or press **Escape** to cancel. **Ctrl+Z** reverses the gesture in one step.

Dragging the body normally still moves the path. To change one handle independently, use [Position handle](PHASE-116.md). To move an endpoint, use [Position anchor](PHASE-115.md).

## How the edge changes

Studio finds the closest point on the edge when the drag starts. It keeps both anchors fixed and adjusts the two handles that define that edge. Neighboring edges, gradients, outline width and pressure settings stay unchanged.

The point nearer one end gives its nearer handle more of the movement. Pull near the middle for a gentler change. If a move would exceed the handle limits, Studio keeps the last valid bend. Move back toward the starting point or cancel the gesture.

## Assistant editing

The writable [bridge](PHASE-009.md) accepts `studio_bend` with `revision`, `id`, `edge`, `t`, `dx` and `dy`. Use edge 0 for an open curve. Closed edges start at the specified zero-based node and run toward the next one. The final edge returns to node 0.

```text
42 bend 17 0 0.5 0 -45
```

This [Live](LIVE.md) example pulls the parameter midpoint of edge 0 up by 45 drawing pixels. The cubic parameter `t` must be strictly between 0 and 1. Its midpoint need not be halfway along the measured arc. Offsets are relative. A successful change saves once.

## Windows verification

Tests dragged at parameters 0.25, 0.5 and 0.75. They checked fixed endpoints, multiple moves without accumulation, returning to the start, Cancel, Undo, Redo and the last valid bend. A closing-edge test compared the full gradient shape against the expected two-handle edit. The bridge verified the saved coordinates of an open curve and a closed shape. Reversing the open bend restored the original saved bytes.

## Next check

The checks use synthetic pointer positions. A physical mouse and pressure-sensitive pen session on a detailed reference drawing would test whether the nine-unit hit radius makes closely spaced controls easy to distinguish at different display scales. Revisit the radius if an intended edge drag repeatedly grabs a handle. [Phase 118](PHASE-118.md) expands drawing capacity and measures object matching. The physical pen check remains open.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
