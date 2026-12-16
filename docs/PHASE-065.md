<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 065 · Copy between views through Live

Use **studio_copy_view** to perform the [Shift+A operation](PHASE-064.md) for a set of explicit object IDs. The editor saves the new objects together. It leaves the original paths in place.

## Choosing the views

Read the intended objects, then call `studio_guides`. Use the number of entries in `columns` and two different names from their `view` fields. Valid names are `front`, `side`, `back` and `three-quarter` when available. The source paths must fit in the stated view.

If revision 42 has three views and IDs 17 and 21 are both in Side, the following arguments copy them to Back.

```json
{"revision":42,"ids":[17,21],"columns":3,"from":"side","to":"back"}
```

The equivalent [Live request](LIVE.md) is `42 copy-view 2 17 21 3 side back`. Use current values from the actual drawing.

## Editing the copies

On success, read the new `revision` and the `copies` array. Each entry gives the original `source` and its new `id`. Match by source ID because the array follows drawing order, even when the request lists IDs in a different order. Inspect the new ID before editing it. The artist’s existing selection stays on the originals.

A changed column count returns `guide-changed`. A source outside the stated view returns `wrong-view`. Check the layout and paths before proceeding. A locked or hidden object, repeated ID, insufficient room or stale revision prevents the entire copy. After a lost reply, inspect the drawing for the new objects before doing anything else.

## Windows verification

On 16 December 2026 the compiled bridge and Windows candidate used an isolated copy of Lagoon Prism. A four-column request against a three-column sheet was rejected. Supplying IDs 70 and 69 for Side to Back returned 69 → 138 and 70 → 139 in drawing order. The first anchor of 69 moved from X 676.86 to X 1210.19333… on its copy at the same Y 433.39. Studio showed 139 objects and one Live edit. The old revision could not create another copy. **Ctrl+Z** restored 137 objects. **Ctrl+S** restored the original SHA-256 digest.

## Next check

Turning to shading, a highlight or shadow often needs the same gradient in a different direction. Check whether an artist can reverse a multi-stop gradient and its opacity profile in one Undo while preserving its handles, then give the assistant the same operation. The existing single-shape Swap control is extended to multiple shapes and assistants in [Phase 066](PHASE-066.md).

[Assistant guide](PHASE-009.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
