<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 007 · Recovery for unsaved drawings

## Using recovery

As you edit, Studio writes a private draft on this computer when you finish a gesture or place a Path anchor. The status bar on a wide window shows **Draft saved**. A star in the title still means your actual drawing has unsaved changes. Press **Ctrl+S** to save those changes.

If Studio is interrupted, restart it. An available draft is announced in the status bar and on the toolbar when there is room. Open **File → Recover draft** or press **Ctrl+Shift+R**. Select the draft by its short name and modification time. Drafts owned by another open window cannot be recovered while that window is using them.

The result opens as **\*Untitled**. It has no destination file and Live is off. Continue an open path, close it with Enter once you have three points or cancel the pending path with Escape. Save to a name you choose. Studio suggests Documents after recovery when that folder is available.

## Limits

- Studio keeps one current draft per unsaved drawing. It retains the artwork, stack order, IDs, names, open Path anchors, control handles and the open path's paint. A drag still in progress, text still being typed, Undo history, zoom, search and selection are outside the snapshot.
- A successful save, an undo back to the clean revision or an explicit discard retires the matching draft. A canceled Save leaves it available. Choosing **No** in a close prompt discards the edits and the draft.
- If an update fails, the status bar warns you. Save your drawing directly or use **File → Retry recovery copy**. A changed recovery file is left alone. Local recovery cannot protect against failure of the drive itself.
- Accepted Live commands already save the editable drawing directly. A recovery copy never releases Live's hold on unsaved manual work.
- Snapshots are readable files under `%LOCALAPPDATA%\Genesis Art Studio\Recovery`. They may contain private artwork. No original project path is stored. The filename includes a shortened, sanitized stem and a UTC time. Keep that folder private. Recovery uses the generated names. Leave them unchanged.

## Verification

The native tests use an isolated directory and release their file handles to simulate an interruption. They cover clean and busy documents, half-finished paths, numeric round trips, concurrent windows, a blocked temporary write, retry, an unexpected replacement, malformed data, Undo, Redo and safe cleanup.

In a Windows preview with a separate test directory, the recovery button found a two-anchor Path and one finished curve. Adding a third anchor produced a draft with three pending points. Clicking the first anchor immediately changed it to two finished objects with no pending points. Canceling Save on a second recovered test drawing kept its draft. A successful save left only the editable drawing. No live user file was involved.
