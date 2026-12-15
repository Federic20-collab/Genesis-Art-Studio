<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 038 · Drag layers and folders

Press **Shift+F3** to open [Layers](PHASE-031.md). Drag a layer name or a folder header to change the stacking order. The top of the list is closest to you.

## Try a move

1. Clear the layer search so the full stack is visible.
2. Hold the mouse button or pen on the name of the layer to move. Drag to the upper half of a destination row to place it above that row, or to the lower half to place it below. A folder header moves the entire folder, even when expanded.
3. Watch the line. **Mint** marks a valid destination. **Red** marks a blocked move. The message at the bottom explains the restriction. The original order stays on the canvas until you release.
4. For a longer list, hold the pointer just inside the top or bottom edge of the rows, or scroll the wheel while dragging. Release over the list to apply the move. Press **Esc** or release outside the rows to cancel.
5. Press **Ctrl+Z** to undo the whole move, even across several rows. **Ctrl+Y** restores it. Save with **Ctrl+S**.

A click still selects a layer or folds a folder. The eye and lock controls keep their own actions. The [folder order buttons](PHASE-037.md) still move one step at a time.

## What travels together

- An [artwork layer and its mask](PHASE-035.md) move as a pair. Drag either row. The eye, lock and mask mode stay with each row.
- A [clipping base](PHASE-034.md) carries the consecutive clipped layers above it and their masks. You can reorder the clipped layers within that stack. Studio rejects a move that would redirect any clip or split a base from followers in another folder.
- Drag a member within its own folder. Drag the header to move all the members together. A move from outside the folder places the source above or below the entire folder. To change membership, use the [Folders menu](PHASE-036.md).
- A locked row in the moving block or between the source and destination prevents the move. Releasing in the original position or on a blocked destination makes no history entry.

## Use a Live assistant

Read `studio_layers` for the revision, folder names, mask targets and artwork IDs. The response is in back-to-front order. In `studio_layer`, supply `layer` and `target` as artwork IDs. Use `above` or `below` to move one layer and its attached rows, or `folder-above` or `folder-below` to move the source member's entire folder.

For example, to put the folder containing layer 4 behind layer 2 at revision 52, send this call.

```json
{"revision":52,"layer":4,"action":"folder-below","target":2}
```

Studio saves the new order as one edit. Use the revision in the reply for the next command. An unchanged order keeps the previous revision. Live pauses during an artist's drag. Save the manual changes before resuming Live. See the [native commands](LIVE.md).

## Verification and limits

The offline checks cover panel hit areas at 96, 144 and 192 DPI, a one-row viewport, cancellation, locks, clipping, masks, Undo, recovery and both assistant interfaces. The local Amber Orbit check moved four layers across two neighbors in one edit. The reverse order restored the drawing and its 1600 × 1000 PNG preview byte for byte. The same check passed for an unfiled clipping base with three followers and for a layer moved across an entire folder. Ordering uses the existing drawing formats.

Search results omit other rows and can hide a locked or clipped neighbor. Dragging is disabled while filtering. Revisit this if the panel can display the omitted rows at a proposed destination.
