<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 245 · Measure cached and fresh rendering

The production test changes one visible fill after 32 pans. It checks that the current frame changes and compares that cached result byte for byte with a fresh full pass after releasing and recreating the rendering resources.

If a high-zoom artifact appears, save a native copy and record the precise zoom and affected layers. Compare the full view, the crop and a fresh opening. Resource recreation in a test does not simulate every driver failure.

[Previous](PHASE-244.md) · [Next](PHASE-246.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
