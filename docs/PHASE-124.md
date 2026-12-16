<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 124 · Move along one axis

Move artwork or an anchor horizontally or vertically without disturbing the other coordinate.

## Align a move

1. Choose **Edit** (**V**) and press on a path or a square anchor. For a set, select the objects first.
2. Start dragging and hold **Shift**. The larger displacement from the press chooses the axis. A tie uses horizontal movement. Move farther along the other axis to change direction.
3. Release the pointer to keep the result. Release Shift first for a free move. **Esc** cancels the gesture.

Holding Shift **before** clicking a body still adds or removes selection members. Pulling a round handle keeps its own controls. Moving an entire shape carries the gradient with it. Moving a square anchor carries its handles while leaving the gradient in place.

## Verification

The [selection tests](../tests/selection_tests.d) cover a curve and gradient shape moving together, changing constraints without moving the pointer, group clipping at the page edge and reversing the edit. The [workspace tests](../tests/workspace_tests.d) also check a single shape at 150% scaling. The existing rotation, scaling and node checks run alongside them.

## Next check

An ellipse positioned from a corner takes a second adjustment when the intended center is known. Add a center origin for Box and Oval and check page-edge behavior. [Phase 125](PHASE-125.md) adds center-out construction with symmetric limits for Box and Oval.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
