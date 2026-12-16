<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 154 · Compare isolated artwork and check a seam

Use a read-only local assistant to compare a path, group, layer or mask with the whole drawing. A separate seam check measures two paths along one row or column of pixels. It reports the evidence without changing the drawing.

## Compare a component with the drawing

Use matching Phase 154 or newer editor and [bridge](PHASE-009.md) builds. Work on a copy with Live enabled. Ask for `studio_status`, `studio_objects` and `studio_layers` to find the current revision and IDs. The examples below use revision 42 and sample IDs. Substitute your own.

1. Call `studio_preview` on a crop with a transparent background. Keep its PNG, revision and `mapping.previewId`.
2. Call it again with the same framing, the revision and an `isolate` choice. Keep the same background and omit trim to make the two PNGs line up.
3. Use [studio_inspect_pixel](PHASE-153.md) on either image. Each uses its own preview ID and zero-based PNG coordinates. With different crops or trim, compare the returned document positions.

```json
{"crop":{"x":30,"y":50,"width":190,"height":140},"scale":200,"background":"transparent"}
```

```json
{"crop":{"x":30,"y":50,"width":190,"height":140},"scale":200,"background":"transparent","revision":42,"isolate":{"kind":"group","id":1}}
```

| Isolate kind | ID to supply | Raw artwork returned |
| --- | --- | --- |
| `path` | Object ID | The visible path, including a single mask path if selected by ID. |
| `group` | Member object ID | Visible artwork with the same group name, excluding mask rows. |
| `layer` | Artwork row ID | Visible paths on the chosen row. |
| `mask` | Mask row ID | Visible mask ink before hide or reveal is applied. |

Raw components retain their path geometry, colors, gradients, paint opacity and order. The preview ignores row opacity, blending, clipping and masking. This lets you inspect artwork that the composite obscures. Hidden paths and hidden rows are excluded. Use `studio_get` and `studio_layers` to inspect original effects. Unavailable or empty components return an error. An isolated preview defaults to transparent. Expression alternatives and isolation are separate operations.

A new isolated image replaces the previous isolated map. An ordinary or expression preview replaces the composite map. A drawing change or Live restart expires both. Studio keeps the two mappings and rebuilds the component on demand. The client keeps the images.

## Check the join

Call `studio_check_seam` with two distinct visible artwork IDs. Choose a line that crosses both shapes at the join. Coordinates are native document pixel indices. A horizontal check proceeds right and a vertical check proceeds down. The length includes the starting pixel and must fit the page.

```json
{"revision":42,"ids":[1,2],"x":30,"y":95,"axis":"horizontal","length":190,"intent":"touch"}
```

The example scans at y = 95.5. If the first panel paints columns 40 through 89 and the second paints 94 through 149, the measured gap is `[90,94)`. The upper edge is excluded. Four columns separate the panels. The composite can still be opaque there if another path covers the gap.

- **Observed** is `gap`, `touch`, `overlap` or `unresolved`. The two isolated paint spans count nonzero alpha. A missing span or several separate runs on either path gives an unresolved result.
- **Assessment** compares the observation with the supplied intent. The choices are `as-expected`, `mismatch` and `review`. Unknown intent, partial coverage, layer effects and ambiguous geometry call for review. A mismatch alone cannot establish artistic intent.
- **Composite** counts transparent, opaque and partially covered pixels in the reported interval before paper. It uses the whole scan for an unresolved result. At a touching boundary the interval is empty.
- **Paths** include IDs, layer and group, exact path bounds excluding stroke width, run counts, paint spans and intersections with the pixel-center line. Each crossing includes a zero-based edge, cubic parameter, point, anchors and control handles. An open stroke uses its centerline. A coincident edge has no unique crossing.

This is a local check at native pixel resolution. It does not determine the global distance between two contours or detect all defects in a drawing. Inspect nearby lines and magnified previews when the edge is curved or partly transparent. Neither tool saves edits.

## Live and verification

The [Live protocol](LIVE.md) accepts `preview-isolate REV KIND ID OPTIONS…` using the mapped preview options. `check-seam REV A B X Y AXIS LENGTH` returns `ok REV seam RELATION LO HI EMPTY OPAQUE` followed by two records, each `ID RUNS FIRST AFTER PARTIAL LEFT TOP RIGHT BOTTOM`. FIRST and AFTER are zero when there is no coverage. PARTIAL is 1 if any covered pixel has intermediate alpha. The bridge reads both objects at the same revision to calculate the crossings and assess intent.

The [assistant tests](../tests/mcp_tests.d) compare a raw path against a reveal mask, retain both maps, measure a covered and uncovered gap, recognize a declared overlap and test a vertical touch. A curved outline produces multiple runs and requires review. [Live tests](../tests/live_tests.d) cover malformed requests, paused sessions and stale revisions. All samples are original synthetic geometry. No external model is needed.

## Next check

Try a reversible local proposal on a small sample. Verify that a stale proposal or a change outside the allowed paths cannot overwrite protected artwork. [Phase 155](PHASE-155.md) adds a guarded comparison and one reversible save for a reviewed correction.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
