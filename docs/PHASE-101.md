<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 101 · Preview an expression through Live

Ask an assistant to compare expressions while you keep drawing with the current one.

## Try it with Lagoon

Open a saved working copy of [Lagoon Variants](../art/eye-001/Lagoon-Variants.genart) and enable Live with **Ctrl+L**. Use the editor and bridge from the same build. Start the bridge with `--read-only` for inspection.

1. Ask for `studio_layers` and check the revision, folder names and base IDs. In the example, layers 3 and 6 give the amber iris and lifted wing.
2. Call `studio_preview` with both `revision` and `variants`. Replace 42 with the inspected revision. Leave both fields out for the ordinary preview.

```json
{"revision":42,"variants":[3,6],"output":{"width":640,"height":400}}
```

3. Compare the returned PNG with one rendered using the same output dimensions and no variant choices. The preview reports the requested IDs. The assistant sees the result, while Studio keeps the current drawing.

A writable client can later apply these choices with `studio_set_variants` and `{"revision":42,"layers":[3,6]}` if the artist wants that change. If the revision changed, inspect the layers and preview again.

## Live protocol

The equivalent single request is `preview-variants 42 2 3 6 fit 640 400 center transparent`. Use the usual [preview options and continuation requests](LIVE.md). Crops, exact dimensions, transparent trim and grayscale work in the temporary scene. The request accepts IDs only. It never opens a preset file.

Pick one independent base from each of up to eight visible folders. The same lock, clipping and folder rules apply as for [switching expressions](PHASE-098.md). Trying the active combination returns a normal preview. A stale revision, a paused session or invalid choices produce no new image.

## Verification

A private Live test checked paused, locked, malformed and stale requests, the original selection and the last Undo and Redo step. The bridge test rendered a stroke on a layer hidden by the trial expression. The read-only PNG differed from the current image and matched the later applied image byte for byte. The saved drawing and layer listing stayed unchanged until the explicit edit.

## Next check

Only the assistant sees this PNG. Let the artist review a proposed expression in the comparison pane without displacing an existing comparison or saving the drawing. [Phase 102](PHASE-102.md) adds a separate proposal command for review on the artist’s screen.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
