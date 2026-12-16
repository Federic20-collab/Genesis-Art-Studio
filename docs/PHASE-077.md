<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 077 · Adjust light and shadow through Live

Use `studio_adjust_tone` to apply the same [color adjustment as Shift+K](PHASE-076.md) to one or more objects in a single save. Get the current revision from `studio_status` and inspect the target IDs first.

For example, to darken the fills of objects 22 and 67 by 20% at revision 42, pass these arguments.

```json
{"revision":42,"ids":[22,67],"mode":"darken","percent":20,"channel":"fill"}
```

The equivalent local Live command is `42 adjust-tone 2 22 67 darken 20 fill`. The number after `adjust-tone` is the count of IDs.

- Choose `lighten` for white or `darken` for black. Use a whole percentage from 1 to 100.
- Choose `stroke`, `fill` or `both`. Disabled channels stay untouched. At least one selected object must have the requested paint. Fills include every active gradient stop.
- Use unique IDs of visible unlocked artwork. A missing object, mask, hidden or locked part blocks the whole request. No partial result is saved.
- One **Ctrl+Z** restores the colors together. A repeated adjustment can compound the effect. After a timeout, inspect the drawing before deciding whether to edit again.

This tool requires an editing connection. The [grayscale preview](PHASE-074.md) remains available in read-only mode.

## Windows verification

On 16 December 2026 the standalone Windows candidate opened a separate Lagoon Prism copy. A request to change 22 and a missing ID was rejected. The file hash and update count held steady. With the compiled bridge, a 50% fill darkening of 22 and 67 saved once. All ten stop colors matched the expected result, including `#241F60` to `#121030` on the linear gradient and white to `#808080` on the radial one. Positions, opacities and handles stayed intact. The editor showed one Live edit, 137 objects and no selection. One Undo and Save restored the original SHA-256.

## Next check

Choosing every object with a particular color by hand is slow in a detailed drawing. Test selecting other artwork by an enabled stroke or fill color, including gradient stops. Check that locked or hidden objects and disabled colors are excluded and that selection alone leaves the drawing and history unchanged. [Phase 078](PHASE-078.md) adds selection by paint color and tests exact matches and exclusions.

[Live protocol](LIVE.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
