<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 155 · Preview a local correction

A writable assistant can try a geometry change on a copy of the current drawing. The artist can review both versions before saving. The test case closes a four-pixel gap between a wrist and a cuff while leaving the cuff untouched.

## Review in Studio

1. Save a working copy, enable Live and connect a trusted writable assistant. Read the current revision, identify the paths and [inspect the join](PHASE-154.md).
2. Agree on the permitted path IDs and a document rectangle. Allow space for stroke width, antialiasing and the surrounding context. Ask the assistant to use `studio_propose_edit` and wait for a decision.
3. When Studio can show both panes, it frames the rectangle and displays the proposal on the right. Zoom and pan stay matched. An existing comparison stays in place. The assistant receives two transparent, untrimmed PNGs in before/after order even when there is no room for a second pane.
4. Choose **Apply** to save once or **Discard** to leave the drawing untouched. Closing the proposal also discards it. After applying, **Ctrl+Z** undoes the entire correction. Redo restores it. Save manually if you want to keep an undone version on disk.

A writable assistant can also make the decision through `studio_resolve_edit`. The review step is optional for the client. Ordinary Live edits still save immediately. Use read-only mode for inspection without write access.

## Example request

For a 1600 × 1000 test page, suppose path 1 is the wrist, path 2 is the cuff and the inspected revision is 102. The wrist ends at x = 90 and the cuff starts at x = 94. Substitute the current revision and IDs for your drawing.

```json
{
  "revision": 102,
  "allowedIds": [1],
  "region": {"x": 70, "y": 50, "width": 50, "height": 80},
  "scale": 200,
  "changes": [
    {"kind": "anchor", "id": 1, "node": 1, "position": [94, 60]},
    {"kind": "anchor", "id": 1, "node": 2, "position": [94, 120]}
  ]
}
```

The two 100 × 160 PNGs show the same crop. The test changes 240 native pixels in the rectangle (90, 60, 4, 60). The larger review scale leaves the measurement in document pixels. Compare the returned `changedIds`, `changedBounds` and `changedPixels` with the intended change. The new `proposalId` identifies this exact review.

Use `studio_review_edit` with the same revision to recover an interrupted comparison. To resolve it, supply that revision, the returned `proposalId` and `action` set to `accept` or `discard`. Only one proposal can be pending. A new accepted edit, a changed drawing or stopping Live invalidates it. If acceptance is interrupted, inspect the current drawing before trying again.

## What Studio checks

- The permitted IDs must be unique, visible, unlocked artwork paths. A proposal contains 1–64 ordered moves, anchor or handle changes, or edge bends. It cannot change the layer stack, object count, ordering or protected records.
- Both versions render with the same native transparent compositor over the entire page, in tiles up to 1024 × 1024. Even one changed pixel outside the rectangle rejects the proposal. A change invisible at native resolution is rejected too. Review crops support 100% (default), 200% and 400%, up to 8192 pixels per side and 8 MiB per PNG.
- The pixel check covers visible artwork at native resolution on the current page. It cannot assess anatomy or intent, or guarantee the same result at arbitrary export scales. A later visibility change can expose previously covered geometry on an allowed path. Review the paths as well as the images.
- The original drawing and its history remain unchanged during review. Acceptance checks the ticket, revision, editor state, protected paths and disk baseline before replacing the project. A failed replacement leaves the original and the pending proposal available for review. Resolve external conflicts first.
- [Native tests](../tests/bridge_fixture.d) verify Undo and Redo around the real file save. [Bridge tests](../tests/mcp_tests.d) compare both images with independent renders, deny file replacement, simulate a competing writer and check an antialiased edge in the second tile. The [workspace tests](../tests/workspace_tests.d) cover controls, synchronized views and closing the pane.

## Raw Live protocol

Send each command on a single line. Use `propose-edit REV X Y W H SCALE N IDS… M OP…` with a literal `|` between operations. Each operation uses the usual Live syntax without its own revision. Supported verbs are `move`, `anchor`, `in`, `out` and `bend`.

```text
propose-edit 102 70 50 50 80 200 1 1 2 anchor 1 1 94 60 | anchor 1 2 94 120
```

A successful proposal or `review-edit REV` returns `ok REV proposed TICKET SCALE PIXELS X Y W H CHANGED_X CHANGED_Y CHANGED_W CHANGED_H COUNT IDS…`. Send `edit-image REV TICKET before OFFSET` and the same command with `after`. Start at zero and advance by the decoded block size, up to 6000 bytes per block. Responses use `ok REV png WIDTH HEIGHT TOTAL OFFSET BASE64`. Finish with `resolve-edit REV TICKET accept` or `resolve-edit REV TICKET discard`. Acceptance returns `ok NEW_REV saved`. Discard returns `ok REV discarded`.

Treat `outside-ids`, `outside-region` and `no-visible-change` as rejected proposals. Review a pending proposal on `proposal-busy`. Reinspect the drawing on `stale`, `stale-proposal` or `conflict`.

## Next check

Measure memory, redraw and history costs on dense drawings before increasing object capacity. [Phase 156](PHASE-156.md) profiles those costs in two separate offscreen programs.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
