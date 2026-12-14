<!-- SPDX-License-Identifier: CC0-1.0 -->
# Genesis Art Studio

A local Windows drawing tool written in D. The goal is to create original anime art from a blank canvas. The current version supports mouse editing. A future readable document will let a collaborator edit the same named paths and preserve both sets of changes.

## Phase 002 · Editable Bézier strokes

Open **`build/Genesis Art Studio.exe`** on Windows x64. If the build folder is missing, run the check command below to recreate it.

1. In **Curve** mode, drag across the blank 1600 × 1000 px page. Release to place the two ends of a stroke.
2. Drag either round handle to bend the line. Move either square to reposition its endpoint. Drag the stroke itself to move the whole curve.
3. Adjust **Width** and **Taper**. Press **Escape** to see the line without its control points. Press **Ctrl+Z** to undo.
4. Scroll to zoom. Pan by dragging with the middle button, holding **Space** while dragging, or switching to **Pan**. Press **0** for Fit, **1** for actual size or **G** for a grid.

**Session only.** Closing the window discards the drawing. This prototype has no save or export command. The close prompt defaults to keeping a nonempty canvas open.

## Build and check

Run this command from the project folder. It works with the built-in Windows PowerShell. The execution policy applies only to this one process.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\check.ps1
```

In PowerShell 7 with local scripts enabled, use `.\check.ps1` directly.

The offline check verifies the file register, CC0 markers and hashes. It builds and runs the Windows probe, navigation tests and curve tests, then builds the app and checks its dependencies. Launch the app separately. Close any running copy before rebuilding changed application code.

The generated `build/BUILD.json` records the app's hash, input hashes, tool versions and direct Windows imports. All generated files in `build/` stay out of version control.

- [Curve guide and verification record](docs/PHASE-002.md) covers the current controls and test results.
- [Phase 001](docs/PHASE-001.md) documents the original navigation prototype.
- [Toolchain and test results](docs/TOOLCHAIN.md) lists the required local tools and explains the checks.
- [Architecture](docs/ARCHITECTURE.md) describes the drawing model and first milestones.
- [File register](PROVENANCE.json) records each file's creator, date, origin, inputs and license.

## CC0 dedication

The project owner applies [CC0 1.0 Universal](LICENSE) to all original project contributions, including source code, scripts, tests, documentation, data and artwork, to the extent of the rights they hold. The SPDX identifier is `CC0-1.0`. The same choice applies to future original work. No separate software license is used.

External tools, system libraries and third-party material keep their own terms. CC0 does not grant patent or trademark rights. See the [official legal code](https://creativecommons.org/publicdomain/zero/1.0/legalcode.en).

## Recording changes

1. Before creating a project file, enter its path, creation date, creator, source, inputs and license in `PROVENANCE.json`. Mark original text with the CC0 identifier. Before adding binary artwork, extend the current text checks to read its license from the register.
2. Keep editable originals and review the changes. Check the origin and terms of new inputs and preserve any applicable third-party notices.
3. After reviewing intentional edits, append `-UpdateHashes` to the check command, inspect the diff and rerun the original command. Commit the reviewed files and checksums together.

The checksum list omits itself. Git preserves each version of the list. Checksums detect changes against a baseline. They cannot establish authorship or clear rights.

Keep private correspondence outside this repository. The project is local. Publication requires a separate decision by the owner.
