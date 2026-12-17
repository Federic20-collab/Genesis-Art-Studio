<!-- SPDX-License-Identifier: CC0-1.0 -->
# Drawing tests with Mira

Mira is an original courier character drawn with Studio's editable paths. Both examples are available under [CC0 1.0](../LICENSE-CC0). Use **File → Save as** for experiments.

| Study | Page | Objects | Layers |
| --- | ---: | ---: | ---: |
| [T001 · Portrait](../art/mira-001/Mira-Portrait.genart) | 1600 × 1920 | 308 | 13 |
| [T002 · Waist-up courier](../art/mira-001/Mira.genart) | 2400 × 3200 | 559 | 16 |

The portrait established the face, palette and hair. The second drawing extended the costume, added a mail satchel and tested a hand holding a letter. The grip was revised once. All 116 paths in Skin, Face and Eyes retained their paint and geometry after moving the portrait 400 pixels right and 96 pixels down.

![The waist-up drawing with an additional shadow layer and sleeve mask.](Studio-280-Mira.jpg)

## Reproduce the Phase 151 check

1. Open a copy of the waist-up study. Press **Shift+F3**, click **+ New** and name the layer **Coat shadows** with **F2**.
2. Select **Raised sleeve** and click **+ Mask**. The Phase 280 screenshot shows this point, with 18 of 128 slots used. The downloadable original keeps its 16 layers.
3. Choose **File → Resize canvas…**. Use **2400 × 8192**, anchor at **Top** and keep scaling off. Press **F** to see the blank space below the figure.
4. Undo three times to return to the opening drawing. Redo the edits, save under a different name and reopen.

The [automated test](../tests/eye_tests.d) checks every path, allowing the new sleeve mask binding. It then adds empty layers through row 128, rejects overflow and compares the reopened result. A separate local export check used the same 559 paths on an 8192 × 8192 page, saved and reopened the native file, rendered a PNG and checked the SVG dimensions. This verifies the page boundary with sparse artwork. The [dense 8K check](PHASE-248.md) covers a separate 2,048-object grid. More complex paintings can have different costs.

## Findings from the drawings

| Finding | What happened | Status |
| --- | --- | --- |
| F01 · Layer space | The old 16-row ceiling forced the hand and letter to share a layer. The sleeve had no room for a mask. | Retested in [Phase 151](PHASE-151.md). Both additions fit. |
| F02 · Closed contours | A sleeve fold needed a seventeenth anchor. Simplifying one corner kept it editable. | Open. Check how often clothing and fingers require extra splits. |
| F03 · Height | 3200 pixels left no room below the figure at its current scale. | Retested in Phase 151. Extending to 8192 preserves the original coordinates. |
| F04 · Fine outlines | In a half-size fit, 112 of 269 outlines rounded up by half a pixel. | Open. Compare lashes, hands and stitching at final size. |
| A01 · Hand and letter | The first grip looked stiff. Revising the hand added 32 paths and left 492 other paths unchanged. | Art review remains open. Check grip, wrist and contact from other angles. |

T002 used 559 of 1,024 objects in the original test. [Studio 0.249.0](PHASE-241.md) leaves 1,489 of 2,048 slots for the same drawing. The two examples and the capacity checks do not establish tablet latency or long-session reliability.

[Back to Studio](../README.md) · [User guide](GUIDE.md)
