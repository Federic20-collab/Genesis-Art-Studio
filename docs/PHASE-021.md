<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 021 · Mirror Copy

Mirror Copy lets you draw one side of a design and make an editable reflection of it. Try it on a shape drawn on the left half of a blank page.

1. Select the shape. Press **M** or choose **Mirror** in the **Objects** panel (**F3**). A selection of several objects also has a **Mirror** button in the bottom bar.
2. The preview starts at the center of the page. A **Vertical** guide reflects left to right. A **Horizontal** guide reflects top to bottom. **Shift+M** starts with a horizontal guide.
3. Click or drag anywhere on the canvas to place the guide. The bottom bar shows its position in drawing pixels. Use the arrow keys to move one pixel, or hold Shift for ten. **C** centers the current guide. Switching axes also centers the guide.
4. Choose **Copy** or press **Enter** to keep the result. Press **Esc** or right-click to cancel. A red guide means the reflection would exceed the drawing limits. Move it back toward the center before copying.
5. The new objects are selected. **Ctrl+Z** removes them together and restores the original selection. **Ctrl+Y** restores them. **Ctrl+S** saves a manual edit.

## What gets copied

The reflected parts appear together above the foremost selected part, in their original stacking order. Stroke taper, width, opacity, handles and gradient stops travel with the shapes. The copies have their own IDs. Members of each copied group get a new shared group name so that locking or hiding one side leaves the other side alone. The sides can be edited independently.

The guide and preview are temporary. You can scroll to zoom and use the middle button to pan. A preview never changes a saved drawing or adds an Undo step. The selection must fit within the 512-object limit after copying. Hidden and locked objects are excluded when selecting a set.

## Live and assistants

The editor pauses Live edits while the guide is open. Once the artist cancels or commits and saves, a client can inspect the ready revision again.

Use `studio_mirror_copy` with a current revision and explicit object IDs. For example, to reflect two objects about the vertical line at X = 750, send these arguments with the actual revision and IDs.

```json
{ "revision": 42, "ids": [10, 75], "axis": "vertical", "position": 750 }
```

Omit `position` for the center of the page. A vertical guide takes X from 0 to 1600. A horizontal guide takes Y from 0 to 1000. Coordinates are whole pixels. The result contains `copies`, a list of pairs with the original `source` and new `id` in drawing order. The [Live command](LIVE.md) saves and redraws all copies in one revision. A Live request leaves the artist's original selection in place. A stale revision, a repeated or missing ID, a protected source, an invalid position or insufficient room rejects the entire request.

On a temporary copy of Lagoon Prism, reflecting 137 objects made 274. One Undo restored all 137 original parts and their selection. The Live command preserved every original drawing record byte for byte.

[Mirror tests](../tests/mirror_tests.d) exercise geometry, file round trips, group names, ID wraparound and Undo. [Live tests](../tests/live_tests.d) and [bridge tests](../tests/mcp_tests.d) check rejection and the returned IDs on temporary drawings.
