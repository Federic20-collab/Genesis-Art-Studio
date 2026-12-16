<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 103 · Apply or close an expression in the comparison pane

Choose what to do with an expression without opening a second menu.

## Two controls on the right

Open a [saved expression](PHASE-100.md) or review a [Live proposal](PHASE-102.md). The name at the top of the right pane identifies the comparison. Clicking the name does nothing.

- **Apply** adopts the proposed layer choices and keeps the pane open. The editor checks the names, locks and folders again. Your current paint and path edits stay in place. Press **Ctrl+Z** to undo a change or **Ctrl+S** to save it.
- **Close** dismisses the comparison. It leaves the working drawing as it stands, including an expression you already applied. **Ctrl+Shift+F11** also closes the pane.

Use **Tab** or **Shift+Tab** to focus a control, then **Enter** or **Space** to use it. If the pane disappears in a narrow window, widen Studio or hide Objects with **F3**. The comparison returns with its controls.

A [saved drawing comparison](PHASE-083.md) has only **Close** in its header. Its existing change review and path recovery commands remain available.

## Verification

The workspace test checked hit targets, the gap between buttons, the inactive title and keyboard focus at the minimum split width. It sampled the colors of both controls at 96, 144 and 192 DPI. A fixed-size test bitmap cannot be resized like a window. The test now creates a fresh surface for the narrow layout and checks that the renderer rejects a window resize on that surface.

A background host test sent a Live proposal to a working session with Lagoon Variants. It dispatched Close, reopened the proposal and dispatched Apply. One Undo restored the original layer state. The original drawing bytes stayed unchanged.

## Next check

A proposal disappears when the pane closes. Let the artist save just its chosen folders as a portable expression, including a partial choice, without applying it to the working drawing. [Phase 104](PHASE-104.md) saves the proposed choices without applying them.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
