<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 145 · Repeat objects through Live

Request a grid or a circular arrangement from an assistant and receive each new ID paired with the original.

## Make a grid or ring

Call `studio_repeat_grid` with example arguments `{"revision":42,"ids":[12,15],"columns":3,"rows":2,"step":[100,75]}`. The [Live command](LIVE.md) is `42 repeat-grid 2 12 15 3 2 100 75`. Each repeated direction needs a nonzero step. The two originals occupy the first cell, giving ten new paths.

For six positions around a center, call `studio_repeat_ring` with `{"revision":42,"ids":[12],"count":6,"center":[800,500]}` or send `42 repeat-ring 1 12 6 800 500`. The center uses absolute drawing coordinates. Both examples assume the current revision is 42.

## Results

A successful reply lists **copies** in row order or clockwise order. Within each position the pairs follow the drawing stack from back to front. The raw format is `ok REV copies N SOURCE ID … saved`. The editor checks all destinations before saving. `repeat-full` means the set would exceed capacity. `repeat-outside` means at least one path could not be placed.

[Live tests](../tests/live_tests.d) cover 1,023 new paths and a stale revision. [Bridge tests](../tests/mcp_tests.d) check the returned shapes and failure behavior.

## Next check

An artist can position repeated details more precisely with a direct measurement of selection bounds. Expose dimensions and coordinates independently of zoom and line thickness. [Phase 146](PHASE-146.md) adds direct measurements and absolute placement.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
