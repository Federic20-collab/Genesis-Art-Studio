<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 141 · Repeat a selection in a row or column

Create independent copies of a drawing detail with a consistent gap. Keep each group and shared coat together inside its own copy.

## Make a row

Select one or more objects and choose **F1 → Repeat selection**. Choose a row or column of three or five. The total includes the original. Rows extend to the right and columns extend downward. The new paths are selected together. **Ctrl+Z** removes the copies in one step.

Spacing uses the combined path bounds without line thickness. Choose a [fixed grid interval](PHASE-135.md) for a specific gap. **Follow zoom** uses a 16 px gap. Copies keep the source layers. Groups and shared coats stay independent between repeats.

[Copy checks](../tests/mirror_tests.d) verify the transaction and identities. Studio cancels the set if a path would leave the page or the total would exceed 1,024 objects.

## Next check

Repeating the resulting selection again can leave a grid without its original corner. Add rectangular patterns built directly from the original selection. [Phase 142](PHASE-142.md) adds complete rectangular grids and automatic fill.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
