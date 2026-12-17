<!-- SPDX-License-Identifier: CC0-1.0 -->

# D development and verification

All project implementation belongs in D. This covers the editor, optional companions, Windows bindings, build driver, tests, archive checks, scene conversion and release logic. Keep new executable sources in `.d` files. Windows APIs supply the desktop, graphics and system services. DMD supplies the compiler, linker, import libraries, runtime and Phobos.

Install the complete Windows x64 DMD distribution. From the project root run

```text
dmd.exe -m64 -i=tools -run check.d
```

Open `build\Genesis Art Studio.exe` after verification. The released editor runs on Windows x64 without a compiler. The source build also creates the optional [Live client](LIVE.md) and [sheet companion](GUIDE.md#blender-reference-scenes).

## Driver options

| Option | Effect |
| --- | --- |
| No arguments | Check registered files, licenses, checksums, target imports and DLLs. Run the complete test suite and build the editor. |
| `--candidate` | Install the editor under a candidate filename while the main copy is open. |
| `--test=raster_tests` | Build and run one focused test. This skips the full repository checks. See [targets](../tools/targets.d) for names. |
| `--keyboard` | Exercise the editor on a separate Windows desktop with a fresh local profile. Check the saved draft for the expected layer, brush, sample positions, undo and redo. Use with a full build or `--test=studio`. Requires permission to create a desktop. |
| `--standalone` | After the full build, launch a temporary copy with a separate user profile, only Windows on PATH and no other files beside the editor. Check the message loop and loaded modules. |
| `--update-hashes` | After reviewing and registering changes, run the full suite and rewrite SHA256SUMS only on success. Review the diff before committing. |

Run one build at a time. Test drawings live in new folders inside `build`. A failed run can leave diagnostic files there. The recovery tests deliberately stop **only their own test processes**.

## Regression evidence

The [D export checks](../tools/exports.d) use fixed SVG and model file digests plus decoded ARGB samples taken from the verified 0.286.0 document fixtures. They also recompute bounds, compare trimmed images pixel by pixel, composite over paper, exercise shared edges and verify the checksums in each ZIP. A renderer or encoding change can affect exact comparisons. Investigate before updating the fixtures. The checksum refresh option leaves these expectations alone.

The [scene exporter](../assistant/scene.d) outputs four measured GLB files with embedded images and a JSON report. Reopening the exported files checks alignment in Studio. Validate the target application's import separately. Saving a native Blender project is a manual step.

## Distribution

The [workflow](../.github/workflows/windows-release.yml) holds the GitHub event, permissions and runner commands. It uses the hosted Windows tools to fetch the source and verify and unpack the pinned compiler. The [D release module](../tools/release.d) checks the revision, stages the executable, verifies its standalone launch and prepares the checksum and release notes. The publish step alone receives a repository token. A delayed job checks the current branch head before updating the latest download. Run the local standalone check to verify a build without publishing.

Original code and workflow configuration use 0BSD. Original documentation, project data and art use CC0 1.0 where applicable. External tools retain their own terms. See the [register](../PROVENANCE.json) and [toolchain](TOOLCHAIN.md).
