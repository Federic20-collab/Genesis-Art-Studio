<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 243 · Compare sparse and dense picking

The production test compares 256 picks on a regular 2,048-path grid with a temporary 16 × 16 spatial index. The index is built once. Each cell has a set of candidate IDs which are checked in drawing order. The regular editor also checks overlapping hollow outlines.

The temporary index omits scene edits, masks and clipping. The editor retains its complete picking rules. Revisit indexing with invalidation and overlap tests before relying on its timing.

[Previous](PHASE-242.md) · [Next](PHASE-244.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
