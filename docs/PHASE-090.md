<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 090 · Check an exported view pack

**Ctrl+Shift+P** creates a [2D pack](PHASE-086.md). **Ctrl+P** creates a [3D pack](PHASE-089.md). Each ZIP now includes `Origin.json`. Extract the files together and keep the original ZIP when you make changes.

## Check a file on Windows

For example, if you have two files named `Front.png`, open PowerShell in the extracted folder and compare the current image with the record.

```powershell
$origin = Get-Content -LiteralPath .\Origin.json -Raw | ConvertFrom-Json
$front = $origin.files | Where-Object { $_.file -ceq 'Front.png' }
(Get-Item -LiteralPath .\Front.png).Length -eq $front.bytes
(Get-FileHash -LiteralPath .\Front.png -Algorithm SHA256).Hash -eq $front.sha256
```

Two `True` results mean the size and fingerprint match. If either is false, check whether you edited or replaced the image. Extract the original ZIP to a fresh folder to recover a matching set.

## What the record includes

- `version` identifies the record format. `generator` and `generatorVersion` identify the Studio build.
- `kind` is `figure-views` or `reference-planes`. Each entry in `files` gives the basename, uncompressed byte count and lowercase SHA-256 of one exported file. The record itself is excluded.
- `artworkLicense` is `NOASSERTION`. Studio does not choose a license for your artwork. Supply your own terms separately when sharing.

Studio leaves local paths, account names, the clock and the editable drawing out of the record. These checks can detect a changed file when compared with an intact record. They cannot establish authorship or detect replacement of the entire pack and record together.

## Windows verification

On 16 December 2026 Windows verified five payloads in the 2D fixture and nine in the 3D fixture. A one-bit change to an in-memory copy of `Front.png` failed the checksum test despite its identical length. Two matching four-view exports produced identical ZIP bytes. A separate offline Blender 5.3.1 session rechecked the file lengths and hashes before importing nine planes and eighteen guide objects from three packages. All checks used local sample data. The save picker was not opened.

## Next check

At the largest page size, exporting several views may repeat work for artwork outside each column. Measure a four-view export on a 3200 × 3200 page. Use matching pixels and intact masks, clipped layers and shared edges as the acceptance test for a faster path. [Phase 091](PHASE-091.md) checks the largest page and keeps distant paths out of cropped renders.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
