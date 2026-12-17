<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 248 · Validate dense 8K output

The offscreen production check builds 2,048 outlined shapes on 128 layers. It saves and reopens the editable drawing at 8,192 × 8,192, exports a full transparent PNG and checks all 2,048 center colors and a transparent corner.

The timings and sampled peak memory are local observations. Large masks and overlapping effects may require more work. Export a small region to inspect fine lines before creating the final image.

[Previous](PHASE-247.md) · [Next](PHASE-249.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
