<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 244 · Cull work outside the viewport

Zoom into a detailed page. The renderer now skips distant outlined shapes as well as solid shapes and curves. It includes a conservative margin for sharp miter joins and retains each path’s position in the mask and paint stack.

The display test compares a full render with a cropped render of the same view. Close-up panning can avoid drawing most of the page. A full-page view may need every path.

[Previous](PHASE-243.md) · [Next](PHASE-245.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
