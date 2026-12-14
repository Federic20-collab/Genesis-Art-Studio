<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 006 · Finding and arranging objects

## Try it with Lagoon

1. Open a working copy. Choose **File → Find object** or **Ctrl+F**.
2. Type `IRIS dark`. Enter selects the first match, **Iris / dark shard**. Searching for `#55` selects the same object. Type `iris` to see the other parts of the iris.
3. Press **Shift+F** to inspect the curve and both control handles. Press **F** to fit the whole page.
4. Clear the query with the small cross inside the field or press Escape while typing. The cross next to the panel heading closes the panel. **F3** toggles it. On wide windows the toolbar also has an **Objects** button.
5. Scroll the list with the wheel or drag its scrollbar. Pick a row or press **Page Up** or **Page Down** to cycle through matches. Press **F2** to rename the selected object. Finish a path before changing selection.

All terms must occur in the name, in any order. The filter ignores case for ASCII letters and most Latin-1 letters. Other characters match literally. A word beginning with # matches an exact decimal object ID. The panel can show a subset while the canvas keeps the entire drawing visible. Selecting a row switches to Edit.

## Edit stacking order

The panel lists the frontmost object first. The up arrow moves the selection forward one place and the down arrow moves it back. Moves use the full stacking order even during a search. Use **Ctrl+]** or **Ctrl+[** on keyboards with dedicated bracket keys. Add Shift to move straight to the front or back. A local assistant can use [order](LIVE.md) with the final drawing index, which counts from the back.

**Duplicate** or **Ctrl+D** inserts a new object immediately above its source. Its name ends with its new ID. The copy moves 16 document pixels right and down where its anchors have room. A copy touching the bottom and right edges can overlap its source exactly.

Duplicating, renaming and reordering are edits. Undo and Redo work on each step. These manual changes put Live on hold until saved or resolved. Searching, selecting and framing leave the saved drawing untouched.

## Checks

The object test covers all 272 distinct moves in a 17-object document across external acceptance, undo and redo. It also checks the 512-object limit, ID filtering, search, partial wheel movements, bounds, Unicode names and duplicate placement. The Live test covers invalid positions, no-op requests, a saved move and undo protection. The version 1 file format and the original eye studies are unchanged.

In the Windows preview the 137-object study returned one match for `IRIS dark`. Frame brought both control handles into view at 1150% on the test window. Clearing the filter revealed the selected row. Dragging the scrollbar reached object #1. The title still showed the saved drawing.
