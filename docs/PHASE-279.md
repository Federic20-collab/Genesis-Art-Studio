<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 279 · Rehearse release packaging locally

Use a fresh directory with only registered files. Run the offline source checks with the DMD version pinned in the [workflow](../.github/workflows/windows-release.yml). Copy only the editor and its checksum to a new directory. Remove the compiler from the process search path and test startup with fresh local settings.

The Live and MCP integration drivers run the full assertion sequences without the compiler optimization pass. This avoids lengthy optimization of test code under DMD 2.114.0. The editor, companions and performance profiles keep optimization enabled.

The local rehearsal stops before publication. The release workflow runs on a push to main or a manual dispatch. The editor remains unsigned. Verify each download against the checksum belonging to that build. Different compiler versions can produce different executable hashes.

[Previous](PHASE-278.md) · [Next](PHASE-280.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
