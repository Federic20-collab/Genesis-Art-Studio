<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 098 · Combine variants into one expression

Press **Ctrl+Shift+M** or choose **Layers → Folders → Combine variants…**. Each drop-down represents a [variant folder](PHASE-096.md). Pick the layer to show in each folder you want to change. Leave the others at **Keep current**. Choose **Apply** to commit all changes together.

For example, choose **Blink** in an Eyes folder and **Smile** in a Mouth folder. Leave a Colors folder at **Keep current**. The first two folders show the selected versions. Colors retains its existing combination. **Ctrl+Z** restores the whole previous expression.

## Available folders

Studio lists folders with two or more independent bases, no locked layers or objects and complete clipping stacks. The list includes collapsed and hidden folders. Choosing a base shows its folder. Masks and clipped shading retain their individual switches.

The 16-layer drawing limit allows up to eight two-layer folders. Selecting nothing keeps **Apply** disabled. **Cancel** leaves the drawing alone. A repeated selection that already matches the drawing adds no Undo entry.

## One assistant edit

Read `studio_layers` and identify each base by its layer ID. In a writing session, call `studio_set_variants` with the current revision and one ID per included folder. For example, if the two bases have IDs 7 and 13 at revision 42, use

```json
{"revision":42,"layers":[7,13]}
```

The [Live](LIVE.md) equivalent is `42 variants 2 7 13`. A successful edit saves immediately. A duplicate folder, a missing ID, a mask, a clipped child, a locked folder or an outdated revision prevents the entire edit.

## Windows verification

On 16 December 2026 a hidden Windows dialog initialized eight drop-down lists, left Apply disabled until a choice was made, and excluded a folder with a locked row. Applying eight choices made one Undo entry. Separate editor tests restored a two-folder combination with Redo and left a third folder untouched. A locked second choice, duplicate folder, missing layer, clipped child or malformed request produced no partial change. The assistant used one request to save two choices, and the complete 49-tool suite passed against the D Live fixture. No visible dialog was opened.

## Next check

An expression can be assembled in one step but the choices must be entered again after switching to another combination. Test saving and recalling a named combination, with strict matching of the original folders and layers so an unrelated drawing cannot silently receive the wrong choices. [Phase 099](PHASE-099.md) adds named expression files and verifies every recorded choice before applying them together.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
