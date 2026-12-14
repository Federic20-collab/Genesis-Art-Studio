<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 012 · Refining a closed outline

Select **Edit** (**V**) and click a visible, unlocked shape. Zoom in to separate nearby anchors. Small squares mark anchors and circles mark their handles. Right-click a point on the edge or one of the squares.

| Action | Result |
| --- | --- |
| Insert anchor here | Add an anchor at the nearest point of the selected edge. The two new cubic segments follow the original curve. |
| Split following edge at midpoint | Use the parameter halfway through the segment after this anchor. On the final anchor this splits the closing edge. |
| Straighten edge | Point both controls along the segment between its endpoints. |
| Smooth anchor | Align this anchor’s handles along a common tangent based on the neighboring anchors. |
| Make corner | Aim the handles toward their respective neighbors so they can bend independently. |
| Remove anchor | Rejoin the adjacent edges. The editor tries to recover the original cubic when both edges still describe a subdivision. Otherwise the two neighbors keep their current controls and the outline may change. |

**Insert** with the pointer on an edge or square is a shortcut for the first available split action. Use **Ctrl+Z** to undo each operation. Each closed shape holds 2 to 16 anchors. New anchors must lie on the sheet. Open strokes have two endpoints and one cubic. **C** closes one with a straight return edge if a closed shape is what you want.

During a handle drag **Ctrl** keeps the opposite handle aligned at its old length. **Ctrl+Shift** also makes their lengths equal. Release the modifiers before finishing the drag to restore the independent opposite handle. The saved drawing contains the actual handle coordinates.

## Live editing

Use `REV node ID INDEX split T` or `REV node ID INDEX ACTION` with `straighten`, `smooth`, `corner` or `remove`. The [Live guide](LIVE.md) explains the revision. The MCP equivalent is `studio_node` with `revision`, `id`, `node`, `operation` and a numeric `t` only for `split`. The parameter is strictly between 0 and 1 and follows the cubic equation. It can differ from the fraction of total path length.

Anchor indices start at zero. Split and straighten target the segment starting at that index. The split creates a new anchor at index + 1 and shifts later indices up. Removing a point shifts later indices down. Inspect the object again before a follow-up edit. For a closed shape’s incoming or outgoing control, `studio_point` accepts optional `coupling` set to `link` or `mirror`. Each edit remains one saved Live revision.

## Checks

The [geometry tests](../tests/node_tests.d) split and rejoin each quarter of an oval at 99 positions. They compare every segment at 101 samples. A deterministic 300-curve search test compares edge picks against 4097 samples per segment. Further cases cover the closing edge, page and count limits, linked handles, cancellation, Undo, Redo and protected parts. The Live and bridge tests exercise both protocols. A temporary oval in the desktop app verified insertion through the right-click menu and Insert, removal and Undo back to an empty document.
