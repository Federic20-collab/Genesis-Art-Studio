<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 225 · Inspect overlaps and mask dependencies

A change in a mask, clipping base, opacity, blend mode or layer visibility can affect paths whose own geometry stayed fixed. Look at `layersChanged`, `maskFor`, `clipBase`, `layerEffects` and the composited difference.

Compare a [composite pixel](PHASE-153.md) with the isolated path and mask. Read all contributor pages. Inspect a second location across the edge if the first point is ambiguous. A contributor list at one point cannot establish continuity elsewhere.

[Previous](PHASE-224.md) · [Next](PHASE-226.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
