<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 276 · Triage and retest blocking workflows

Recheck the workflows that could lose work or give a misleading result. The release checks cover native round trips, interrupted saves, recovery slots, history, stale Live requests, rejected overwrites, clipped layers, full-resolution rendering, saved expressions and isolated corrections.

The first DMD 2.114.0 rehearsal found a stack overflow in the transform checks. With the identical object file, the 1 MiB default failed and a 2 MiB reserve passed. Native targets now reserve 8 MiB of address space with pages committed on demand. The build verifies the x64 header. This is separate from the drawing history budget.

When a check fails, keep the drawing and its earlier version. Record the reproduction, expected result and actual result before changing a limit. The current review also retains separate hardware and artistic acceptance checks.

[Previous](PHASE-275.md) · [Next](PHASE-277.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
