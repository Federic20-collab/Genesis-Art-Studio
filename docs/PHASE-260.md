<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 260 · Validate exchange and round trip

After saving, the importer reopens the file, checks packed bytes and projects all joints, image corners, crown and floor through the saved cameras. The maximum permitted error is 0.1 pixel. The JSON report records recovered pixel coordinates per view. Hidden images are evaluated during the check. Retain the report together with the package.

This round trip verifies alignment of flat references. It does not import Blender edits into editable paths. Return to the source version and make a separate revision to update the references.

[Previous](PHASE-259.md) · [Next](PHASE-261.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
