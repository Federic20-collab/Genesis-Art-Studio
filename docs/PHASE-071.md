<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 071 · Compare columns side by side

Set up two to four columns with **Shift+F7**. Press **F11** or choose **File → Figure guides → Compare columns**.

The left pane stays editable. The right pane shows the next column, clipped to its boundaries. Its label names the working and reference columns. Both panes use the same height and zoom. A small horizontal pan keeps the same distance from each column’s center line.

1. From a fitted page, press **F11** to start with Front beside Side. When already zoomed in, Studio keeps your working position.
2. Zoom or pan on the left. The right pane follows. **F9** steps to the next pair and **Shift+F9** steps back. After the last column the reference wraps to Front.
3. Press **Ctrl+F9** to [match the pointer](PHASE-060.md) in both views. **F7** and **F8** control figure guides and landmarks.
4. Press **F11** again to close the reference and **F** to fit the whole sheet.

[Live edits](LIVE.md) update both views from the same drawing. **Ctrl+F6** can [follow the edited area](PHASE-070.md). The reference has no independent selection or history. Use the left pane for all drawing and navigation.

The Objects panel stays on the far right. If it leaves less than 500 display units for the canvas, comparison temporarily hides until more room is available. Clean view and region export also use the full window. Switching to a one-column layout closes comparison. The view and its labels stay out of saved drawings and exports.

## Windows verification

On 16 December 2026 the Windows candidate opened a temporary copy of Lagoon Prism with only Windows directories on PATH. F11 showed Front and Side together at 52.8%. Clicking the inner drop in the reference left the selection empty. Moving that highlight through Live updated both panes in a single save. F9 switched to Side and Back. F3 showed all 137 objects in a separate panel on the right. Reversing the move restored the original SHA-256.

## Next check

Comparing Front with Back in a three-column sheet still requires changing the working column. Test choosing a different reference while the working view stays fixed. Include a layout change that removes the chosen column. [Phase 072](PHASE-072.md) adds a choice of reference column and checks the working position across layout changes.

[Drawing a reference sheet](../README.md#drawing-a-reference-sheet) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
