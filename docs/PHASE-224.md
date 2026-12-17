<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 224 · Locate and rank changes to protected paths

Capture with `"protect":[12,15]` to put changes to paths 12 and 15 first. Supply real IDs from the drawing. Compare after a change and read `protectedChanges`, the total finding count and each finding’s evidence. Each page contains up to 24 paths. Pass `nextOffset` as `offset` until empty.

The before and after regions contain the path control points and a stroke allowance in left, top, right, bottom order. Use them to choose a crop. A finding describes a change to the stored path. The path could be hidden or its appearance intentionally different.

[Previous](PHASE-223.md) · [Next](PHASE-225.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
