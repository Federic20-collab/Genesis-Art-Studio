<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 062 · Align through Live

A writing assistant can use the same [one-axis alignment](PHASE-061.md) as the artist. Live must be enabled on a saved drawing. A successful move is immediately visible and saved as a single edit.

## Choosing the target

1. Read the intended objects with `studio_get` or `studio_objects`. For a selection, read `studio_selection` and check its IDs before acting.
2. Call `studio_guides` for current positions and the revision. Recheck the intended objects if the drawing changed.
3. Pass explicit unique `ids`, that `revision`, a `guide` name and its `position` in page pixels to **studio_align_guide**. Retain the full precision of the reported coordinate.

| Guide | Position from the snapshot | Result |
| --- | --- | --- |
| `front`, `side`, `back`, `three-quarter` | Matching column’s `centerX` | Center the set horizontally |
| `shoulders`, `waist`, `hips`, `knees` | Matching landmark’s `y` | Center the set vertically |
| `crown`, `ground` | First or last entry’s `y` in `levels` | Place the top or bottom path edge |

For example, if the Side axis is at 800 and revision 42 contains the intended IDs, the [Live command](LIVE.md) is `42 align-guide 2 17 42 side 800`. The [MCP tool](PHASE-009.md) takes the equivalent arguments below.

```json
{"revision":42,"ids":[17,42],"guide":"side","position":800}
```

## While the artist works

Moving a guide leaves the drawing revision alone. The editor checks the destination again when the operation arrives. A removed column or a coordinate differing by more than 0.00000001 page pixel returns `guide-changed`. Read the guides again and reassess the move. Never retry an outdated edit blindly.

An unchanged result leaves history and the file alone. A hidden or locked part, repeated ID or invalid move prevents the whole edit. The command keeps the artist’s guide visibility settings. Use **Ctrl+Z** to undo a saved move and save that reversal when ready. The read-only bridge has no alignment command.

## Windows verification

On 16 December 2026 the standalone editor opened a separate 137-object copy of Lagoon Prism. The compiled MCP bridge rejected a Side coordinate of 799 without touching the file. The measured position of 800 moved IDs 69 and 70 in one saved update. After checking the saved revision, repeating that alignment returned `unchanged`. One **Ctrl+Z** and **Ctrl+S** restored the original SHA-256 digest.

A new client connecting immediately after the save initially failed to open the pipe. A read-only test reproduced the failure while the previous client held the pipe for 45 milliseconds. This can interrupt consecutive requests. Check a bounded wait before sending any bytes, preserving cancellation and never replaying an edit.

## Next check

Centering a detail on a guide loses its offset within a column. For repeated features on a reference sheet, test copying a selection to the same relative position in a different column. Preserve the source and reject a partial or out-of-range copy. The interrupted connection recorded above is addressed in [Phase 063](PHASE-063.md) before the next reference-sheet tool.

[Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
