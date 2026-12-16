<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 118 · Larger drawings and faster object matching

Keep up to twice as many objects in one drawing and compare versions or restore large selections with fewer searches.

## Drawing limits

A drawing now holds **1,024 objects across all layers**. Each shape takes one slot. Every curve produced by the Pencil, a mirrored stroke, a radial stroke or an eraser cut also takes a slot. If a gesture would exceed capacity, the editor rejects the whole gesture. Hidden artwork still counts.

The maximum page edge remains 3,200 pixels. Drawings still have up to 16 layers and closed paths have up to 16 nodes. Undo keeps up to 128 edits in a pool of 4,096 changed object positions. Edits that affect the whole drawing consume more of that pool.

Studio reads formats 1–18 and continues to save the earliest suitable format. The file limit rises from 4 to 8 MiB. Keep an earlier copy if you need to open a drawing in 0.117.0. That version rejects more than 512 objects, a coat number above 512 or a file larger than 4 MiB. A high coat number can remain on a small drawing.

## Where the time went

Studio used to scan the other drawing for each matching object ID. Comparison, path restoration, multi-selection, copy tracking and Live updates now build a temporary lookup table for one drawing order. The file reader also checks for duplicate IDs as it goes. The lookup is discarded at the end of the operation.

The [assistant bridge](LIVE.md) can read all object IDs in one request. On a nonempty drawing, creating a path takes three Live requests for status, IDs and the saved edit. If an earlier editor rejects the ID read at the same revision, the bridge reads individual objects as before. A stale revision stops the edit. Unfiltered object pages fetch only the requested rows between two revision checks. Text searches still visit every row.

## Windows measurements

The [capacity test](../tests/capacity_tests.d) measured the following times in microseconds per operation on the same Windows x64 computer on 16 December 2026. Each run used one warm-up batch and the median of five timed batches of 100 operations. The synthetic drawing used widely spaced ten-digit IDs, all paths selected and one changed handle. Both builds used optimized DMD code.

| Operation | 0.117.0 at 512 | 0.118.0 at 512 | 0.118.0 at 1,024 |
| --- | ---: | ---: | ---: |
| Compare versions | 77.08 | 23.97 | 50.98 |
| Restore a selection by ID | 81.67 | 5.46 | 12.50 |
| Locate the area changed by Live | 91.50 | 41.13 | 86.43 |

These measurements exclude rendering, disk access, pipe latency and pen input. Results vary with machine load. The checks require correct results and print timings for comparison.

## Capacity checks

- Save and reopen 1,024 shapes, resize all of them through one Live request, reopen the result and undo the edit. Both a request and a reply containing 1,024 ten-digit IDs exceed the previous 8,192-byte line limit. The current limit is 32,768 bytes including LF.
- Round-trip 1,024 closed paths with 16 nodes and eight gradient stops. Exercise sparse IDs, duplicate rejection, version comparison, grouping, mirror copies and history.
- Fill all slots with 16 symmetry sectors and verify that one extra piece cancels the stroke. Check that the bridge forwards 1,024 IDs and rejects 1,025 before sending an edit.

## Next check

The larger fixed buffers increase the size of the Windows executable and reserve more memory for a drawing. Measure frame times and memory use with dense gradients, masks and a physical pen before raising capacity again. Revisit the buffers or rendering if startup, panning or drawing becomes slow. [Phase 119](PHASE-119.md) reduces storage for the editor and unused rendering panes. Physical pen measurements remain open.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
