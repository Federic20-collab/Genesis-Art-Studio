<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 039 · Duplicate layers and folders

Make an editable variation in place. Studio puts the copy immediately above its source. Its paint, opacity, blend mode, masks and eye settings start out the same. If both versions are visible, their colors can build up. Hide one to compare them.

## Try it in Layers

1. Press **Shift+F3** and select a layer. Click **Duplicate** or press **Ctrl+Shift+D**. In short windows the button reads **Copy** and **+** adds an empty layer.
2. To copy an entire folder, select any member and choose **Folders → Duplicate folder**. With the folder collapsed, **Duplicate** also copies the whole folder. Search results show individual members. Use the menu for the whole folder while searching.
3. The copy becomes active. Its name ends in **copy**, **copy 2** or the next free number. Press **F2** to rename a layer. To compare two folders, switch their [folder eyes](PHASE-037.md) one at a time.
4. **Ctrl+Z** removes the entire copy in one step. **Ctrl+Y** restores it. Use **Ctrl+S** to save. **Ctrl+D** still duplicates selected objects.

## What stays together

- Choose an artwork layer or [its mask](PHASE-035.md) to copy the pair. If you start on a mask, you finish on the new mask.
- A [clipping base](PHASE-034.md) brings its clipped layers and their masks. Their new base is the copied artwork. Copying one clipped layer keeps the same base.
- A layer copy stays in its current folder. A whole folder gets a separate name and keeps its open or closed state. Empty layers and hidden members count too.
- Paths keep their geometry and labels. They get fresh IDs, independent ink coats and separate group names. If a group extends outside the copy, only the copied members form the new group. A manual copy selects the copied members of the current selection.

## Live assistants

Read `studio_layers` for the revision and the source artwork ID. Use `studio_layer` with `duplicate` for one artwork layer and its attachments, or `duplicate-folder` for all members. Supply an artwork ID even if you are working on a mask.

```json
{"revision":52,"layer":4,"action":"duplicate-folder"}
```

A successful call saves once and returns the new revision. Each entry in `copies` maps a source layer ID to its new ID, including mask rows. Use the returned IDs for follow-up edits. The artist's active layer stays in place during Live edits. See the [native protocol](LIVE.md).

## Limits and checks

Unlock all included layers, masks and objects first. Leave room for the whole copy within **16 layer rows** and **512 objects**. Each mask uses a row and its paths count as objects. If clipping crosses a folder boundary, keep the base and its followers in one folder before copying the stack. Studio refuses partial copies. Revisit this restriction if the format gains explicit links to clipping bases.

The offline checks exercise both panel layouts, recovery, independent masks and groups, clipping, name collisions, capacity, Undo and Redo, saved documents and both assistant interfaces. Copies use the [existing file formats](PHASE-031.md).

On 15 December 2026 the local Amber Orbit check copied the Planet light folder in one Live edit. Its four layers and 23 objects took the drawing from 110 to 133 objects. With the original folder hidden, the 1600 × 1000 PNG preview matched the original byte for byte. Reducing the copied base to 25% opacity changed the preview. Hiding the copy and showing the original restored the exact initial preview.
