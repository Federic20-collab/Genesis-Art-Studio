<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 057 · Read the artist’s figure guides

Open a saved working copy in Studio 0.57.0 or newer. Show the [figure guides](PHASE-055.md) with **F7** or add [landmarks](PHASE-056.md) with **F8**. Turn on Live with **Ctrl+L**.

## Assistant tool

Call **studio_guides** with an empty object `{}`. The [assistant bridge](PHASE-009.md) includes this tool in read-only mode. All positions are in page pixels from the top left. Zoom, DPI and pointer position have no effect.

| Result | Meaning |
| --- | --- |
| `revision`, `canvas` | Current drawing revision and width and height in pixels |
| `visible`, `landmarksVisible` | Whether the sheet and the landmark overlay are active in the current view |
| `columns` | Ordered view names and each `centerX`. From [Phase 059](PHASE-059.md) each view also has a `crop` for `studio_preview`. |
| `heightInHeads`, `marginPercent`, `halfDivisions` | The artist’s proportions and preference for intermediate lines |
| `levels` | Head count and `y` for every half step from the top through the ground |
| `landmarks` | Shoulders, waist, hips and knees, each with a percentage and `y` |

For four views on a 1600 × 1000 page with 10% margins, the side column has center X 600. A waist mark at 44% has Y 452. An assistant can use those values to compare a selected anchor with the intended height.

Hidden settings remain available. Check visibility before treating them as active guides. Guide changes are independent of drawing history. Read again just before positioning an authorized edit, even when the revision matches. A read during a captured drag returns `paused`. The tool cannot move guides, edit objects or save a file.

## D command line and Live

From the project directory, run the following command.

```text
.\build\studio-mcp.exe --live guides
```

The [Live pipe](LIVE.md) accepts `guides` on a line by itself. A reply starts with `ok REV guides canvas WIDTH HEIGHT`. Next come `visible`, `columns`, `halves`, `margin`, `divisions` and `landmarks`, each followed by an integer. Flags use 0 or 1. The height is a count of half heads. After `axes` there is one X per column. After `levels` there are `halves + 1` Y values. Each of `shoulders`, `waist`, `hips` and `knees` has a percentage and a Y value. All of these values come from the same request.

## Windows verification

On 16 December 2026 the standalone editor opened a copy of Lagoon Prism with only Windows directories on PATH. The original command-line client and `studio-mcp.exe --read-only` both reported hidden guides and Waist at 38% (Y 394.4). After **F8** and a mouse drag, both reported visible guides and Waist at 44% (Y 447.2). The native window showed 44%. Both reads gave three columns, center X 800 for Side and 16 measurements from Y 60 to 940. The drawing revision, 137 objects, zero Live edits and working copy SHA-256 stayed unchanged. Live was switched off afterward.

## Next check

An artist currently has to enter proportions and landmarks again after closing Studio. Save and reopen a named layout independently of the drawing so the same settings can be used on pages of different sizes. Reject malformed files without changing the active layout or artwork. [Phase 058](PHASE-058.md) adds reusable layout files.

[Back to the guide](../README.md) · [Verification](TOOLCHAIN.md)
