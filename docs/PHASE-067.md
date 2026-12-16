<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 067 · Match gradient stops

Use the same colors on several shapes without having to line up their handles again. A radial highlight can take its colors from a linear shadow and still radiate from the same center.

## In the editor

1. Select the shapes that should receive the colors. Each needs an existing gradient. **J** opens the [gradient controls](PHASE-017.md) on a single filled shape.
2. In Edit, **Shift-click** the source shape last. In Objects, **Ctrl-click** its row. The last part added becomes the primary selection. On wider windows, the header shows the count and **From #** with that ID.
3. Press **Shift+J** or choose **File → Match gradient stops**. Press **Ctrl+Z** once to undo the whole transfer.

The first color, intermediate stops, positions and individual stop opacities come from the source. The source stays as it was. Each destination keeps its own overall opacity, gradient type and handles. The gradients remain independently editable. Use [Shift+X](PHASE-066.md) to reverse a selected gradient afterward.

## Through Live

Read the intended shapes and verify the source ID. If using the current selection, `studio_selection` supplies both the primary ID and the selected IDs. Remove the primary ID from the destinations before calling **studio_match_stops**. On a working copy of Lagoon Prism, these example arguments would copy the five stops of the large reflection into the iris at revision 42.

```json
{"revision":42,"source":67,"ids":[22]}
```

The [Live equivalent](LIVE.md) is `42 match-stops 67 1 22`. Use the actual revision and IDs. A locked, hidden or ineligible member prevents the entire transfer. A repeated request at the current revision returns `unchanged` if every stop already matches. One Undo reverses a saved transfer.

## Windows verification

On 16 December 2026 the compiled bridge and Windows candidate opened a separate 137-object copy of Lagoon Prism. A mixed request for 22 and 69 was refused without a file change. Using 67 as the source for 22 matched all five colors, positions and opacities in one Live update. Shape 22 kept its linear mode and original handles, and the complete source record was unchanged. Repeating the transfer returned `unchanged`. One Undo and Save restored the original SHA-256 digest.

## Next check

A single gradient already accepts an axis drag away from the handles. Several shapes still need separate gestures to align their shading. Check one shared drag with cancellation and a matching Live change that preserves all stops. [Phase 068](PHASE-068.md) adds the shared gesture and the corresponding assistant tool.

[Assistant guide](PHASE-009.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
