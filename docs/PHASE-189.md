<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 189 · Review, accept or discard

Use `studio_review_edit` to retrieve a pending preview again. Compare the ID and the two images. Send `studio_resolve_edit` with the same revision, proposal ID and `accept` or `discard`. Only an accepted edit saves the drawing. A discarded one leaves the drawing and undo history intact.

## Check the result

A moved rectangle in the bridge test adds 30 × 60 pixels of coverage. The accepted crop must match the second PNG exactly. The fixture verifies Undo and Redo against the disk images. A stale ID, a changed source or a failed write cannot commit the proposed drawing.

[Previous](PHASE-188.md) · [Next](PHASE-190.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
