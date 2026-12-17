<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 263 · Recover drafts after abrupt exit

After an interruption, try **File → Recover draft**. Studio keeps an unfinished Path in the draft. Finish or cancel the path before saving the recovered drawing. Save to a fresh filename and inspect that copy.

A [second process](../tests/endurance_tests.ps1) reads the unlocked draft from a dedicated folder and checks the name of the last edited path, both unfinished anchors and the protected sibling. It rotates to a new recovery slot on the next change and verifies that the committed paths match the flushed drawing byte for byte.

[Previous](PHASE-262.md) · [Next](PHASE-264.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
