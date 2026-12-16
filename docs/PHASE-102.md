<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 102 · Show an expression beside the drawing

A trusted assistant can open a proposed expression directly in Studio for the artist to review.

## Review in Studio

1. Enable Live with **Ctrl+L** on a working copy of [Lagoon Variants](../art/eye-001/Lagoon-Variants.genart). Use the matching editor and bridge builds.
2. Ask your trusted writable assistant to show the amber iris with the lifted wing in Studio. Keep the current drawing on the left and inspect **Live proposal** on the right.
3. Choose **File → Apply compared expression** to adopt the layer choices. It is one local edit. **Ctrl+Z** reverses it. Save with **Ctrl+S** when ready. Close the comparison with **Ctrl+Shift+F11**. Closing alone leaves the drawing unchanged.

The right side is a snapshot. Later changes on the left do not update it. Applying rechecks the chosen layers and their folder names, keeps later edits to the paths and respects locks.

## For assistant clients

Read `studio_layers` first. Use the actual revision in place of 42. The following arguments to `studio_show_variants` are equivalent to the [Live command](LIVE.md) `show-variants 42 2 3 6`.

```json
{"revision":42,"layers":[3,6]}
```

- `shown` means Studio opened the comparison. It does not imply acceptance. Wait for the artist.
- `unchanged` means the drawing already shows those choices. No comparison opens.
- `review-busy` means the pane is unavailable. Leave the artist’s review or gesture alone. A narrow window may need more room. **F3** hides Objects.
- Stale revisions, external file conflicts, locked artwork and invalid combinations block a proposal. Inspect again after the artist resolves the issue.

Showing a pane requires the writable bridge. For private inspection use [read-only preview](PHASE-101.md). Calling `studio_set_variants` changes the saved file immediately and is a separate action.

## Verification

A private bridge host checked the proposed IDs, a repeated proposal, an already visible combination and the unchanged project bytes. The workspace rendered distinct colors in the two panes at 96, 144 and 192 DPI. A separate controller check applied the proposed Lagoon layers and undid them while retaining the original drawing path.

## Next check

Applying an expression currently requires opening a menu. Test direct Apply and Close controls in the right pane at narrow widths and multiple display scales, with no clicks reaching the artwork. [Phase 103](PHASE-103.md) puts Apply and Close in the comparison pane.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
