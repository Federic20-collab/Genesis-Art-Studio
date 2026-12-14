<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 008 · Visibility and locking

Press **F3** to show the Objects panel. Use the eye or padlock on a row. You can also select a row and use **Ctrl+H** to show or hide it, or **Ctrl+Shift+L** to lock or unlock it. **Ctrl+L** still toggles Live.

| State | Visible in the drawing and exports | Pickable on canvas | Editable through Live |
| --- | --- | --- | --- |
| Visible | Yes | Yes | Yes |
| Locked | Yes | No | No |
| Hidden | No | No | Yes |
| Hidden and locked | No | No | No |

You can select any row to inspect its name, paint and status. Hidden and locked selections omit their handles and disable content editing in the app. A visible locked part can still be framed. The artist can change visibility on a locked row without unlocking it. Both controls support Undo and Redo. Save your changes to resume Live.

Locks prevent accidental edits. Someone with access to the project file can still modify that file independently. Studio checks locked records before accepting an external revision while Live is active. If a change conflicts, it holds the current canvas. Use **Save as** to preserve that version before investigating. Moving an unlocked item past a locked item is allowed. [Live editing](LIVE.md) covers the exact behavior.

## Drawing format

Version 1 remains the [original format](PHASE-004.md). A hidden or locked part switches the file header to `GenesisArtStudio 2` and adds one line after each name, before width. The first state is `visible` or `hidden`. The second is `editable` or `locked`. The same syntax applies to curves and shapes.

```text
GenesisArtStudio 2
canvas 1600 1000
objects 1

curve 7 "Ribbon"
  state visible locked
  width 12 taper both
  stroke #1B1B25 on fill #77C8F2 off
  cubic 100 200  320 160  550 260  800 200

end
```

Earlier builds reject version 2. To save for one of those builds, make a copy, show and unlock every object and save again. The writer automatically returns to version 1. Keep the original if you want to preserve its hidden parts and locks.

## Verification

A temporary copy of Lagoon B was used for the Windows test. Hiding #100 exposed the upper iris. Locking #108 removed its control handles and disabled duplication. The saved version 2 drawing recorded both states. Undoing the two changes and saving restored the exact original version 1 SHA-256 hash.

The automated tests cover hit testing under overlapping objects, protected editing, Undo, malformed state records, 512-object round trips, interrupted sessions and locked Live writes. A hidden, opaque magenta rectangle covers the entire synthetic export test. The tests verify the expected SVG IDs and PNG pixels underneath it.
