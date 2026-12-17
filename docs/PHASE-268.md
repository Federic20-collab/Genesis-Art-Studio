<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 268 · Validate portable Windows startup

Copy the built editor by itself to a new directory. Use a temporary local settings directory and a search path containing only Windows and System32. Check that the editor becomes responsive and that the executable hash matches the original.

The isolated launch on the development machine is a local check. A separate Windows x64 machine with its own graphics driver and pen hardware remains a release check. The [build instructions](../README.md#build-and-check) cover DMD for people compiling from source.

[Previous](PHASE-267.md) · [Next](PHASE-269.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
