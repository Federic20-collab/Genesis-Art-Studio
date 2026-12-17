<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 227 · Review corrections against a reference

A writable assistant can pass the captured `reference` to `studio_propose_edit` or `studio_propose_limb`. The bridge rejects allowed IDs that were protected or absent in that reference. Keep allowed IDs small and check the native changed bounds. Compare the PNG pair and accept or discard the proposal explicitly.

Run a new whole-scene comparison after accepting. The reference check is optional and applies to the submitted IDs. It cannot prevent indirect overlap or constrain unrelated commands. Use read-only mode to prevent bridge edits altogether. Ordinary accepted edits keep saving immediately.

[Previous](PHASE-226.md) · [Next](PHASE-228.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
