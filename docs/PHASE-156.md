<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 156 · Measure the cost of 2,048 objects

Studio 0.156.0 still accepts **1,024 objects**. A separate test program saved and reopened 2,048 paths. Doubling the fixed arrays increased memory use even on an unchanged drawing. Keep the existing limit while testing more compact storage and history.

## What changed

Run `dmd.exe -m64 -i=tools -run check.d` from the repository with [DMD installed](TOOLCHAIN.md). The [capacity profile](../tests/scale_profile.d) runs in a fresh directory without connecting to an artist's window. The standard checks print three lines beginning with `Profile limit=` and one rollback result. The test data is disposable.

Each drawing has eight layers. Half the paths are open curves and half are four-anchor filled shapes. The extra 1,024 objects fill the gaps between the first ones. A second page uses the same construction at 4,200 × 8,000 pixels. The two editor layouts are compiled independently. Only the larger test host receives `CapacityProfile2048`.

## Fixed storage and Undo

| Measurement | 1,024 limit, 1,024 used | 2,048 limit, 1,024 used | 2,048 limit, 2,048 used |
|---|---:|---:|---:|
| Editor including history, bytes | 10,107,200 | 18,358,592 | 18,358,592 |
| History alone, bytes | 7,317,544 | 12,888,104 | 12,888,104 |
| Live session, bytes | 2,666,792 | 5,305,640 | 5,305,640 |
| Selection, bytes | 1,032 | 2,056 | 2,056 |
| One document, bytes | 1,332,504 | 2,651,416 | 2,651,416 |
| Compact snapshot, bytes | 632,496 | 632,496 | 1,263,280 |
| Undo steps after one-path edits | 128 | 128 | 128 |
| Undo steps after 64-path edits | 64 | 128 | 128 |
| Undo steps after whole-scene edits | 4 | 8 | 4 |

The byte counts measure individual D structures on Windows x64. Some structures include others. Adding these rows would double-count memory. They exclude the rest of the process, renderer surfaces and allocated file buffers.

The snapshot experiment keeps the active layers and paths plus the anchors actually used. Packing the 2,048-object scene took about 48% of one fixed document's storage. The test restores all active data and checks equivalence, including contours filled to the 16-anchor limit. These layout-dependent bytes stay in memory. Editing, growing and shrinking a packed structure remain open questions.

The history ring allows 128 steps and four times the object capacity in changed path records. The test alternates two versions, saturates the ring and walks back and forward through all retained edits. For example, 4,096 slots hold 64 changes affecting 64 paths each. Replacing a complete drawing repeatedly leaves only four steps at full capacity.

## Reading the timings

The profile uses a high-resolution Windows counter. Each value with suffix `_us` is the median time per operation in microseconds across three batches after a warm-up. These measurements vary with the hardware, storage and other activity. Correctness determines whether the test passes.

- `pack` and `unpack` measure the compact snapshot in a preallocated buffer. `select` selects all objects. `batch1`, `batch64` and `batchAll` submit complete candidate scenes with different numbers of changed records. They include the cost of comparing paths and restoring the selection.
- `page` and `zoom` measure software redraws in a 960 × 688 viewport with alternating camera positions. Each mode first checks the optimized image byte for byte against a full draw. `skipped` counts paths culled at 6× zoom. A software frame time cannot predict interactive brush latency.
- `save` includes serialization, validation and file replacement. `open` reads and parses the saved file. Storage flush time varies substantially.
- `review` and `tallReview` stage and discard a [guarded correction](PHASE-155.md) on 1,600 × 1,000 and 4,200 × 8,000 pages. The one-pixel move uses a 40 × 40 document crop at 200%. Both runs include the native full-page pixel check, file checks and paired PNGs. They exclude client transport and model time.

In one local run with 2,048 paths, page redraw took 2.67 ms and zoomed redraw took 0.97 ms. Guarded review took 32.66 ms on the small page and 295.57 ms on the tall page. The larger area made a considerable difference even though the review crop stayed the same.

## Compatibility and rollback

Both readers load the 137-object version 6 Lagoon Prism drawing. The larger reader verifies the smaller host's saved file and reopens its own full drawing. The 1,024-object reader rejects the 2,048-object file both directly and through the Live watcher. The smaller approved file, in-memory scene, layers, revision and empty history survive.

The ordinary 2,048-path file measured 770,434 bytes. An additional serialization check used 16 fractional anchors on every path and measured 4,774,162 bytes. The parser accepted a valid document padded with whitespace to exactly 8 MiB and rejected one more byte. This sample leaves room for more data, but arbitrary gradients, names and future path formats can change the result.

The experiment covers these fixtures only. Larger files cannot be opened in the current editor. Keep separate compatible copies when testing future formats.

## Next check

Test storage allocated on demand and a fixed memory budget for history. Verify mixed edits, rollback after allocation failure and old-file behavior before enabling larger drawings. [Phase 157](PHASE-157.md) moves compound edits to on-demand storage under a shared byte budget.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
