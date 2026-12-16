<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 041 · Canvas sizes

For a tall illustration, choose **File → New canvas size → Portrait**. Studio fits the whole page in the window. Press **N** to sketch and **Ctrl+S** to save. Opening the drawing again restores its dimensions. Press **F4** to see a clean preview.

| New drawing | Width × height in pixels |
| --- | --- |
| New · Ctrl+N | 1600 × 1000 |
| Portrait | 1000 × 1600 |
| Square | 1600 × 1600 |
| Full HD | 1920 × 1080 |
| Large landscape | 3200 × 2000 |
| Large portrait | 2000 × 3200 |

The five additional choices start fresh drawings. Save any current work when prompted. The page size stays fixed as you zoom and pan. **Ctrl+E** exports a transparent PNG at the selected size. **Ctrl+Shift+E** exports an SVG with matching dimensions and viewBox.

## Live and assistants

On an empty, saved drawing with Live enabled, use [studio_status](PHASE-009.md) to read the revision and canvas dimensions. Send `studio_canvas` with that revision and a supported `width` and `height`. For example, choose width 1000 and height 1600 for portrait. Use the returned revision for the first stroke. The [Live protocol](LIVE.md) accepts `REV canvas 1000 1600`.

Each size change saves immediately and can be undone in the editor. An unchanged size leaves the revision alone. Any existing object, even a hidden one, or a locked layer prevents the command. The default assistant preview shows the full page at half size. For a detailed area use a crop within the page. Before Phase 052 the scaled crop must fit the page dimensions. [Phase 052](PHASE-052.md) allows up to 3200 pixels per output side. The encoded Live PNG must fit in 8 MiB.

## Compatibility and checks

Keep Phase 041 or newer for drawings made with the additional presets. They use drawing format 17 with the page dimensions and the full layer table. The original size still uses formats 1–16 according to the features in use. Existing drawings need no conversion.

The offline checks exercise all six sizes, including zoom and pan, drawing near a far corner and reopening the saved data. They check a portrait export below the original page boundary, sample the same area, restore an unfinished path and make a saved edit through the assistant bridge.

## Limits

Custom dimensions and resizing existing artwork remain open. A different aspect ratio can move marks outside the page. Before adding resize, test how the artist chooses between expanding the page and scaling the drawing, including masks, gradients and stroke widths. The 512-object and 16-layer limits still apply. The large presets use four times as many pixels as the original page. Check rendering memory on layered drawings before raising either limit.

[Back to the guide](../README.md) · [Phase 040](PHASE-040.md)
