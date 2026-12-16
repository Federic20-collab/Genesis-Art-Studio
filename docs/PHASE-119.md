<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 119 · Rendering storage for the active drawing

Keep room for 1,024 objects while reducing the size of the editor and avoiding large buffers in unused views.

## What changes for artists

Opening a small drawing requires fewer rendering buffers. Inactive panes keep no path or color snapshot rows. Normal editing, comparison, sampling, Undo and exports use the same commands and drawing formats as before. No preferences need changing.

## Memory lifetime

The old binary contained arrays for every object in the main view, reference pane and Navigator. The compiler also emitted initial values for the enclosing types. [InkCache](../source/studio/ink.d) now starts empty and allocates 16 rows on first use. When the scene outgrows its storage, the number of rows doubles up to 1,024. Existing geometry and brushes transfer with the rows. A failed allocation leaves the old rows owned by the original cache.

[BlendCanvas](../source/studio/platform/png.d) keeps a snapshot only while needed. Changing a color or panning reuses the storage. The next ordinary unblended frame frees the snapshot. Deleting a path releases its cached graphics resources on the next draw. A smaller nonempty drawing can retain the previous row capacity until the cache is emptied or discarded.

## Verification

The [workspace test](../tests/workspace_tests.d) draws 1, 16, 17, 65 and 1,024 objects on a Windows imaging surface. It samples colors after growth and switches a full page to grayscale. It then returns to one object, checks that the removed object leaves white paper, empties the drawing and repopulates it. It verifies storage release on discard. The existing drawing and export tests cover gradients, masks, comparisons and reference artwork.

## Next check

Measure redraws while zoomed into a dense page. A smaller executable helps storage and loading, but repeated work on paths outside the visible area can still slow panning. Check pixels at the clip boundary before skipping any path. [Phase 120](PHASE-120.md) measures software redraws on a dense page and skips distant ink in each pane.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
