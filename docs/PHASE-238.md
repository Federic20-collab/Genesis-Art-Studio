<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 238 · Keep local overrides and opt out

Append view names to skip them. This example leaves back and side views alone.

```powershell
.\build\studio-sheet.exe preview .\Version1 .\Work .\Trial Hair 473253 245773 Back Side
```

Local changes to paint, material or gradients, hidden and locked art, mask paths and local component overrides are preserved. Missing paths are reported. The command fails if nothing qualifies. A moved matching shape retains its geometry. Review the result if IDs have been reused.

[Previous](PHASE-237.md) · [Next](PHASE-239.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
