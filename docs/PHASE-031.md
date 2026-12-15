<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 031 · Layers

## Draw a foreground over a background

1. Open a drawing. Press **Shift+F3** or open **Objects** with **F3** and choose **Layers**. The first row is closest to you. Each row shows the number of objects on that layer.
2. Select **Layer 1**. Press **F2**, type **Background** and press **Enter**. Use its lock to protect the existing artwork.
3. Click **+ New**. The new layer appears above the others and becomes active. Name it **Foreground**.
4. Choose **Pencil** with **N** and draw across the background. Click the eye beside **Foreground** to compare the drawing with and without your stroke. Click again to show it.
5. Press **Ctrl+S** to save. **Ctrl+Z** and **Ctrl+Y** undo and redo layer changes, including changes to empty layers.

## Organize existing artwork

Select objects on the canvas or in the **Objects** tab. Switch to **Layers**, click the destination row and choose **Move selection here**. The objects retain their IDs, names, paint, groups and relative drawing order. A group can span several layers.

| Control | Effect |
| --- | --- |
| Click a row or use **Page Up** and **Page Down** in the list | Choose the active layer for new work. Choosing a row alone leaves the drawing unchanged. |
| **Folders** | [Organize adjacent layers](PHASE-036.md). Collapse a folder to shorten the list. Use the [folder eye and order controls](PHASE-037.md) to change visibility or stacking. |
| **+ New** or **+** | Add an empty layer on top. A drawing can have up to 16 layers and 512 objects in total. |
| [**Duplicate**](PHASE-039.md), **Copy** or **Ctrl+Shift+D** | Copy the active layer and its attachments. With the folder collapsed, copy the folder. |
| **Rename…** or **F2** | Give the active layer a unique name of up to 48 UTF-16 code units. Avoid double quotes, control characters and spaces at either end. |
| Eye | Hide or show the layer. Hidden artwork is omitted from the canvas, color samples, previews and exports. |
| Lock | Protect the layer from editing. You can still change its visibility. Click the lock again in Studio to unlock. |
| **[Drag and drop](PHASE-038.md)** | Clear search, then drag a layer name or folder header. Release at the mint line. Masks follow their artwork. |
| **Raise** or **Lower** | Move the active layer one place. When its folder is collapsed, the folder arrows move the entire folder. Ordinary object ordering stays within a layer. |
| **Delete empty** | Remove an empty, unlocked layer. Leave at least one layer in the drawing. |

Choose a visible, unlocked layer to draw or receive a selection. New strokes and shapes go in front of existing artwork on that layer and behind any higher layers. Object duplicates made with **Ctrl+D** and [Mirror Copy](PHASE-021.md) stay on their source layers. Hiding or locking a layer preserves each object's individual visibility and lock settings. Showing the layer again keeps individually hidden objects hidden.

## Save and reopen

Keep the editable **.genart** file. Studio saves the stack, including empty layers. On reopening, Studio selects the highest visible unlocked layer. If every layer is protected or hidden, choose one and make it editable before drawing.

Older drawings open on **Layer 1**. With the default layer unchanged, Studio keeps using the earliest compatible drawing format. A custom stack without folders, masks or clipping, with all layers at full opacity and Normal blending, uses **format 10**. Use Phase 031 or later to open it. [Layer opacity](PHASE-032.md) below 100% requires Phase 032 or later. [Multiply and Screen](PHASE-033.md) require Phase 033 or later. [Clip below](PHASE-034.md) requires Phase 034 or later. [Editable layer masks](PHASE-035.md) require Phase 035 or later. [Layer folders](PHASE-036.md) require Phase 036 or later. Saving a hidden folder requires Phase 037 or later. Keep a separate copy for older versions. PNG and SVG exports show the visible result without Studio's layer controls.

## Direct an assistant

With [Live](LIVE.md) enabled on a saved working copy, ask the assistant to use `studio_layers` first. The list runs from back to front and includes the current revision and next free layer ID. Layer names are artwork data. Use the ID for edits.

> Create a layer called Mist above the mountain shapes. Draw a pale blue stroke on Mist. Leave the existing artwork and my active layer alone.

For a new top layer, call `studio_layer` with `action` set to `add`, `layer` set to the returned `nextId`, a unique `name` and the current `revision`. Use the saved revision in the next call. Pass the layer ID to `studio_create_curve`, `studio_create_shape`, `studio_pencil` or `studio_brush_stroke`. Without a target, new assistant artwork goes on the highest visible unlocked layer. Replacing an object preserves its layer.

The following [native requests](LIVE.md) illustrate a drawing at revision 40 with layer ID 2 available. In a real session read each reply and use its returned revision before continuing.

```text
layers
40 layer 2 add "Mist"
41 on 2 pencil 20 even #ACDDEF 65 smooth 2 300 480 1250 460
42 layer 2 hide
43 layer 2 show
```

Each accepted change is saved immediately and can be undone in Studio. Stop and inspect again on a stale revision, a pause, a lock or a conflict. Only the artist can unlock a layer.

## Verification

The [offline checks](TOOLCHAIN.md) cover layer ordering, drawing below another layer, independent object state, Undo and Redo, recovery of unfinished paths, invalid files, hidden artwork in exports and the assistant bridge. The Live fixture reopens the saved drawing after each request.
