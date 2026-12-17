<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 230 · Define a reusable character

The [source build](TOOLCHAIN.md) includes `studio-sheet.exe`, an offline D companion to the editor. Put four drawings in one folder using the names `Front`, `Side`, `Back` and `ThreeQuarter`. For each name supply a `.genart` drawing, a matching `.gasguides` layout containing a pose and an optional `.gaslook` expression.

```powershell
.\build\studio-sheet.exe capture "Courier" .\Work .\Version1
.\build\studio-sheet.exe verify .\Version1
```

Open the new folder. Each view retains the native files and has a transparent 512 × 768 preview. Character.json indexes them. Keep this folder together as a reference and edit separate working files.

[Previous](PHASE-229.md) · [Next](PHASE-231.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
