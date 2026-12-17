<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 236 · Compare four views

Compare each working view with its own baseline and compare side, back and three-quarter proportions to the current front.

```powershell
.\build\studio-sheet.exe compare .\Version1 .\Work
```

Check changed, added and removed IDs, missing and new feature names, pose and expression changes, and moved joints. Under `versusFront` check unmatched features and differences in normalized proportions. A deliberate side silhouette will differ from the front. The artist decides which differences belong.

[Previous](PHASE-235.md) · [Next](PHASE-237.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
