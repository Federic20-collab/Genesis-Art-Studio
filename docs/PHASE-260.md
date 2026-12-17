<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 260 · Validate exchange and round trip

The D exporter reopens each GLB, checks embedded image bytes and projects all joints, image corners, crown and floor through its orthographic camera in page coordinates. Each separated plate is checked at its aligned origin. Error must stay below 0.1 pixel. Report.json records the results. Actual importer behavior needs a separate check in the target application.

This round trip verifies alignment of flat references. It does not import Blender edits into editable paths. Return to the source version and make a separate revision to update the references.

[Previous](PHASE-259.md) · [Next](PHASE-261.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
