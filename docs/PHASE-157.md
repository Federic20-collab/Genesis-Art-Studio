<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 157 · Allocate Undo storage as a drawing changes

**File → Drawing capacity…** now shows the space used by Undo and Redo. Studio keeps up to **128 steps within 6 MiB** of retained history. Each large edit uses space according to the paths, anchors and layers that change. The editor still holds **1,024 objects**, 64 layers and 16 anchors per closed path.

## What to expect

- The capacity dialog reports retained history in KiB, rounded up. Undo and Redo share the same space. Stepping backward keeps the Redo branch in memory.
- A successful new edit after Undo releases the abandoned branch. If another edit would exceed the byte or step limit, Studio drops the oldest complete changes first. Opening a document clears its predecessor's history.
- Simple edits have room in the fixed set of 128 records. Changes to several paths or the layer table request additional space when needed. A complex drawing can retain fewer whole-scene changes than one made of short curves. Save a separate version before a major replacement.
- If Studio cannot allocate space for a reversible edit, it keeps the previous drawing. A pending Live correction can be retried after freeing memory. A failed disk write preserves the previous history. If a separate program has changed the file, check both versions before reopening.

## How to inspect it

A [read-only assistant](PHASE-009.md) can call `studio_capacity` with `{"historyMemory":true}`. The returned `historyMemory` object gives `usedBytes` and `budgetBytes`. The raw [Live command](LIVE.md) is `capacity history`. The original `capacity` response and the no-argument assistant result keep their existing fields.

The reported amount includes the fixed history structure and retained group payloads. Allocator overhead, a pending edit, scratch documents and renderer buffers are separate. A temporary allocation can coexist with the old history while a save is pending. The 6 MiB limit applies to retained history.

## Measurements

The [capacity profile](../tests/scale_profile.d) compares equal scenes before filling the larger test host. The same 1,024-object drawing contains open curves and filled four-anchor shapes on eight layers. Each batch changes the indicated number of path records with all objects selected.

| Windows x64 measurement | Phase 156 | Phase 157 |
|---|---:|---:|
| Fixed Editor storage, bytes | 10,107,200 | 2,960,704 |
| Fixed History storage inside Editor, bytes | 7,317,544 | 171,048 |
| Fixed Live session storage, bytes | 2,666,792 | 1,334,304 |
| Retained one-path changes | 128 | 128 |
| Retained 64-path changes | 64 | 128 |
| Retained whole-scene changes | 4 | 9 |

Each full change in this sample required 641,068 additional bytes. Nine changes plus the fixed history used 5,940,660 bytes. The next one retires the oldest change. The 2,048-object experiment kept four full changes under the same budget. Neither count is a general guarantee.

The smaller fixed footprint helps even before the first change. History grows as edits accumulate. Packing every path costs CPU time. In a local profile the 1,024-path whole-scene commit took about 0.36 ms versus 0.13 ms in [Phase 156](PHASE-156.md). These times measure the editor operation, excluding redraw, file saving and client latency.

## Implementation and checks

[History](../source/studio/history.d) stores the opposite version of each changed drawing position. A variable-sized record has room for the larger contour on either side. It also preserves construction data beyond the current node count. A change to layers reserves reversible rows and keeps the previous page and active layer. Undo and Redo exchange records in place without requesting memory.

[Live](../source/studio/live.d) acquires a temporary document for operations that need one and releases it on return, including error paths. A pending correction keeps its own document across requests. The working editor arrays remain fixed. This revision changes neither the saved project format nor the public drawing limit.

Run `dmd.exe -m64 -i=tools -run check.d` from the repository. The [history tests](../tests/history_tests.d) deny a group allocation during a drag and after Undo, simulate a failed save, and exchange layer stacks and 16-anchor contours repeatedly. The [Live tests](../tests/live_tests.d) deny temporary and history storage, retry a grid edit and retry an external reload. They verify the baseline, revision, paths and retained actions. The [assistant tests](../tests/mcp_tests.d) include a blocked file replacement and the optional memory report.

A writable Live client can receive `scratch-memory` or `history-memory` before a save. Free memory and read the revision again. The file watcher reports an unavailable drawing until a failed reload can be resolved.

## Next check

Test more detailed contours and larger gradients on independent examples. Recheck older drawings, the file-size boundary and Undo depth before changing an editing limit. [Phase 158](PHASE-158.md) records what happened at the 17th anchor and ninth stop.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
