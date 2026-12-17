<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 257 · Detect stale source and package data

Run `studio-sheet check-planes VERSION PACKAGE` before using a handoff. This checks the source definition, preview, plate dependencies, expected measurements and pixel hashes. The D checks reject a changed source, an altered camera angle and a damaged image. Hashes detect accidental changes. Use trusted local sources.

[Previous](PHASE-256.md) · [Next](PHASE-258.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
