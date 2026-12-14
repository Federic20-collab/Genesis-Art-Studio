<!-- SPDX-License-Identifier: CC0-1.0 -->
# Genesis Art Studio

A local Windows drawing tool written in D. The goal is to create original anime art from a blank canvas. An artist can move points with a mouse or pen. A collaborator can edit the same named paths in a readable file. Both edits should survive saving, reopening and exporting.

## Phase 000

The project has a working x64 build and a nonvisual test for Win32 and Direct2D. Drawing starts in Phase 001. The first target is a blank, zoomable canvas.

Run this command from the project folder. It works with the built-in Windows PowerShell. The execution policy applies only to this one process.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\check.ps1
```

In PowerShell 7 with local scripts enabled, use `.\check.ps1` directly.

The check runs offline. It verifies the file register, CC0 markers and hashes, builds a small program, checks its imports and runs it. The program opens no window. The disposable files in `build/` stay out of version control.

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
