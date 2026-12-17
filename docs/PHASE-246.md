<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 246 · Exercise full-scene edits and history

Undo and Redo share up to 128 edits and 12 MiB. Whole-page changes can evict older edits earlier than a single-path nudge. Inspect history use in Drawing capacity or request `historyMemory` with `studio_capacity`.

The profile cycles one path, 64 paths and every path on the page. It walks the retained history in both directions and checks all geometry, selections and the memory budget. Use named versions for durable checkpoints.

[Previous](PHASE-245.md) · [Next](PHASE-247.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
