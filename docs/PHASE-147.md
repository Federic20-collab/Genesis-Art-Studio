<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 147 · Measure and position artwork through Live

Read combined path bounds without write access. Move the entire set to an exact drawing coordinate on a writable connection.

## Inspect before moving

Ask `studio_measure` for `{"ids":[15,19]}`. Read the returned `upperLeft`, `lowerRight`, `center`, `width`, `height` and `revision`. Only visible editable paths outside mask rows are eligible. The values describe the curves, excluding outline thickness.

On a writable connection, use `studio_position` with `{"revision":42,"ids":[15,19],"reference":"center","point":[800,500]}` to place the combined center. Use the actual revision returned by the measurement. Set `reference` to `upper-left` to align the left and top bounds instead. The paths move together.

The corresponding [Live commands](LIVE.md) are `bounds 2 15 19` and `42 position-set 2 15 19 center 800 500`. A stale revision or an off-page placement changes nothing. [Live](../tests/live_tests.d) and [MCP](../tests/mcp_tests.d) exercise the measurement and both reference points.

## Next check

A set is reusable in one window through the clipboard, but it does not yet have a dedicated editable file of its own. Save just the chosen paths without changing the open document or its recovery baseline. [Phase 148](PHASE-148.md) adds an editable single-layer drawing made from just the selected paths.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
