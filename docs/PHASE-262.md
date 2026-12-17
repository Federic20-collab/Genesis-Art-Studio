<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 262 · Interrupt saving safely

Studio writes a sibling with the suffix `.writing` before replacing a native drawing. A new diagnostic explains what to do when a sibling already exists. Keep both files. If another save may be running, let it finish. Save the current drawing with a different name.

The controlled test exits after the sibling has been flushed and closed but before replacement. The parent compares the original hash before and after the interruption. The interruption hook is absent from the editor build.

[Previous](PHASE-261.md) · [Next](PHASE-263.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
