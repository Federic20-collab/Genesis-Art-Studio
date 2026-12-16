<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 061 · Align a selection to a guide

Select a detail or several parts of a figure. Press **A** or choose **File → Figure guides → Align selection to guide**. Press **Esc** to leave the menu without moving anything.

| Choose | What moves |
| --- | --- |
| Front, Side, Back or Three-quarter | The horizontal center moves to the column axis. Height stays fixed. |
| Shoulders, Waist, Hips or Knees | The vertical center moves to the chosen landmark. Horizontal position stays fixed. |
| Crown or Ground | The top or bottom edge moves to the corresponding figure limit. |

Only configured columns are available. Adjust the sheet with **Shift+F7**, the landmarks with **Shift+F8**, or [open a saved layout](PHASE-058.md). The editor reveals the relevant guides when you choose a destination. Hide the overlay with **F7**.

## What changes

The editor measures the combined paths, including curve extrema. Line thickness and the reach of control handles do not set the edges. All selected parts move by the same amount, including gradient handles. One **Ctrl+Z** reverses the move. A second alignment to the same place adds no history.

An unavailable target, a protected member or a move that would put an anchor outside the canvas leaves the entire selection in place. If a large selection cannot fit at the target, try a smaller selection or change the sheet layout.

## Windows verification

On 16 December 2026 the editor started with only Windows directories on PATH. On an isolated 137-object copy of Lagoon Prism, **A** opened the menu with Three-quarter disabled for the three-column sheet. Choosing **Waist** moved Light / inner drop vertically to the 38% line, kept its horizontal position and revealed the guides. **Ctrl+Z** restored the original position and Saved state. The working file retained its original hash.

## Next check

An assistant can read guides, but reconstructing a group’s path bounds outside the editor risks a different result. Add a single Live action for explicit object IDs with the same geometry checks. Reject a stale guide position even when the drawing revision is unchanged. [Phase 062](PHASE-062.md) adds this operation with guards for both the drawing revision and the requested position.

[Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
