<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 068 · Share a gradient axis

For continuous shading across several shapes, give them the same starting and ending points. Each part keeps its own colors, stop positions and opacity. You can [match their stops](PHASE-067.md) separately.

## Draw the axis

1. Switch to **Edit** and select at least two shapes with active gradient fills. Use **Shift-click** on the canvas or **Ctrl-click** rows in Objects.
2. Hold **Ctrl+Shift** and drag from the new start to the new end. All selected fills update as you drag. The primary shape shows its handles. For a radial gradient the start is the center and the distance sets the radius.
3. Release to keep the change or press **Esc** during the drag to restore the previous axes. Releasing within three screen units of the start also discards the preview. One **Ctrl+Z** reverses the finished drag.

For a single shape, press **J** and drag away from the existing handles to [draw a new axis](PHASE-017.md). With multiple shapes selected, **Ctrl+Shift** begins the shared drag in Edit. Existing path handle controls still work for individual curves.

## Assistants

Inspect the target IDs. Use **studio_gradient_axis** with `start` and `end` in page coordinates. For example, on a working copy of Lagoon Prism at revision 42, these arguments would set the same line across two existing gradients.

```json
{"revision":42,"ids":[22,67],"start":[550,370],"end":[770,520]}
```

The [Live equivalent](LIVE.md) is `42 gradient-axis 2 22 67 550 370 770 520`. Use the actual revision and IDs. A handle can extend beyond the canvas. Each coordinate must be within ±100,000 page pixels, with at least 0.01 pixel between handles. An invalid target or axis leaves the set untouched.

## Windows verification

On 16 December 2026 the Windows candidate opened a separate 137-object copy of Lagoon Prism. The compiled assistant rejected a mixed selection without changing the file. One accepted edit set both axes from (550, 370) to (770, 520). The iris stayed linear and the reflection stayed radial. Both kept every original stop and their overall fill opacities. A repeat returned `unchanged`. One Undo and Save restored the original SHA-256 digest. The automated editor test covered the multi-selection drag, cancellation and release at 200% zoom.

## Next check

The existing **Shift+F** frames single and multiple selections. For a small Live change away from the current selection, check whether the artist can bring the edited area into view while leaving their selection intact. [Phase 069](PHASE-069.md) now frames the last Live change.

[Assistant guide](PHASE-009.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
