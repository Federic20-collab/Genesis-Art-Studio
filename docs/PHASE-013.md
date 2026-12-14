<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 013 · One edit for several objects

An assistant can move an iris and several highlights together. Studio keeps their relative positions and saves the result in one step. Press **Ctrl+Z** to see the previous version and **Ctrl+Y** to restore the edit. The same controls work after a file-only editor replaces several drawing objects at once.

## Set transform

Choose stable object IDs from the active drawing. Read the current revision first. The [Live pipe](LIVE.md) accepts `REV transform-set N IDS… SX SY DEGREES DX DY [PX PY]`. For example, `REV transform-set 2 17 42 1 1 0 6 -4` moves objects 17 and 42 six pixels right and four pixels up. Replace the revision and the IDs with values from the drawing.

The MCP tool `studio_transform_set` requires `revision` and an array of unique `ids`. Optional fields are `scaleX`, `scaleY`, `degrees`, `dx`, `dy` and a two-coordinate `pivot`. Default scales are 1 and the other numeric values default to 0. The order of operations is scaling, clockwise rotation, then translation. The default pivot is the center of the combined geometric bounds. Width, names and stacking order stay unchanged.

The whole request fails on a missing or repeated ID, a locked object, invalid geometry or an anchor outside the sheet. Hidden objects can be included explicitly. A successful edit uses the usual revision check, save, redraw and acknowledgement. An unchanged drawing keeps its current revision.

## Session history

An accepted multi-object change uses one history step. As with other Live edits, Undo puts assistant writes on hold. Save your choice with **Ctrl+S** or Redo back to the saved revision. Starting a new change after Undo discards that redo branch.

The [history buffer](../source/studio/history.d) retains up to 128 complete steps within a budget of 2048 changed object positions. A single insertion, deletion, move in stacking order or object edit costs one position. A complete replacement of 512 objects costs 512, so four such replacements fit. Studio evicts the oldest whole steps when necessary. History lasts for the open session. Save a separate copy for a permanent checkpoint. Recovery stores the latest draft, without its undo stack.

## Checks

[History tests](../tests/history_tests.d) exercise mixed operations, 4097 edits to three positions in a full drawing, 12 complete replacements, 240 varying document lengths, Undo, Redo and branching. [Live tests](../tests/live_tests.d) cover a saved change involving a curve and a closed shape followed by a file replacement with an insertion and reordered objects. Two undos and two redos recover the expected objects and selected ID. The MCP fixture verifies common translation, rotation, duplicate IDs, invalid requests and the full set of 18 tools.
