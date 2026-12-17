<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 239 · Version and roll back a character

The version number and parent digest connect successive character folders. Verify both folders before restoring. This writes a third version with the parent’s drawing, guides and optional expression files.

```powershell
.\build\studio-sheet.exe restore .\Version2 .\Version1 .\Version3
```

The two inputs stay intact. The verifier checks the source, layout, expression and preview hashes and recomputes measurements. A missing or altered parent must be recovered from a backup. A shared paint preview can include other working edits. Restoring its parent restores the entire parent version.

[Previous](PHASE-238.md) · [Next](PHASE-240.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
