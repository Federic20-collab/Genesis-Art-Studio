<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 037 · Move and show whole folders

Press **Shift+F3** to open [Layers](PHASE-031.md). Click the eye on a [folder](PHASE-036.md) to hide or show all its artwork together. Click the folder name or chevron to fold the list. Those two controls work independently.

## Compare two versions of a drawing

1. Place an illustration's highlights, shading and base in one folder. Switch off a highlight layer you want to leave out.
2. Click the folder eye. The folder disappears from the drawing and exports. Its header stays in the list. You can also select a member or its mask and choose **Folders → Hide folder**.
3. Click the same eye or use **Folders → Show folder**. The highlight stays off. Each mask keeps its previous mode and bypass setting.

A member's eye shows its own setting. Dimmed names indicate hidden layers. You can change the individual eye while the folder is hidden. To draw on that layer or its mask, show the folder first. A layer that joins a hidden folder inherits that folder's visibility. A layer that leaves it uses its own eye again. Dissolving a hidden folder can reveal artwork.

## Move a folder

Choose a member or its mask and open **Folders → Raise folder** or **Lower folder**. With the active folder collapsed, the two order buttons also read **Folder ↑** and **Folder ↓** (**F ↑** and **F ↓** in short windows). Expanded rows and search results use the usual single-layer controls.

Each step swaps the folder with one adjacent layer and its mask, or with the entire neighboring folder. The order within both blocks stays intact. A move is unavailable at the end of the stack, when either block contains a locked row, or if any [clipped layer](PHASE-034.md) would change its base. Include the base and its clipped layers in one folder to move them together. **Ctrl+Z** reverses the whole step. **Ctrl+Y** restores it.

## Save and recover

Press **Ctrl+S** to save. A drawing with any hidden folder uses **format 16** and needs Phase 037 or later. Show all the folders and save a separate copy for Phase 036. That copy uses format 15 while folders remain. Check the visible artwork before exporting it. Draft recovery keeps the stack order, folder eyes, individual eyes and active layer.

## Use a Live assistant

Read `studio_layers` for the revision and the layer IDs. Each row reports its own eye in `visible`, inherited folder state in `folderHidden` and the combination in `effectiveVisible`. An enabled eye alone does not guarantee visible pixels. Clipping, masks, opacity and object visibility still apply.

Send `studio_layer` an artwork member's ID. For example, hide its folder at revision 52, then show it using the revision from the successful reply.

```json
{"revision":52,"layer":4,"action":"hide-folder"}
```

```json
{"revision":53,"layer":4,"action":"show-folder"}
```

Use `lower-folder` and `raise-folder` to change order. Each accepted change saves immediately. Repeating the current eye state leaves the revision unchanged. Studio lets the artist toggle visibility on locked rows. Live rejects these four actions on a folder containing a locked row. See [Live commands](LIVE.md).

## Verification and limits

The focused check moves a clipped layer, its base and their two masks across another folder. It verifies a single Undo step, preserved clipping, transparent pixels when hidden and restored individual settings. The local Amber Orbit check replayed 125 saved edits to reconstruct 110 objects. Both hide and lower changed the full-size PNG preview. Their inverse actions restored the original preview and drawing bytes exactly, including a separate hide and show check with one member already hidden.

The controls move one neighboring block per step. A separate clipped stack can prevent a move if swapping one row would redirect clipping. Revisit movement across a complete clipping stack when adding drag-and-drop ordering.
