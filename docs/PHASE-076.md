<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 076 · Lighten or darken a selection

Select artwork with **Edit** or the Objects panel. Press **Shift+K** or choose **File → Lighten or darken selection**. The canvas previews your choices while the dialog is open. Move the dialog if it covers the detail you want to check.

1. Choose **Lighten** to mix toward white or **Darken** to mix toward black.
2. Enter a whole percentage from 1 to 100. The two buttons adjust it by five points. At 100% the chosen colors reach white or black.
3. Choose **Stroke**, **Fill and stops** or both. Studio disables channels missing from the entire selection. In a mixed selection only applicable objects change.
4. Choose **Apply** to commit the result. **Ctrl+Z** restores all selected colors together. **Cancel** or **Esc** discards the preview.

Each preview starts from the original RGB values. Darkening `#204060` by 50% produces `#102030`. Lightening the original by 50% produces `#90A0B0`. Changing your mind in the dialog never compounds the effect.

The adjustment preserves gradient positions, opacity, path geometry, pressure and layer settings. It skips disabled paint. Hidden or locked artwork and mask paths are ineligible. Applying a result that already matches the drawing adds no history entry.

For a second view, open [color and grayscale comparison](PHASE-075.md) first. Both panes show the preview. Save the drawing after Apply to resume assistant edits.

## Windows verification

On 16 December 2026 a standalone Windows session opened an isolated Lagoon Prism copy with only Windows directories on PATH. With the large reflection selected, Shift+K offered Fill and stops and disabled the inactive Stroke channel. Darken at 50% updated the canvas before Apply while the file SHA-256 stayed unchanged. Apply and Save changed all five colors, including white to `#808080` and the outer blue to `#3C6480`. The two gradient handles, stop positions and opacities stayed intact. One Undo and Save restored the original SHA-256.

## Next check

An assistant can edit colors individually, but adjusting several shapes this way can expose a partial result. Test an equivalent revision-checked Live command with one save, one Undo and rejection of the entire request if a target is missing or protected. [Phase 077](PHASE-077.md) adds a single saved adjustment with revision and eligibility checks.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
