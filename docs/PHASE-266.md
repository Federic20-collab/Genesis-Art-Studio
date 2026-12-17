<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 266 · Test pen input and display transitions

The pen check sends contact history from a simulated display left of the primary screen. It cycles through 100%, 125%, 150%, 175%, 200%, 250% and back to 100%. The start, end, peak pressure and last contact must agree after each scale change. It also checks Undo.

On hardware, move the window between monitors, lift the pen, restart a line and look for jumps or false pressure. Record the device, driver, scale and stylus settings with any failure. A synthetic packet cannot measure physical input latency.

[Previous](PHASE-265.md) · [Next](PHASE-267.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
