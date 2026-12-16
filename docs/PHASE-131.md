<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 131 · Preserve pen pressure at lift

Use the contact samples that arrive with a pen lift to finish the Pencil stroke.

## What changes

Draw a pressure-sensitive line with **Pencil** (**N**). A driver can deliver several points together with the lift event. Studio now includes those contacts before fitting the last part of the stroke. The first entry in the history is the current event and is handled only once. The existing limit of 128 packets per batch remains.

[Pressure tests](../tests/pressure_tests.d) cover the contact order, a missing pressure reading and release after a 25% contact. This check uses synthetic input. A physical tablet is still needed to measure end-to-end latency and the history supplied by a particular driver.

## Next check

Check the precision of F1 and anchor menu placement at fractional display scales. Converting a point back to a device pixel by truncation can shift a popup by one pixel. [Phase 132](PHASE-132.md) rounds popup coordinates and centers the view on the original drawing point.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
