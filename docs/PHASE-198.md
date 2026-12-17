<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 198 · Target one stroke with Live

Inspect the open curve using `studio_get` and read its `dynamics` and `pressure` fields. On a writable connection, use `studio_dynamics` with the current revision, object ID and the settings to change. Omitted fields stay as they were. Use `reset` alone with the ID and revision to clear the controls.

## Check the result

Read the result back. Changing only the seed must retain previous entry taper, pressure and nodes. Repeated or unordered stops are invalid. The bridge exposes slot names and profiles through `studio_brushes` without granting library write access.

[Previous](PHASE-197.md) · [Next](PHASE-199.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
