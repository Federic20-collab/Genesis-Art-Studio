<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 152 · Drawing capacity and faster Undo history

Use **File → Drawing capacity…** before adding another detail to a dense drawing. The report shows the space left for objects and layers, the current page size, closed paths at the anchor limit and how many Undo and Redo actions are available.

## Read the report

Open [Mira](../art/mira-001/Mira.genart) in Studio. The drawing uses **559 of 1,024 objects** and **16 of 64 layer rows**. This leaves 465 objects and 48 rows. Each mask uses a row. Hidden and locked paths and unused expression alternatives still occupy space.

A closed path can have up to 16 anchors. The report gives the largest anchor count, how many closed paths are full and the first such object in drawing order. For this example, press **Ctrl+F**, enter **#178** and press **Enter** to locate the sleeve. A full contour can still be reshaped. Adding another anchor requires room on that particular contour.

The page limit remains 8,192 pixels per edge. A free object slot is enough for one path. A brush stroke, copied group or symmetric drawing may need several slots. The report counts stored objects and completed history steps. It does not reserve space, estimate memory or include an unfinished stroke.

## Inspect through Live

Use the [read-only assistant tool](PHASE-009.md) `studio_capacity` with no arguments, or send `capacity` through [Live](LIVE.md). Use matching editor and bridge builds. The reply includes the revision and the maximum number of history steps (`historyLimit`). No edit, file save or selection change is needed.

On a newly opened copy of the example, `objects.free` is 465, `layers.free` is 48 and `closedPaths.firstAtLimit` is 178. The first ID is null in the assistant result if no path is full. The Live command uses zero for this case. Counts can change after another edit, so read them again if the revision changes.

## What changed in Undo

Studio retains up to 128 actions within a budget of 4,096 changed positions. A few edits that replace most of a drawing can use the budget before the action count reaches 128. A layer rename uses a step even when it changes no path. Editing after Undo discards the unused Redo branch. Opening a document starts a new history.

Previously, retiring the oldest step in a full history moved up to 127 records, each with layer and selection data. Studio now advances an index and reuses the released record. The file format and drawing limits are unchanged.

## Verification

- [History](../tests/history_tests.d) wraps the history with layer renames, branches after Undo and checks that a path edit cannot restore an old layer snapshot.
- [Capacity](../tests/capacity_tests.d) fills history on 1,024 objects, times seven batches of 160 one-pixel nudges after warm-up and verifies the original path data after Undo. This measures editor operations alone. Rendering, input and Live transfers are outside the timed loop.
- [Dialog](../tests/expression_tests.d), [Live](../tests/live_tests.d) and [bridge](../tests/mcp_tests.d) checks cover the report, mask accounting, invalid requests, paused sessions and read-only access.

## Next check

Test whether a scaled or trimmed preview can locate a visible point in drawing coordinates. Include overlapping and masked paths and verify that inspection leaves the revision untouched. [Phase 153](PHASE-153.md) maps an assistant preview back to editable artwork.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
