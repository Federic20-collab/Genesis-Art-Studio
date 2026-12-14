<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 025 · Vector eraser

## Cut a line

1. Draw a long line with **Pencil** (`N`) or **Curve** (`B`).
2. Choose **Erase** (`E`). The circle shows the diameter on the page. Drag the **Size** slider, scroll over it or press `[` and `]` to change it from 1 to 96 drawing pixels. It starts at 32 and leaves your drawing width alone.
3. Click for a single cut or drag across the line. Watch the gap change as you move. Press **Esc** before releasing to cancel.
4. Release to keep the edit. **Ctrl+Z** restores the whole gesture. Switch to **Edit** (`V`) to reshape either piece.

The brush cuts every visible, unlocked open stroke with paint under its path. Lock any strokes you want to keep. Closed shapes, hidden objects and fully transparent strokes stay intact. A sweep can remove a whole stroke. If the result would exceed 512 objects or require an invalid endpoint, the entire drag is cancelled.

Surviving pieces have rounded cut ends and retain the original color, opacity, group and coat. The first piece keeps its name and ID. Extra pieces get new IDs. Contact is estimated along the line, so a light touch on a wide stroke can remove a section across its full width.

## Save and reopen

A cut through a taper preserves the thickness at each cut. Choosing a taper again applies it from end to end on that piece. Saving a cropped taper uses [drawing format 8](ARCHITECTURE.md#vector-eraser). Older releases cannot open these files. Save a separate copy if you still use an older release. An even-width cut alone needs no new format.

## Assistants

Use `studio_erase` with the latest revision and explicit stroke IDs. For example, to cut through stroke 12 at x = 300, send these arguments after checking the ID and revision.

```json
{
  "revision": 42,
  "ids": [12],
  "diameter": 24,
  "points": [[300, 180], [300, 420]]
}
```

The same [Live](LIVE.md) request is `42 erase 24 1 12 2 300 180 300 420`. A single request accepts up to 128 page points and saves the completed cut automatically. There is no separate apply command. A saved response includes the surviving IDs of the targeted strokes, in drawing order. An empty list means the brush removed them all. A miss leaves the revision unchanged. Any missing, duplicate or ineligible ID rejects the entire edit.

## Checks

The [gesture tests](../tests/eraser_tests.d) exercise taps, fast drags, repeated passes, cancellation, Undo, Redo, protected objects, curved tapers and the object limit. [Document tests](../tests/document_tests.d) verify the saved format and rendered gap. [Live](../tests/live_tests.d) and [MCP](../tests/mcp_tests.d) cover revision checks, target isolation, saved fragments and full removal.
