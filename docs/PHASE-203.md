<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 203 · Bounce and contact shadow

Use Bounce to mix reflected light into the shadow side. For contact, draw a separate filled shape under the object, turn off its outline and choose Contact. A radial fade centers on that shape. Shadow controls opacity, Split moves the dense edge and Feather softens it.

## Check the result

Move the patch underneath the point of contact. The center should darken and the perimeter should fade to transparent. The radius follows the shorter side of the bounds. Contact does not detect nearby objects or infer cast shadows.

[Previous](PHASE-202.md) · [Next](PHASE-204.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
