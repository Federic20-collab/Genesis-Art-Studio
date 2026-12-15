<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 036 · Layer folders

## Organize a drawing

Press **Shift+F3** to open [Layers](PHASE-031.md). A folder keeps adjacent artwork layers together in the list. Collapse it to make room for the rest of the stack. Its layers keep their positions and continue to draw, clip and blend as before. Masks follow their artwork. A folder uses no layer slots.

1. Select an unlocked layer. Choose **Folders → New folder from layer…**, type a name and press **Enter**.
2. Choose **Folders → Include layer above** or **Include layer below**. Repeat to grow the folder one neighboring layer at a time. Both commands follow the edges of the folder, even if a member in the middle is active.
3. Click the folder header to collapse the rows. The number counts all rows inside, including masks. If the active layer is inside, its name appears beside the folder name. Click the header again to expand it.
4. Type a layer or folder name in the search field. Search shows matching rows even in closed folders. Clear the search to restore the previous view.
5. Press **Ctrl+S** to save. Folding and unfolding are saved edits. **Ctrl+Z** and **Ctrl+Y** undo and redo them. An assistant connected through Live can resume after you save.

## Change a folder

Choose a member or its mask, then open **Folders**. **Rename folder…** changes the shared name. Use a unique name of up to 48 UTF-16 code units. Avoid double quotes and leading or trailing spaces. **Remove layer from folder** works on an edge layer. Removing the last member removes the folder. **Dissolve folder** keeps all artwork, masks and layer settings.

Choose [**Duplicate folder**](PHASE-039.md) to create a second version directly above the first. The copy keeps the folder eye and all individual settings. Use the two folder eyes to compare versions.

Folders have one level. A layer belongs to at most one folder. **Raise** and **Lower** can reorder members inside a folder. A move that would split a folder is disabled. Remove an edge member or dissolve the folder first. To join a layer that's already in another folder, remove it from that folder first. Locked artwork must be unlocked before changing its membership or renaming or dissolving its folder. You can still fold it.

Use a layer's eye to hide its paint. [Phase 037](PHASE-037.md) adds a separate eye and order controls for the entire folder. [Clipping](PHASE-034.md) can cross a folder boundary, and [object groups](PHASE-015.md) can span layers.

## Save and reopen

Drawings with folders use **format 15** and need Phase 036 or later while all folder eyes are on. Hidden folders require format 16. To share with an earlier version, save a copy and dissolve all folders in the copy. Studio selects the earliest format that supports the remaining features. PNG and SVG exports keep the same visible result. Recovery keeps the folder state and any unfinished path on its original layer.

## Use a Live assistant

Read `studio_layers` for the revision and the IDs in drawing order. The `folder` field is empty for an unfiled layer. Masks report the folder and `collapsed` state of their artwork. Target the artwork ID for folder edits.

For example, if layers 4 and 5 are neighboring unfiled layers at revision 52, send these arguments to `studio_layer` one call at a time. Use the revision returned from each call.

```json
{"revision":52,"layer":4,"action":"folder","name":"Planet light"}
```

```json
{"revision":53,"layer":5,"action":"folder","name":"Planet light"}
```

```json
{"revision":54,"layer":4,"action":"collapse"}
```

Use `expand`, `rename-folder` with a new `name`, `unfile` or `dissolve` to change the folder. Each accepted change saves immediately. A stale revision or a paused session leaves the file alone. See the [Live command reference](LIVE.md).

## Verification and limits

The focused check groups a clipped layer, its base and their two masks. It checks stroke identity, Undo, Redo, reopening, picking and export pixels. The local Amber Orbit check replayed 125 saved edits to reconstruct 110 objects on eight layers. Full-size transparent PNG previews matched byte for byte before grouping, while collapsed and after expanding and removing a member. Dissolving the last folder restored the original format 13 file byte for byte.

See [Move and show whole folders](PHASE-037.md) for whole-folder actions that preserve clipping bases, mask pairs and locks in one Undo step.
