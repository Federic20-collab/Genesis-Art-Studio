<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 023 · One coat of ink

A translucent Pencil stroke keeps the same opacity as it turns a corner or crosses itself. Two separate strokes still build up color where they overlap. At 50% opacity, one stroke leaves half the background visible. Two separate strokes leave a quarter visible.

## Try it

1. Choose **Pencil** (`N`), set stroke opacity to **50%** and draw a wide zigzag. Studio paints all its pieces as one coat during the drag and after release.
2. Open **Objects → Groups** and select the new Pencil group. The **One coat** button in the bottom toolbar is highlighted. Click it or press **Ctrl+Shift+J** to apply opacity separately to each curve. Look for darker corners where the rounded ends overlap.
3. Click **One coat** again or press **Ctrl+J** to restore one coat. The status bar shows the current mode when the pointer is over the canvas. Each change takes one Undo step. **Ctrl+S** saves the drawing.

To fix an older Pencil stroke, select its group and press **Ctrl+J**. You can also combine other open curves, including crossing lines. Choose at least two consecutive rows in drawing order with matching stroke color and opacity. Show and unlock all the pieces first. Their widths and tapers can differ. To restore independent paint, select one or more visible, unlocked curves and press **Ctrl+Shift+J**.

## Editing and saving

Each curve keeps its own name, ID, handles and position. Moving one endpoint can still open a gap. A shared coat affects paint only. Renaming or clearing a selection group leaves the coat in place. Duplicating or reflecting several pieces gives the copies an independent coat.

Studio composites consecutive visible pieces with the same coat number, color and opacity together. Hiding a piece, inserting an unrelated object between pieces or changing one piece's paint breaks the run. Matching pieces can paint together again when you restore their order and appearance. Closing a curve removes it from the coat.

**Compatibility.** Studio reads drawing versions 1–7. Old files keep their original appearance until you choose to share opacity. A drawing with a coat number uses version 7, including new multi-piece Pencil strokes. Earlier versions of Studio cannot open it. To share a picture with an older build, export PNG or SVG. To save in an earlier editable format, separate all coats first. This can darken overlaps.

## Live and assistants

New `studio_pencil` strokes use the same behavior. Read `coat` with `studio_get` or `studio_objects`. A number identifies a coat in the current drawing and `null` means independent paint. The number is separate from the object ID and group name.

Call `studio_coat` with the current revision, distinct curve IDs and either `shared` or `separate`. For example, to share opacity across adjacent curves 7 and 8 at revision 42, pass this input.

```json
{"revision":42,"ids":[7,8],"mode":"shared"}
```

The [Live equivalent](LIVE.md) is `42 coat 2 7 8 shared`. Studio validates the full selection, saves the change once and redraws. An invalid or stale request leaves the drawing alone. A repeated request for the current mode returns `unchanged`.

[Drawing tests](../tests/pencil_tests.d) cover editing, copies and Undo. [Document tests](../tests/document_tests.d) compare ink on a transparent page and a magnified white preview. [Assistant tests](../tests/mcp_tests.d) sample the same corner before and after each mode change.
