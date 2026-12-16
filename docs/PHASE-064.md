<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 064 · Copy a detail to another view

When features recur across a reference sheet, start with an editable copy. Each view can then have its own shape and shading.

1. Choose at least two columns with **Shift+F7** or open a [saved layout](PHASE-058.md).
2. Select one or more objects entirely within one view. Their paths determine which view contains the selection.
3. Press **Shift+A** or choose **File → Figure guides → Copy selection to view**. Pick a destination. The source appears disabled. **Esc** cancels.
4. The new objects are selected and the guides appear. If the destination is outside the window, use [Ctrl+1 to Ctrl+4](PHASE-060.md) to visit the view. Press **Ctrl+Z** once to undo the copy.

## What stays the same

Every path moves by the exact spacing between view centers. A detail a little left of center stays that far left at the same height. Its orientation, colors, gradient handles, stroke widths, layer assignments and order are preserved. Different layer masks can change the visible result at the new location.

The originals stay in place. Copies have new IDs. Members of a named group stay together in a fresh group. Editing those copies does not change the originals.

Control handles and thick strokes may reach beyond a divider. If the actual paths cross a divider, select a smaller set. All objects must be editable and there must be room for the entire copy within the 512-object limit.

## Windows verification

On 16 December 2026 the standalone candidate opened a working copy of Lagoon Prism with only Windows directories on PATH. With Light / inner drop selected in Side, **Shift+A** offered Front and Back and disabled Side. Choosing Back selected copy #138 at the same height and offset. The source stayed visible. One **Ctrl+Z** restored the original selection, the 137-object count and the Saved indicator.

## Next check

An assistant needs the same placement rules and the new IDs for immediate editing. Add one saved operation that verifies the source view and column count, preserves the originals and returns the correspondence between source and copy IDs. [Phase 065](PHASE-065.md) adds checked copying through Live and returns the new IDs.

[Align instead](PHASE-061.md) · [Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
