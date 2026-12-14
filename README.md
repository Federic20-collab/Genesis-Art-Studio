<!-- SPDX-License-Identifier: CC0-1.0 -->
# Genesis Art Studio

A local Windows drawing tool written in D. The goal is to create original anime art from a blank canvas. The current version supports mouse editing. A future readable document will let a collaborator edit the same named paths and preserve both sets of changes.

## Phase 003 · Color and closed shapes

Open **`build/Genesis Art Studio.exe`** on Windows x64. If the build folder is missing, run the check command below to recreate it.

1. Choose **Oval** (`O`) or **Box** (`R`) and drag on the white page. Hold Shift for a circle or square.
2. Select **Fill** in the bottom bar and click a swatch. Select **Stroke** to change the outline. **Custom…** opens the Windows RGB picker. Use **Outline**, **Fill** or **Both** at the top to control visibility.
3. Choose **Path** (`P`) to place your own points. Click for a corner or drag for a smooth point. After three or more points, click the first again or press Enter.
4. Choose **Edit** (`V`). Move square anchors or pull round handles to reshape the selection. Drag the fill or outline to move the whole shape. Escape clears the selection and Ctrl+Z undoes an edit.
5. For a tapered line, choose **Curve** (`B`), drag, then bend the line with the round handles. Press **C** to close the selected line with an editable return edge.
6. Scroll to zoom. Pan by dragging with the middle button, holding **Space** while dragging, or switching to **Pan**. Press **0** for Fit, **1** for actual size or **G** for a grid.

**Session only.** Closing the window discards the drawing. This prototype has no save or export command. The close prompt defaults to keeping a nonempty canvas open.

## Build and check

Run this command from the project folder. It works with the built-in Windows PowerShell. The execution policy applies only to this one process.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\check.ps1
```

In PowerShell 7 with local scripts enabled, use `.\check.ps1` directly.

The offline check verifies the file register, CC0 markers and hashes. It builds and runs the Windows probe, navigation tests, curve tests and shape tests, then builds the app and checks its dependencies. Launch the app separately. Close any running copy before rebuilding changed application code.

The generated `build/BUILD.json` records the app's hash, input hashes, tool versions and direct Windows imports. All generated files in `build/` stay out of version control.

- [Color and shape guide](docs/PHASE-003.md) covers the current tools, limits and test results.
- [Phase 002](docs/PHASE-002.md) describes the original curve tool and taper controls.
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
