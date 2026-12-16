<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 072 · Choose the reference column

To keep Front on the left while checking Back, set up at least three columns with **Shift+F7**. Press **F11** to compare columns. Click the names at the top of the right pane or press **Shift+F11** and choose **Back**. The control now reads **Front → Back** and **Pinned**.

Only the reference changes. The working position, zoom, selection and Undo history stay the same. The same menu is available under **File → Figure guides → Choose reference**.

- **F9** and **Shift+F9** change the working column. The pin stays in place. If you land on the pinned column itself, the next column appears temporarily. The pin resumes when you leave.
- Choose **Automatic (next column)** to return to the original [side-by-side behavior](PHASE-071.md). Escape cancels the menu.
- Clean view, region export and a temporarily narrow window preserve the pin. Closing comparison, replacing the drawing or removing the pinned column from the layout clears it.

## Windows verification

On 16 December 2026 the Windows candidate opened a working copy of Lagoon Prism with only Windows directories on PATH. The selector switched the reference from Side to Back. Front stayed in place at 52.8%. Shift+F11 opened the menu with Back checked and Front disabled. Choosing Automatic returned the right pane to Side. Undo stayed disabled, all 137 objects remained present and the drawing kept its original SHA-256.

## Next check

When adjacent colors differ strongly in hue, it can be hard to compare the light and shadow of two views. Test a temporary grayscale display for the completed layer composite. Verify that shadows, highlights and transparency keep their relative strength, that both panes agree, and that original colors survive sampling, saving and export. [Phase 073](PHASE-073.md) adds grayscale viewing and checks alpha, compositing, sampling and exported data.

[Drawing a reference sheet](../README.md#drawing-a-reference-sheet) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
