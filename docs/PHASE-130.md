<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 130 · Drawing actions and shortcuts

Press **F1** over the drawing to copy, cut, paste or select a path behind another. Choose **Drawing shortcuts…** in the menu for an offline reference. You can also open the menu from **File → Drawing actions…**.

## Try it on a drawing

1. Switch to **Edit** with **V**. Point at two overlapping shapes and press **F1**. Choose **Select next under pointer**. The status shows the name and position of the selected path.
2. Press **Ctrl+C**. Point at a different spot on the page, press **F1** and choose **Paste at pointer**. Studio uses the spot where you opened the menu. **Ctrl+Z** removes the pasted copy.
3. Select another shape and choose **Paste appearance**. Its path stays in place. The gradient follows the destination bounds. Undo once to restore the previous appearance.

The clipboard belongs to the current Studio window. Finish a drag before opening the menu. Some commands are unavailable while a path is in progress, when the layer is locked or when the clipboard is empty. Press **Esc** to close the menu without choosing a command.

## Drawing changes since Phase 118

| Task | How to do it |
| --- | --- |
| Reach a path behind another | Choose Edit with **V**, then [cycle at the pointer](PHASE-122.md) with **Q** or **Shift+Q**. |
| Draw at an angle | Hold **Shift** during a Curve drag or when placing the next Path anchor to [snap in 15° steps](PHASE-123.md). |
| Keep a move horizontal or vertical | Start dragging, then hold **Shift** to [constrain the move](PHASE-124.md). |
| Start from the center | With Oval or Box, press **D** to [switch origins](PHASE-125.md). Hold **Shift** for a circle or square. |
| Reuse paths across drawings | [Copy and paste in place](PHASE-126.md) with **Ctrl+C** and **Ctrl+V**. Open the destination in the same window. |
| Move a set to a point | [Cut](PHASE-127.md) with **Ctrl+X**, then paste at the pointer with **Ctrl+Alt+V**. |
| Reuse paint or line settings | Copy a source, select the destinations and [paste appearance](PHASE-128.md) with **Ctrl+Shift+B**. |
| Ask an assistant to do it | A writable assistant can [match appearance](PHASE-129.md) between specific drawing IDs in one save. |

## Performance and checks

The maximum remains **1,024 objects**. [Rendering storage](PHASE-119.md) grows with the drawing. [Viewport filtering](PHASE-120.md) skips distant artwork at high zoom. [Hit testing](PHASE-121.md) skips curve segments away from the pointer. The linked measurements use synthetic drawings and describe the workload for each result.

[Menu tests](../tests/expression_tests.d) inspect real Windows menu handles. [Workspace tests](../tests/workspace_tests.d) exercise the commands independently of the visible menu. The shortcut reference ships inside the editor. It needs no network access or separate help file.

## Next check

Physical pen latency and the placement of the popup on mixed-DPI displays remain unmeasured. If a pen stroke lags or the popup misses the intended point, record the display scale and repeat the same stroke and paste on each monitor before changing input or placement code. [Phase 131](PHASE-131.md) keeps historical contact points delivered at pen lift. Physical testing is still pending.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
