<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 097 · Step through expressions

Select a member of a [variant folder](PHASE-096.md). Press **Ctrl+Page Down** to show the next alternative lower in the Layers panel. Press **Ctrl+Page Up** to step upward. The order wraps at either end. The same commands are available in **Folders**. Plain **Page Up** and **Page Down** still change selection.

The status line names the active variant. You can collapse the folder or close the panel and keep stepping. Each successful keyboard switch selects the new base layer and makes one Undo entry. **Ctrl+Z** restores the previous layer combination and active layer.

## How Studio chooses the next variant

- A single enabled base is the starting point, even when a different member is selected.
- If several or no bases are enabled, Studio starts at the selected row's base. A mask uses its owner. A clipped layer uses the base it shades.
- The switch turns on the folder. Individual mask and clip settings are preserved. A partial clipping chain or a locked member prevents the switch.

## Assistants

Inspect `studio_layers` for current IDs and folder membership. Pass a member ID as `layer` to `studio_layer` with `action` set to `next-variant` or `previous-variant` and the current revision. The panel displays rows from front to back. The [Live layer list](LIVE.md) reports them from back to front.

A successful assistant switch saves immediately and leaves the artist's active layer alone. Inspect the result before the next change.

## Windows verification

On 16 December 2026 Windows tests stepped up and down a three-choice folder, wrapped at either end and skipped a mask and clipped highlight. Undo restored the previous active mask, and Redo restored the chosen base. Both collapsed and expanded folders worked. An unrelated layer, a held request and a locked mask could not trigger a switch. The assistant used member IDs from the saved test drawing and verified every resulting layer row after a reverse step. These checks exercised the workspace and bridge directly. No desktop keystrokes were sent.

## Next check

An expression can combine one eye variant with a mouth variant in a separate folder. Independent switches leave a temporary mismatch and take multiple Undo steps. Test choosing alternatives from several folders together, validating the whole combination before one commit. [Phase 098](PHASE-098.md) combines choices across folders in a single transaction.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
