<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 234 · Store linked colors and materials

Each view has a palette keyed by six RGB digits. The primary pigment is the source color for editable lighting, the active fill on a solid shape or the line color on an open path. The record includes the material, angle and lighting link.

A shared preview rebuilds eligible editable lighting from its recipe while retaining the light angle, link and surface settings. Independent gradients and mask paint stay local. Select a feature and color together to avoid changing unrelated uses of the same pigment.

[Previous](PHASE-233.md) · [Next](PHASE-235.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
