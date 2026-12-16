<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 151 · Larger drawings and more layers

Give a character room to grow from a portrait into a full figure. The [Mira drawing tests](MIRA.md) reached the previous layer and height limits together.

## What changed

| Limit | Through Phase 150 | Phase 151 |
| --- | ---: | ---: |
| Layers including masks | 16 | 64 |
| Maximum canvas or PNG edge | 3200 px | 8192 px |
| Minimum zoom | 5% | 1% |
| Folders in a combined expression | 8 | 32 |
| Saved expression file | 4 KiB | 16 KiB |

Choose **File → New canvas size → Custom…** for a new page. To extend a drawing, use **File → Resize canvas…**. Keep the width unchanged, anchor at **Top** and leave scaling off. The space appears below the original artwork.

**Ctrl+Shift+M** opens Combine variants. Select one layer per folder. Use **Previous** and **Next** to move between pages of eight folders. **Compare** previews all selected choices. **Apply** commits them together for one Undo.

## Compatibility and cost

Use Studio 0.151.0 or later for files exceeding the old limits. Older readers reject larger counts or dimensions. The six presets, 1600 × 1000 default and existing file syntax are unchanged. Keep a separate copy before extending a drawing that must still work with an earlier editor.

The limit remains 1024 objects across the drawing and 16 anchors per closed path. A single 8192 × 8192 four-channel buffer occupies 256 MiB. Compositing, sampling and PNG encoding can need several buffers. Use a smaller preview or export a region on machines with limited memory. Live previews still have an 8 MiB encoded PNG budget.

## Checks

The [drawing test](../tests/eye_tests.d) runs on a copy of the 559-object study. It adds a shading layer and sleeve mask, extends the page, checks Undo and Redo and reopens the drawing at 64 layers. Refusing layer 65, another mask at capacity and a height of 8193 must leave the revision unchanged. Separate checks cover [copy and mask names](../tests/document_tests.d), [variant pages](../tests/expression_tests.d), [preset storage](../tests/preset_tests.d) and [assistant requests](../tests/mcp_tests.d).

## Next check

Before committing to detailed clothing in T003, test a full-height silhouette at the original scale on a copy. Measure remaining object capacity, path complexity and drawing responsiveness with the extra layers. [Phase 152](PHASE-152.md) adds a drawing capacity report and reduces copying when Undo history fills.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
