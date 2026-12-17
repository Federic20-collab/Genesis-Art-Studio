<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 220 · Read a whole drawing at one revision

Ask your local assistant to call `studio_status`, then `studio_scene` with that revision and `action` set to `inspect`. Read the page size, object and lock counts, active materials, guide count and rendered coverage. Enabled paths can still sit behind other artwork.

Use `capture` to keep a reference and retain its number. Use `compare` with that number and the current revision on the same drawing. Four references fit in one running bridge. A fifth replaces the oldest. Restarting the process clears them all. For a permanent reference save a separate native copy.

[Previous](PHASE-219.md) · [Next](PHASE-221.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
