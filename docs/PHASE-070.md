<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 070 · Follow Live edits

Open a saved working copy and press **Ctrl+L** to enable Live. Choose **File → Follow Live edits** or press **Ctrl+F6**. The green button reads **Follow**. The next visible update brings the changed paths into view.

- The first change is centered with surrounding artwork. Automatic magnification stops at four display units per drawing pixel unless you already zoomed in further.
- Nearby changes leave the camera still. When a path reaches the margin, Studio recenters it and keeps your zoom if the whole change fits. Larger edits can zoom out.
- You can pan or zoom while following. Press **Ctrl+F6** again to keep a fixed view. Live stays connected. **F** fits the page and **Ctrl+Shift+F** [frames the last change](PHASE-069.md) on demand.
- Stopping Live clears Follow. Each drawing starts with manual navigation.

The same behavior applies to accepted assistant edits and changes read from the watched drawing file. Reading a drawing, checking a selection or rejecting an edit never moves the camera. Clean view, region export, search and active drawing gestures keep their own view. Follow makes no additional change to the saved drawing, selection or history.

## Windows verification

On 16 December 2026 a standalone Windows session opened an isolated Lagoon Prism copy with only Windows directories on PATH. With Follow on, the first move of the inner drop centered it at 400%. Moving it six more drawing pixels shifted the drop by 24 screen pixels and left the nearby star in place. Moving the reflection edge then centered that distant highlight at the same zoom. Ctrl+F6 restored manual navigation. Two more Live saves restored the original SHA-256 without moving the camera. All five edits kept the selection empty.

## Next check

When comparing reference columns at close range, switching back and forth can hide a subtle difference in height. Test a read-only second view beside the working area. It should track the same zoom and height during pan and Live edits, and leave the drawing and exports unchanged. [Phase 071](PHASE-071.md) adds a synchronized read-only pane with scene and export checks.

[Live editing](LIVE.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
