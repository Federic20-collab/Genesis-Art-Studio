<!-- SPDX-License-Identifier: CC0-1.0 -->
# Building on Windows x64

Install [DMD for Windows](https://dlang.org/download.html). The complete distribution supplies the compiler, linker, Windows import libraries and D standard library. The build runs offline.

Open a terminal in the project folder and run

```text
dmd.exe -m64 -i=tools -run check.d
```

Open `build\Genesis Art Studio.exe` to draw. The same command builds the optional [assistant bridge](PHASE-009.md) as `build\studio-mcp.exe`. If you already configured a client, run `.\build\studio-mcp.exe --config --read-only` and update its Studio entry. Leave off `--read-only` for editing.

## Tested setup

On 14 December 2026 the full check ran on Windows 10 Home x64, build 19045, with DMD 2.112.0 and 2.114.0. For the current driver, see [D build verification](D-BUILD.md). The test process had only Windows folders and the selected DMD binaries on its search path. The test cleared the library and include search variables.

If the command cannot find DMD, run `where.exe dmd.exe` in a new shell. Check that the selected compiler belongs to a complete Windows installation. The D driver locates `lld-link.exe` beside `dmd.exe`, then resolves `lib64` and `lib64\mingw` relative to that directory. Both tested releases include LLD 9.0.0.

## What the build checks

- The [file register](../PROVENANCE.json), license markers and SHA-256 checksums cover the project sources, documentation and art.
- The editor, probe, native tests and Live fixture use DMD’s [BetterC mode](https://dlang.org/spec/betterc.html), explicit entry points and explicit Windows import libraries. The [startup module](../source/studio/platform/startup.d) supplies the floating-point marker and a byte comparison emitted by DMD 2.114. The editor imports nine Windows DLLs. [Phase 276](PHASE-276.md) sets and verifies an 8 MiB stack reserve for native BetterC targets. Windows grows the committed stack as needed.
- The bridge, sheet companion and bridge integration tests use the D runtime and Phobos supplied with DMD. They import KERNEL32, ADVAPI32, SHELL32, MSVCRT and UCRTBASE from Windows. The [sheet companion](PHASE-230.md) also uses Direct2D and OLE32 to render previews. Both companions share the editor’s document parser. The large MCP assertion driver skips the optimizer to keep local iteration practical. The editor and bridge still use optimization.
- Each target produces `build/<target>.imports.txt` and `build/<target>.dependencies.txt`. The D driver checks DMD’s import report against the listed project files and compiler headers. It allows Phobos only for the standard D targets. It reads each executable’s x64 PE import directory and compares the DLLs with that target’s list.
- The build uses reproducible linking and compares executable hashes before replacing a previous copy. Generated files and reports stay in `build/`. Run `dmd.exe -m64 -i=tools -run check.d --candidate` to leave the main editor executable and its build record untouched while Studio is open. Close active bridge clients before rebuilding the bridge. Run one build at a time.
- The [Windows probe](../tests/windows_probe.d) checks the desktop handle and a Direct2D factory. The editor uses DirectWrite for interface text, Segoe UI from Windows and Windows Imaging Component for PNG encoding. The document tests verify the complete exported SVG bytes and decode PNG pixels using Windows components.

The [Lagoon Variants sample](../art/eye-001/Lagoon-Variants.genart) and its [Amber Lift preset](../art/eye-001/Amber-Lift.gaslook) are tested together. The checks open the actual files, verify the seven-layer stack and 90-pixel wing difference, apply both choices and undo them. The checks verify documentation screenshots against their registered source, JPEG or PNG format, dimensions and SHA-256. The 0.289.0 captures show the [Neri painting](PAINT.md#neri-at-drawing-scale) and [block projection](PROJECTION.md).

## Test coverage by phase

The entries below record when each test was added. Tool counts in earlier entries describe those revisions. Studio 0.289.1 checks 89 Vector tools, including 17 read-only tools. The separate Paint mode has three inspection tools and one stroke tool.

[Phase 001](PHASE-001.md) covers navigation. [Phase 002](PHASE-002.md) and [Phase 003](PHASE-003.md) check cubic curves, closed shapes and paint using only KERNEL32.dll. [Phase 004](PHASE-004.md) checks saved documents, SVG structure, transparency, antialiasing and the colors of overlapping objects. Its tests use KERNEL32.dll, d2d1.dll and ole32.dll.

Phase 005 adds ADVAPI32.dll to the app for the pipe security descriptor, bringing the total to eight direct imports. The native eye test uses KERNEL32.dll, d2d1.dll and ole32.dll. The live protocol test uses only KERNEL32.dll. It runs synthetic requests in a temporary directory. The D driver runs both tests without connecting to any open user session. The [D client](../assistant/live.d) and MCP share one Windows pipe implementation. No additional runtime is distributed. See [Phase 005](PHASE-005.md).

[Phase 006](PHASE-006.md) adds an object test that uses only KERNEL32.dll. The Studio app now also imports GDI32.dll for the native search and rename fields, for a total of nine direct imports.

[Phase 007](PHASE-007.md) adds `recovery_tests`, using only KERNEL32.dll. It exercises local recovery using synthetic files inside its own build fixture. Successful runs leave that folder empty. The app keeps the same nine direct imports.

[Phase 008](PHASE-008.md) extends the object, document, Live and recovery tests. An opaque hidden rectangle covers the export fixture. The SVG path list and decoded PNG pixels must still match the three visible objects. A filled locked shape must remain visible. No new runtime or DLL is needed.

[Phase 009](PHASE-009.md) adds an isolated D Live session. Every build checks the compiled bridge on standard streams, then exercises the full tool catalog against a temporary drawing. The fixture reopens the saved file after each request. The checks work without an open user drawing, assistant client, model or account.

[Phase 010](PHASE-010.md) extends the bridge fixture to use the real renderer. Its direct dependencies are now KERNEL32.dll, d2d1.dll and ole32.dll, the same as the document test. The tests check scaled and cropped PNG pixels, ordered transfer and the MCP image result. The application adds no new imports.

[Phase 011](PHASE-011.md) adds `transform_tests` with KERNEL32.dll as its only direct dependency. The D compiler provides the sine and cosine intrinsics used for rotation.

[Phase 012](PHASE-012.md) adds `node_tests` using KERNEL32.dll.

[Phase 013](PHASE-013.md) adds `history_tests` with KERNEL32.dll as its only direct dependency. The tests exercise history retention, multiple wraps, branching and set transforms. No runtime library is added.

[Phase 014](PHASE-014.md) adds `selection_tests` using KERNEL32.dll. Multi-object selection, framing, history, gesture cancellation, duplication, deletion and order use the platform-independent editor. At this phase, five tools allowed inspection. Phase 019 adds palette inspection as the sixth.

[Phase 015](PHASE-015.md) adds `group_tests` with KERNEL32.dll as its only direct dependency. The document tests now check drawing formats 1–3 and escaped SVG group attributes. The eye test renders Lagoon before and after grouping and compares PNG bytes in memory.

[Phase 016](PHASE-016.md) adds `opacity_tests` using KERNEL32.dll. The document tests cover formats 1–4, SVG paint attributes and the PNG colors and alpha of overlapping fills, a shape outline and an open stroke. The bridge test at that phase covered 21 tools.

[Phase 017](PHASE-017.md) adds `gradient_tests` using KERNEL32.dll. The existing Direct2D interface now includes gradient stops and brushes. The app has the same nine direct Windows imports. File tests cover formats 1–5, linear and radial PNG pixels, a magnified crop and SVG gradient references. The bridge test at that phase covered 22 tools.

[Phase 018](PHASE-018.md) adds `stop_tests` using KERNEL32.dll. Document and export checks cover formats 1–6, a full 512-shape drawing with eight stops per gradient, SVG opacity and raster samples including overlapping alpha settings. The bridge test at that phase covered 23 tools. The application adds no Windows imports.

[Phase 019](PHASE-019.md) adds `preset_tests` using KERNEL32.dll. The test opens two independent readers on an isolated palette in the build directory, checks stale writes and reopens the saved presets. The bridge test exercises 25 tools, including palette inspection and application. The editor keeps the same nine direct Windows imports.

[Phase 020](PHASE-020.md) adds `sample_tests` for transparent and white pixels, overlapping and hidden artwork, page limits, zoom, gradient stops and Undo. The bridge tests cover seven inspection tools and twenty editing tools. The editor keeps its nine direct Windows imports.

[Phase 021](PHASE-021.md) adds `mirror_tests` for reflection, invalid guides, isolated previews, group names, IDs, Undo, document round trips and the 512-object limit. Live and bridge checks cover the source-to-copy ID map and failures that must leave the saved file unchanged. The bridge now has seven inspection tools and twenty-one editing tools.

[Phase 022](PHASE-022.md) adds `pencil_tests` for freehand strokes, precise endpoints, long traces, cancellation, page bounds, grouping and save compatibility. The bridge checks seven inspection tools and twenty-two editing tools.

[Phase 023](PHASE-023.md) adds version 7 round trips, shared opacity and independent copy tests. The export checks measure alpha at a line, a shared corner, two separate curves and an overlap with unequal opacity. They also verify a 3× white preview and individual SVG path IDs inside an opacity group. The bridge now has seven inspection tools and twenty-three editing tools. No extra DLL imports are required.

[Phase 024](PHASE-024.md) extends Pencil tests with a 41-point synthetic jitter trace, matching on-screen curves at two display scales and preview-to-commit comparisons. Live and MCP checks cover the optional stabilizer on the existing Pencil command. The tool count remains 30.

[Phase 025](PHASE-025.md) adds `eraser_tests` for circular taps, continuous cuts, curve geometry, protected objects, repeated passes, display scaling and atomic Undo. Document tests check format 8 and pixels at a cut. Live and bridge tests exercise explicit targets, surviving IDs and rejected edits. The bridge now has seven inspection tools and twenty-four editing tools.

[Phase 026](PHASE-026.md) adds `pressure_tests` for Windows pen packet conversion, buffered samples, fitting, the pressure graph, Undo and erasing. Document tests cover format 9 and rendered ink thickness. The native input path uses User32 from Windows. The tests use synthetic samples and do not require a physical tablet. MCP now has seven inspection tools and twenty-five editing tools.

[Phase 027](PHASE-027.md) adds `brush_tests` for preset transfer, pressure, Undo, startup defaults, persistent slots and malformed or changed files. Each run uses a temporary folder. Live and MCP tests verify slot inspection, new strokes and applying a brush to a target curve. The bridge now has eight inspection tools and twenty-seven editing tools.

[Phase 028](PHASE-028.md) adds `workspace_tests` for symmetry controls, hit testing, guide placement and mirror copy across window sizes and DPI settings. It runs without opening a window. Pencil tests check the preview, geometry, pressure, history and page limits. Live and MCP tests verify saved pairs, crossing opacity and a 254-curve reply. The bridge tests use two successive clients on one private drawing to keep each suite within the normal call limit.

[Phase 029](PHASE-029.md) extends the same tests to radial control layout, custom centers, clockwise copies, pressure, Undo, shared opacity at the center, the 512-object boundary and saved radial edits. It uses the two existing assistant drawing tools and the editor's existing Windows imports.

[Phase 030](PHASE-030.md) checks all seven supported Kaleidoscope sector counts, mirrored control points, strokes along a mirror line, preview changes, pressure, Undo, the page limit and saved Live edits. The workspace tests check button spacing and guide changes with the Library open and closed. The assistant tests cover both drawing tools, including unsupported counts and saved curve IDs.

[Phase 031](PHASE-031.md) checks drawing formats 1–10, inherited layer visibility and locks, stable object order, Undo and Redo, saved Live inserts at different depths and recovery of a path on its original layer. The bridge checks layer edits against the saved stack.

[Phase 032](PHASE-032.md) checks format 11, round trips back to earlier formats and recovery of a partially transparent layer. The rendering checks compare PNG alpha on overlapping squares, shared coats and separate strokes against a cropped preview and inspect nested SVG groups. Workspace checks exercise short windows and the Library at 96, 144 and 192 DPI.

[Phase 033](PHASE-033.md) checks format 12 and compares Multiply and Screen against known RGB values. The checks include overlapping objects on the same layer, independent source and background alpha, empty areas, a Normal layer above both effects, white preview pixels and SVG isolation. The workspace test exercises the editor controls and samples the actual result through Windows Imaging Component.

[Phase 034](PHASE-034.md) adds format 13 round trips and malformed files, clips on empty layers, shared bases, reordering, Undo, recovery, locked masks and immediately saved Live edits. Rendering checks cover overlapping clipped colors, coverage over transparency and opaque artwork, a cropped white preview, PNG pixels and SVG mask references. Workspace and eraser checks exercise compact controls and contact with masked ink.

[Phase 035](PHASE-035.md) adds mask controls at 96, 144 and 192 DPI, format 14 validation, protected source curves, mask erasing, paired layer ordering, saved Live actions and mask recovery with an unfinished path. The export tests check both mask modes on a clipped stack, shared alpha, SVG filters and PNG colors on clear and white backgrounds.

[Phase 036](PHASE-036.md) checks format 15, inconsistent membership, folded search, header hit areas and compact layouts at 96, 144 and 192 DPI. The mask export tests run with the folder closed. Recovery restores a path on a mask inside a collapsed folder. The native Live and MCP checks cover all six folder actions and verify saved files.

[Phase 037](PHASE-037.md) adds format 16 checks, mixed visibility, protected mask pairs, adjacent folder moves, stable clipping bases and folder control hit areas. The recovery test keeps a moved hidden folder alongside an unfinished mask path. The native Live and MCP tests verify saved order, effective visibility and rejected edits.

[Phase 038](PHASE-038.md) checks drag thresholds, drop boundaries, scrolling in short windows, canceling a preview, masked pairs, clipping bases and folder moves. The workspace tests run at five widths and three display scales. The document and recovery tests cover stable IDs and single-step history. Native Live and MCP tests check all four direct ordering actions and invalid requests.

[Phase 039](PHASE-039.md) checks independent copies at the layer and object limits. The document tests include group and coat separation, ID wraparound, UTF-16 names and clipped artwork with two masks. Live and MCP verify ID mappings and rejection of invalid edits. Draft recovery restores a hidden copy beside an unfinished mask path.

[Phase 040](PHASE-040.md) checks [Amber Orbit](../art/orbit-001/Amber-Orbit.genart) in the editor model. The test verifies eight layer rows, three clips, two blend modes and the expected locks. It duplicates the Planet light folder, undoes the change, reopens the saved example and checks the exact file bytes. Both editor screenshots are 1266 × 853 JPEG captures of the Windows build. The register identifies the source drawing for each capture.

[Phase 041](PHASE-041.md) checks drawing format 17, all six canvas sizes and the original format restrictions. A portrait test checks SVG bounds, transparent PNG pixels and the eyedropper at Y = 1500. Recovery restores a path below Y = 1000. The bridge changes an empty drawing to portrait, previews it, saves a stroke and rejects resizing that would affect artwork.

[Phase 042](PHASE-042.md) tests format 18 from 1 × 1 through 3200 × 3200, rejects custom dimensions in format 17 and checks an odd-sized portrait draft. For 1537 × 911 the tests check the last PNG pixel, the SVG viewBox, half-pixel guide centers, the 769 × 456 default assistant preview and a one-pixel crop.

[Phase 043](PHASE-043.md) checks all nine resize anchors and a one-step round trip through history. Tests move a masked gradient, sample corresponding pixels, reopen a resized drawing and compare file bytes after Undo. Live checks cover stale revisions, locks, invalid anchors and cropping. The bridge verifies exact file bytes after a centered expansion and reduction.

[Phase 044](PHASE-044.md) exercises proportional fitting with extra space on either axis at all nine positions. Tests check pressure, taper, outline rounding and overflow, hidden objects, gradient endpoints, mask coverage, the page scale limits, exact Undo, Redo and interrupted-session recovery. The bridge fits a portrait drawing into a square, samples the shifted line, renders a PNG preview and compares file bytes after reversing the change.

[Phase 045](PHASE-045.md) checks all nine PNG placements and compares saved PNG bytes with the in-memory preview. Independent decoding checks transparent padding, strokes crossing page edges, hidden artwork, a fractional width, an enlarged line and a masked gradient. The D tests check the source drawing, Undo and Redo, preview transfer offsets and revision stability.

[Phase 046](PHASE-046.md) compares white PNG files with Live renders at native and fitted sizes. An independent PNG decoder checks all 6400 pixels of an 80 × 80 image against the transparent version over white, including fractional edge coverage. Other checks cover masked gradients, translucent Multiply and Screen, and returning to transparent output after a white preview.

[Phase 047](PHASE-047.md) builds the workspace test with `-version=WorkspaceTests`. The test draws the canvas to a Windows Imaging Component bitmap at 96, 144 and 192 DPI. It checks page boundaries, repeated cells, translucent paint, opaque Multiply strokes, zoom, pan and Clean view. It also checks sampling, saved document contents, history and identical transparent and white PNG bytes before and after toggling the grid. The test surface is excluded from the editor.

[Phase 048](PHASE-048.md) checks trimmed files against transparent PNGs decoded by Windows. The check finds the visible rectangle independently and compares every retained pixel, including a corner at alpha 1, white paint, gaps, masked gradients and blended layers. D tests check one-pixel and full-page exports, protection of existing files on empty output, identical Live renders and the dimensions on successive preview chunks.

[Phase 049](PHASE-049.md) exercises reverse drags, moves, corner resizing, cancelled gestures, zoom, pan and the region overlay at 96, 144 and 192 DPI. Tests also cover a replacement page, invalid rectangles, a one-pixel corner, a masked gradient, transparent and white crops, trimming, unchanged drawing bytes and pending Redo. The region files must match a Live crop at 100%. Independent PNG decoding checks the location and coverage of the visible stroke.

[Phase 050](PHASE-050.md) checks zero origins, malformed input, page limits, stale page dimensions and the numeric bounds button. Workspace checks apply the same iris rectangle at different zoom levels, preserve the frame on rejection and bring an offscreen corner pixel into view. To check the native controls, enter X 417, Y 185, width 640 and height 640 on Lagoon Prism. Verify that changing X to 961 disables Apply. Cancel and check that the original rectangle remains. Export the valid region and compare its bytes with a transparent Live preview at scale 100.

[Phase 051](PHASE-051.md) checks region recall at 96, 144 and 192 DPI, the footer control in a narrow window, cancellation, replacement, offscreen recall, same-size drawing resets, page changes and Undo and Redo. For a Windows check, export the Phase 050 iris, cancel a different frame and reuse the iris. Compare the two transparent PNGs. Open a drawing of the same size and check that recall is disabled.

[Phase 052](PHASE-052.md) compares scaled PNG files with Live renders, including a masked gradient at 2×. An independent PNG decoder checks that a five-pixel stroke at 2× covers exactly ten full rows, and verifies white paper, trimmed pixels and a 4× page corner. Workspace and protocol tests cover the 3200-pixel limit, a crop enlarged beyond the page dimensions, independent zoom, region reuse and scale resets.

[Phase 053](PHASE-053.md) checks exact width, exact height, half-pixel rounding, the minimum of one output pixel, invalid sizes and unchanged destination files. A separate PNG decoder checks two odd-aspect regions, the trim result, and a 1.5× mask and gradient. Live and assistant tests cover both dimensions, incompatible arguments and an oversized calculated side.

[Phase 054](PHASE-054.md) checks the Navigator at 96, 144 and 192 DPI with pixels from the workspace render target. It follows an unfinished stroke, Undo, Redo and a same-size document replacement. Tests cover panning, wheel zoom, a completely off-page view, a tall page beside Objects, temporary modes and identical PNG bytes before and after navigation.

[Phase 055](PHASE-055.md) checks the guide layout across every column count and head height, including odd and single-pixel pages. The workspace probe samples all four axes, shared levels, optional half steps and an opaque stroke above the guides at 96, 144 and 192 DPI. Tests also cover zoom, pan, Clean view, PNG framing, picking, drawing bytes and PNG equality.

[Phase 056](PHASE-056.md) checks increasing percentages, exact landmark positions, a six-point waist adjustment across the page, neighboring limits, label separation, cancellation and retention across visibility changes. Workspace probes compare actual pixels at three display scales and verify identical drawing and PNG output.

[Phase 057](PHASE-057.md) checks a complete four-column Live reply, hidden settings, invalid input, a paused session, fractional centers on an odd canvas and unchanged drawing bytes. The bridge exposes ten read-only tools. Tests exercise all 40 tools on the private fixture and verify a single request for each guide snapshot.

[Phase 058](PHASE-058.md) writes and reopens a named guide layout in the isolated preset tests. The D driver checks the stored fields separately. Tests compare a landmark on two page sizes and cover invalid heights, bad flags, old or unknown headers, truncation, duplicate or reordered fields, excess data, the 512-byte limit and preservation of an existing destination when settings are invalid.

[Phase 059](PHASE-059.md) partitions every page width from 1 through 3200 into one to four columns. Tests check adjacency, half-pixel ties, exact coverage, too few pixels, scale retention and the editing view after leaving framing. The workspace probe exercises three window widths at three display scales. The bridge passes the middle crop of a 1537 × 911 sheet directly to the preview tool.

[Phase 060](PHASE-060.md) checks forward and reverse jumps, wraparound, repeated full cycles, off-page recovery and single-column layouts. The workspace probe samples all three companion pointers on a four-view sheet at 96, 144 and 192 DPI. Tests also cover visibility, direct centering, temporary views and identical exports.

[Phase 061](PHASE-061.md) exercises fractional column centers, cubic extrema, custom landmarks, a gradient and a curve moving together, untouched neighbors, Undo and Redo, a repeated alignment, a locked member and a rejected off-page translation.

[Phase 062](PHASE-062.md) verifies a moved landmark on an unchanged revision, an unavailable column, fractional coordinates, locking, rejection outside the page, Undo, Redo and a repeated target. The D fixture checks all 41 MCP tools, including a one-request move of a curve and a gradient shape. Ten tools remain read-only.

[Phase 063](PHASE-063.md) opens a private, process-specific Windows pipe, holds its sole instance, checks timeout and cancellation and confirms that no bytes reached the server. The normal assistant checks still exercise all 41 tools.

[Phase 064](PHASE-064.md) tests fractional translation on a 1601-pixel page, independent groups, gradient handles, two layers, a control point outside the source, a return copy, document round-trip, Undo and Redo. A selection across a divider or beyond the object limit produces no copy.

[Phase 065](PHASE-065.md) checks a new guide layout at the same revision, wrong and unavailable views, malformed requests, a locked source, an old revision, a saved fractional translation, independent follow-up edits and Undo. The MCP fixture covers 42 tools in total with the same ten available in read-only mode.

[Phase 066](PHASE-066.md) tests linear and radial reversal together, endpoint alpha, interior opacity and positions, the symmetric no-op, mixed and locked selections, one Undo, saved records, double reversal and all 43 MCP tools.

[Phase 067](PHASE-067.md) checks radial-to-linear stop transfer, distinct axes, different fill strengths, an unchanged source, Undo, hidden and locked objects, mixed fills, replay and the one-request assistant edit. The suite exercises all 44 tools.

[Phase 068](PHASE-068.md) verifies a shared axis at 200% zoom, off-page handles, the three-unit screen threshold, canceled gestures, invalid and coincident endpoints, unchanged palettes, Undo, Redo and saved records. The D assistant suite tests all 45 tools.

[Phase 069](PHASE-069.md) checks individual and multiple selection framing, an inserted path, movement, hiding, deletion, a change of order, rejection, a file replacement, mismatched page sizes and unchanged history. The tests verify that unaffected neighbors stay out of the frame.

[Phase 070](PHASE-070.md) checks Follow at 150% display scaling with a toolbar offset. Cases include empty changes, first focus, nearby edits, distant edits, a large new area and a mismatched page. Camera tests also check preserved selection, revision and Undo.

[Phase 071](PHASE-071.md) checks paired canvas pixels at 96, 144 and 192 DPI with vector and Multiply scenes. Tests cover panning, zooming, column wrap, a replacement scene, Objects controls, narrow windows, preview and region transitions, history and identical exported PNG bytes.

[Phase 072](PHASE-072.md) checks the pinned reference and actual rendered colors at three display scales. Tests cover invalid choices, automatic fallback, a layout with fewer columns, new drawings, a closed pane, narrow windows, preview and region export.

[Phase 073](PHASE-073.md) checks grayscale pixels for overlapping red and green paint in Multiply and Screen, a translucent blue stroke over white, a clear area, the Navigator and both comparison panes. Checks include Clean view, returning to color, sampled RGB, stable revision, serialized drawing data and byte-for-byte identical PNG output.

[Phase 074](PHASE-074.md) checks grayscale and default color previews on the same revision, including fitted output, an exact-width crop, trimming, multiple chunks, read-only discovery and rejection of malformed suffixes and invalid types.

[Phase 075](PHASE-075.md) compares the same location in color and grayscale through camera movement and a replacement scene at three display scales. Tests cover a single column, fitted and zoomed views, swapping sides, returning from Clean view and both Multiply and Screen layering.

[Phase 076](PHASE-076.md) checks exact channel rounding, mixed solid and gradient objects, transparent stops, disabled paint, locks, mask protection, repeated preview, cancellation, unchanged colors, selection retention, Undo and Redo. A rendered reference test checks a temporary darkening and cancellation at three display scales.

[Phase 077](PHASE-077.md) checks 46 MCP tools. Tone tests cover the original layer and gradient settings, exact colors, one request, atomic rejection of bad targets and percentages, a saved set, unchanged results, a stale revision and Undo.

[Phase 078](PHASE-078.md) checks exact RGB matching, primary selection, interior and end stops on the same shape, zero opacity, similar colors, a missing color, disabled paint, hidden or locked rows and mask protection. Selection tests compare all original objects, revision and Undo.

[Phase 079](PHASE-079.md) checks 512 ten-digit IDs in a single Live reply, duplicate gradient stops, the pause gate, invalid channels and color spelling. The bridge verifies empty and nonempty results, transparent stops, unchanged selection and validation before transport. Eleven tools are available in read-only mode.

[Phase 080](PHASE-080.md) checks hex input, two channels, disabled paint, repeated stops, transparent stops, unchanged handles, the active search color and selection, preview pixels at multiple scales, cancellation, Undo and Redo. The Lagoon Prism regression replaces nine fills, compares every object and undoes the change.

[Phase 081](PHASE-081.md) checks invalid, stale, paused, locked, masked, duplicate and mismatched targets, repeated gradient colors, unchanged opacities, one save, Undo and Redo. MCP changes a shared middle stop on two gradient kinds and checks nearby stops. The eleven read-only tools remain available separately.

[Phase 082](PHASE-082.md) checks a copy and reopens it with matching drawing data, then attempts a conflicting write with different content. The original bytes, selected object, history availability, revision and saved state must survive.

[Phase 083](PHASE-083.md) checks a second document with the same object ID and a different color. Pixel probes cover working and reference views at three display scales, navigation, grayscale and an incoming edit. Further checks cover a smaller page, switching comparison modes, Clean view, Undo and identical exported PNG bytes.

[Phase 084](PHASE-084.md) checks the maximum 1,024 changes, object equivalence, positions after an insertion, both sides of a reorder and navigation in either direction. Separate workspace checks cover protected artwork, combined bounds, selection preservation, incoming edits, Undo and Redo.

[Phase 085](PHASE-085.md) checks review selection, open and closed paths in reverse order, independently changed shading, opacity, profile, width and a third untouched object. Ineligible, missing and out-of-page paths reject the selection. A repeated restore leaves history unchanged. One Undo and Redo cover the whole change.

[Phase 086](PHASE-086.md) opens the archive with the Windows .NET ZIP reader and decodes each PNG. It checks full height, fractional axes, both shared edges on a 103-pixel page, transparency, the layout, invalid page widths, saved state and refusal to overwrite. No extra runtime library is linked into Studio.

[Phase 087](PHASE-087.md) checks 16 vertex positions, face and UV indices, material and opacity texture filenames, fractional placement and unchanged drawing data. The optional isolated Blender import is separate from the DMD build. No modeling application or external library is linked or distributed.

[Phase 088](PHASE-088.md) validates whole millimeter input, rejects invalid heights before writing an archive and measures all four planes at 1,725 mm. The independent ZIP check compares each model landmark with the JSON pixel level and the meters-per-pixel conversion.

[Phase 089](PHASE-089.md) checks names, vertex counts, shared centers, arm lengths, elevations, edge indices and the absence of faces and materials in `Landmarks.obj`. A separate offline Blender check covers import alongside the planes.

[Phase 090](PHASE-090.md) validates the 2D and 3D origin records with an independent .NET SHA-256 check over every uncompressed payload. The document tests now link the same `advapi32` library the editor already uses. DMD supplies the import library.

[Phase 091](PHASE-091.md) checks distant control points, curved paths reaching into a crop, wide strokes, reveal and hide masks and a clipped child at an exact 1.5× scale. The phase guide records a local comparison against the previous build.

[Phase 092](PHASE-092.md) checks default and custom face levels on odd page sizes and verifies exact guide colors on all four columns and both panes at 96, 144 and 192 DPI. Clean view, region selection, the eyedropper and exported pixels remain independent.

[Phase 093](PHASE-093.md) round-trips custom visible and hidden face settings, verifies byte-compatible version 1 output, rejects malformed version 2 without replacing a valid preset, and checks nine named crosses in the 3D ZIP against independent calculations.

[Phase 094](PHASE-094.md) checks the three extra targets in the editor, Live and the D assistant bridge. Fixtures cover custom head proportions, synchronized gradient movement, Undo, strict input validation, visibility, stale positions and an odd-sized page.

[Phase 095](PHASE-095.md) checks front-only tick positions on three display scales, narrow pages, the two spacing limits, legacy layouts, failed reads, unchanged vertical coordinates and two current front eye positions on the D bridge.

[Phase 096](PHASE-096.md) tests variant switching with a reveal mask, clipped highlight, bypassed hide mask and unrelated locked content. Pixel checks, serialization, Undo, Redo, malformed requests, stale revisions and the assistant bridge exercise the same stack operation.

[Phase 097](PHASE-097.md) tests both directions, wrapping, three variants, starting on a mask or clip, undoing the active layer change, folder collapse, a hidden parent, locked masks, a paused connection and stable layer IDs through the assistant bridge.

[Phase 098](PHASE-098.md) checks two simultaneous folder choices, an untouched third folder, malformed input, conflicting choices, stale and locked requests, exact serialized state and one-step Undo. The assistant suite covers 49 tools, including the new writing tool, and keeps 11 tools in read-only mode.

[Phase 099](PHASE-099.md) checks exact `.gaslook` bytes, UTF-8 names, selective capture, stable IDs across reordering, renamed layers and folders, invalid files, stale saves, locked choices and one-step Undo and Redo. The D driver independently reads the expression from the temporary test folder.

[Phase 100](PHASE-100.md) checks a two-folder preview against Lagoon Variants, the two panes at three display scales, a protected target, a later paint edit, invalidated identities, repeated application and Undo. The reference buffer survives a rejected preview.

[Phase 101](PHASE-101.md) checks that a read-only expression preview differs from the original, matches the applied PNG byte for byte and leaves the original selection, file and revision intact.

[Phase 102](PHASE-102.md) exercises 50 tools. A private host accepts one expression review, rejects the next and verifies an untouched drawing. Workspace tests check both panes at three display scales and protect an existing comparison.

[Phase 103](PHASE-103.md) samples the separate buttons at the minimum split width at 96, 144 and 192 DPI. Test surfaces use a fresh fixed-size bitmap at each size and reject window-only resize operations.

[Phase 104](PHASE-104.md) saves one iris choice from a comparison with two eligible folders. The native test reloads it with two different wing positions. The build checks the exact file contents.

[Phase 105](PHASE-105.md) adds a [hidden native dialog test](../tests/expression_tests.d) for Compare and Apply availability, untouched folders, cancellation, one or eight choices, lock filtering and one-step Undo.

[Phase 106](PHASE-106.md) compares three native PNG modes with the applied result, verifies that an empty trim preserves an existing destination, and checks a 317 × 193 snapshot after the working page changes.

[Phase 107](PHASE-107.md) checks eleven hue angles, all 256 neutral grays, inactive paint, linear and radial stops, repeated previews and one-step Undo. The hidden dialog and renderer verify channel availability, angles, cancellation and actual pixel colors.

[Phase 108](PHASE-108.md) checks all 51 assistant tools. Live tests verify an atomic refusal for a mixed locked set, unchanged neutral colors and single-step Undo. The bridge checks both rotation directions on linear and radial gradients.

[Phase 109](PHASE-109.md) checks all 52 bridge tools, including a saturation round trip. Native tests cover neutral colors, both endpoints, gradients, inactive channels, Cancel and Undo. The renderer samples the actual preview at three display scales.

[Phase 110](PHASE-110.md) checks seven alignment modes, an off-curve handle, translated gradients, preserved selection, unchanged repeated alignment, Undo and Redo. The 53-tool bridge test includes a failed set that would move one path off the page.

[Phase 111](PHASE-111.md) checks both axes, fractional spacings, coincident centers, preserved endpoints and gradients, a failed move, Undo and Redo. The 54-tool bridge test includes reversed ID order and unchanged repeated spacing.

[Phase 112](PHASE-112.md) checks horizontal and vertical gaps with mixed dimensions, fractional steps, exact contact, crowded layouts and unchanged endpoints. The bridge verifies a 30-pixel gap on each side and a repeat request with no new edit.

[Phase 113](PHASE-113.md) checks three size modes on a cubic and a gradient shape, fixed centers, untouched objects and exact Undo. The bridge checks a horizontal line, zero height, a failed resize and a repeat request.

[Phase 114](PHASE-114.md) tests the native size controls, proportional scaling without display rounding, independent dimensions, invalid input, Cancel, Undo and saved assistant edits around a fractional center.

[Phase 115](PHASE-115.md) checks both endpoints, hidden and locked paths, translated handle limits and a hidden native dialog. Moving one upper-lid anchor in Lagoon A reproduced all 137 objects of Lagoon B in the preview and applied result. Undo restored Lagoon A.

[Phase 116](PHASE-116.md) tests incoming and outgoing controls on open and closed paths. The hidden dialog switches modes on the same negative coordinate, rejects an out-of-range partner and restores both handles with Undo.

[Phase 117](PHASE-117.md) checks three drag positions, the closing edge of a gradient shape, control priority, Cancel, Undo, Redo and handle limits. The bridge checks both path types and a forward and reverse bend with identical saved bytes.

[Phase 118](PHASE-118.md) adds `capacity_tests` with KERNEL32.dll. The test verifies comparison, selection and Live results and reports median timings. The document, history, symmetry and bridge checks cover the expanded limits, including a full-size saved Live edit.

[Phase 119](PHASE-119.md) renders a grid of 1,024 solid rectangles in memory. It checks the first and last colors after growth, grayscale, removal, buffer release and a fresh drawing. The test checks the row count in inactive panes and preserves the previous contents on an oversized request.

[Phase 120](PHASE-120.md) compares every byte of offscreen frames with and without viewport filtering, including selection highlights, two views, a wide curve and reveal and hide masks. The workspace test also prints software redraw timings.

[Phase 121](PHASE-121.md) compares the optimized picker against exhaustive sampling in 1,344 cases. The capacity test times one click through 1,023 hollow boxes onto a filled box using the editor picker.

[Phase 122](PHASE-122.md) cycles 1,024 overlapping shapes at 150% display scale, including wraparound in both directions. Document checks cover clipping and active masks. The workspace verifies locks, hidden rows, empty space and blocked gestures.

[Phase 123](PHASE-123.md) tests 24 directions, page edges, returning to free drawing mid-drag, Cancel and Undo. A separate path test checks a snapped corner, a dragged tangent and closing the shape at the first point.

[Phase 124](PHASE-124.md) moves a gradient shape with a line, switches axes and checks the page edge, Undo and Redo. Individual endpoint and vertex moves preserve their handles. The workspace also checks movement at 150% display scaling.

[Phase 125](PHASE-125.md) changes origins in mid-drag, limits centered shapes at the page edge and verifies a reversed circle, Cancel, Undo and Redo. A Direct2D test checks that the center marker disappears on release.

[Phase 126](PHASE-126.md) covers a full clipboard, failed transfers, primary selection, ID wraparound, active-layer placement, group and coat isolation, Undo and Redo. A document round trip verifies a pasted gradient and pressure curve.

[Phase 127](PHASE-127.md) cuts a nonconsecutive selection and a single object, verifies Undo and Redo and checks the clipboard after a locked cut. A 150% display test pastes onto a smaller canvas with both a centered and an edge-limited placement.

[Phase 128](PHASE-128.md) maps a radial gradient from a rectangle to a differently proportioned oval. It checks opacity and stops, partial taper ranges, pressure, unchanged IDs, cross-document use, no-op history and failure on a mixed set.

[Phase 129](PHASE-129.md) matches a gradient to 1,023 destinations in one Live request, reloads every object and undoes the transfer. MCP exercises mixed types, duplicate IDs, revision handling, unchanged results and a single write to two curves.

[Phase 130](PHASE-130.md) inspects native Windows menu items, key labels and disabled states without showing a window. The workspace checks run all seven editing and selection actions, including a moved pointer, a newly locked path and preview mode.

[Phase 131](PHASE-131.md) feeds a synthetic lift batch to the Pencil at 150% scaling. A peak in the middle and a lighter last contact survive fitting. The batch includes a cancelled contact, a hover, a different device and an unrelated pointer. One Undo clears the stroke.

[Phase 132](PHASE-132.md) round-trips 4,097 signed pixel positions at each of five display scales and checks centering after pointer movement with no history entry.

[Phase 133](PHASE-133.md) snaps box corners, curve ends and a three-anchor closed path. Pencil endpoints retain the original input. The toolbar check verifies that hiding the grid clears snapping.

[Phase 134](PHASE-134.md) moves a vertex pressed off-center, constrains it with Shift, drags an open endpoint and then moves a gradient box and a line as one selection. It checks click-only behavior, Cancel, Undo and right-edge limiting.

[Phase 135](PHASE-135.md) checks fixed grid placement at five zoom levels and a partial last cell. Native menu checks inspect the active interval. The workspace switches between fixed and adaptive spacing without editing the drawing.

[Phase 136](PHASE-136.md) draws a rounded box in reverse, checks the midpoint of a straight segment and of a quarter arc, then verifies Undo, Redo and a return to the plain Box tool.

[Phase 137](PHASE-137.md) constructs every polygon preset in reverse with Shift, compares vertex radii and straight edge midpoints and verifies Undo. The menu and workspace exercise shape selection and reset.

[Phase 138](PHASE-138.md) constructs all five star presets, verifies the center fill and each gap between rays, checks both radii, and undoes the result. The eight-point case uses the full sixteen nodes.

[Phase 139](PHASE-139.md) changes star count and depth under the square constraint, cancels and verifies the settings. It also checks the upper radius and side limits and one-step Undo.

[Phase 140](PHASE-140.md) rejects invalid counts, dimensions, out-of-page corners and unknown fields. Live saves and reloads a sixteen-node star and undoes it. MCP constructs a star and a reverse-drag rounded box with the default radius.

[Phase 141](PHASE-141.md) creates grouped, shared-coat lines, verifies distinct identities across batches and checks Undo and Redo. A copy reaching past the page leaves the document, history and next ID alone. A two-shape column exercises fixed spacing.

[Phase 142](PHASE-142.md) builds a 32 × 32 pattern and verifies all 1,024 IDs and anchor positions before Undo. A separate two-shape test covers automatic counts and fixed grids.

[Phase 143](PHASE-143.md) rotates a gradient through three exact quarter turns and undoes the result. A near-edge pivot fails atomically. The workspace test moves the pointer after opening the menu and checks the snapped pivot.

[Phase 144](PHASE-144.md) creates hidden native controls, enters a fractional leftward step and checks each change in the preview. It rejects a malformed value and an oversized grid, checks cancellation and compares the applied path to the preview before Undo.

[Phase 145](PHASE-145.md) fills all object slots from a high source ID in one Live request, verifies disk readback and Undo and rejects stale, paused and out-of-bounds requests. The MCP test checks returned IDs and geometry in both patterns.

[Phase 146](PHASE-146.md) examines two wide strokes through hidden Windows controls. It changes X, preserves a nine-decimal Y, switches the reference point, rejects an off-page placement and restores the original with Undo.

[Phase 147](PHASE-147.md) verifies read-only discovery, exact dimensions, center placement, multi-object upper-left placement, paused access, unchanged placement, stale revisions and page limits.

[Phase 148](PHASE-148.md) saves a selection with a gradient and a hidden unselected neighbor on a custom page. It reopens just the two chosen paths, protects an existing filename and checks the working selection, revision, dirty state and Undo.

[Phase 149](PHASE-149.md) rejects a layered input, inserts paths with colliding IDs twice, checks the geometry, gradient placement and next ID, and verifies the unchanged file and Undo after each insertion.

[Phase 150](PHASE-150.md) compares three PNG modes and SVG byte for byte with exports of a reopened selection. A visible, unselected path inside the selection bounds must stay out of all four files.

[Phase 151](PHASE-151.md) tests a sleeve mask and new layer on the [Mira example](MIRA.md), undo and redo, 64 rows at 2400 × 8192, copy and mask suffixes, the last pixel of an 8192-square page, native controls for 32 variant folders and long UTF-8 preset names.

[Phase 152](PHASE-152.md) checks the capacity report on the 559-object example and after adding a mask. It also checks read-only access, branching after history wrap, resetting a drawing and reverting a full history of one-pixel nudges. The capacity test prints warm median nudge time on 1,024 objects. Only correctness determines the result.

[Phase 153](PHASE-153.md) uses four original rectangles to test an overlap, a reveal mask and hidden artwork. It checks fitted margins, trimming, custom scales, stale images, read-only state, clipping, temporary expressions and a 100-path overlap across two responses. The suite also checks legacy preview framing.

[Phase 154](PHASE-154.md) checks separate composite and component maps, including hidden artwork and a mask. A synthetic scene has a four-pixel break, a covered section, an intended eight-pixel overlap and a vertical join. A cubic crosses the scan line three times. Tests verify the handles, reject stale or invalid requests and compare the file, status and history before and after read-only queries.

[Phase 155](PHASE-155.md) tests a two-anchor correction, paired PNGs, a separate protected cuff, an antialiased edge in another tile, stale requests, lock and busy states, a disk conflict, a blocked replacement, discard, retry, Undo and Redo. Workspace checks exercise both controls at narrow widths and verify the restored view.

[Phase 156](PHASE-156.md) adds two offscreen BetterC programs to the standard checks. Compare the same 1,024-object control in both programs before filling the larger one. Verify compact snapshots, selection, Undo and Redo at three batch sizes, software frame equality, guarded review, save, reopen, the 8 MiB boundary, a version 6 example and rollback. Timings are informational.

[Phase 157](PHASE-157.md) verifies the byte budget at both profile sizes, active and spare nodes, layer growth and shrinkage, retained revisions and memory released by branching or resetting. Only history and Live test hosts can inject allocation failure. They test a drag, a preserved Redo branch, rejected writes and external reload with retry. Both the native dialog and the optional assistant response report retained history storage.

[Phase 158](PHASE-158.md) runs the normal, wider and combined contour profiles in a temporary directory. They compare two halves of a cubic, raster tiles, gradient edits, PNG and SVG output, older readers, oversize saves and eviction of whole-drawing history. The dialog and Live tests cover empty and full gradients and optional response fields.

[Phase 159](PHASE-159.md) tests all 192 line widths, half-scale fitting of 269 outlines, PNG comparisons on three isolated paths, SVG width, draft and brush recovery and a 559-object Live page conflict. The harness verifies the original page, Top resize, Undo and Redo on a disposable working file.

[Phase 160](PHASE-160.md) tests a 16-joint standing pose, a bent elbow and knee, whole-body and individual movement, rejection at page edges, 32-step history, layouts 1–4, stale assistant moves and drawing isolation. The workspace probe exercises six window and DPI combinations, including actual handle and tracing pixels.

[Phase 161](PHASE-161.md) checks fixed-length pivots, a repeated aim, left, right and paired ankle pins, straight and collapsed limbs, exact Undo and cancellation, and rejection of an unreachable second leg. A 4096 × 8192 check repeats 256 pivot and pelvis pairs within 0.02 px of the starting lengths. The workspace probe samples the ankle markers at three DPI settings. The Live and assistant tests cover one-move constraints, active artist pins, stale revisions and drawing isolation.

[Phase 162](PHASE-162.md) checks both bend directions, an exactly straight leg, a nearly straight leg, 30° rejection and 45° acceptance, a wrist reach, fixed endpoints, 256 paired edits on a large page and exact Undo. The workspace probe exercises footer controls, state colors, keyboard-equivalent stepping and a folded right elbow at minimum test width. Live and bridge tests verify artist priority, revision changes, malformed rules and unchanged drawings.

[Phase 163](PHASE-163.md) tests both soles, a single standing foot, isolated heel and toe contact, no contact, a foot below the floor, off-page rollback, pinning and version 5 storage. The workspace probe samples the floor handle and support bar, moves paired marks, cancels and undoes gestures at three display scales. The 72nd assistant tool edits the ground guide and leaves the saved drawing unchanged.

[Phase 164](PHASE-164.md) checks two sets of shoulder, hip and torso measurements against all 16 expected joints on Weight Shift. The tests cover fixed ankles, unchanged contact, a pinned move using the new leg lengths, knee-rule rejection, an off-page arm, a collapsed axis, exact Undo and Redo, and a layout saved and measured at half size. Direct2D probes check the size buttons, readout background and support bar at two widths and three DPI settings. Live and bridge tests check one or several axes, malformed and stale edits, permissions and unchanged drawing bytes.

[Phase 165](PHASE-165.md) checks rib cage and pelvis projections for both builds, three directions on each silhouette, the original joints and foot contacts, single-step Undo, range rejection and half-size layout reuse. Version 6 is tested with and without feet. Truncated, malformed, mislabelled and future layouts leave the previous result intact. Direct2D probes check form controls and exposed outlines at two widths and three DPI settings. Live and bridge checks cover optional fields, duplicate inputs, write access, both revisions and unchanged drawing bytes.

[Phase 166](PHASE-166.md) compares 12 high, level and low projections against independent measurements of each front pole and three pairs of silhouette extrema. The tests keep joints, support and both form settings fixed. They cover Undo and Redo, version 7 with and without feet, half-size reuse, malformed input and a byte-identical return to version 6. Direct2D probes check viewpoint controls, horizon, outlines and support across six window and DPI combinations. Live and bridge checks cover partial changes, stale and invalid requests, view reset and unchanged drawing bytes.

[Phase 167](PHASE-167.md) checks five head configurations against independent landmark coordinates with six combinations of feet and torso settings. It covers head motion, half-size reuse, exact history, malformed files, version 8 and byte-identical return to earlier pose layouts. Direct2D probes test footer hit zones and both rendered eye centers on narrow and wide windows at 96, 144 and 192 DPI. Live and bridge checks exercise stale revisions, invalid fields, partial edits, no-ops, removal and unchanged drawing bytes.

[Phase 168](PHASE-168.md) checks ten projected points across five head and face configurations and six combinations of feet and forms. The reference uses independent longitude calculations. Tests cover both far-ear flags, movement, eye and body stability, Undo and Redo, half-size reuse, invalid input and version 9 round trips with byte-identical restoration of version 8. Direct2D probes cover Face controls and displayed landmarks at two window sizes and three display scales. The D bridge and Live tests check revision guards, coupled height limits, partial changes, removal and unchanged drawing bytes.

[Phase 169](PHASE-169.md) compares 960 projected points and visibility flags against independent matrix calculations. Eight poses run with twelve combinations of head, facial marks, feet and torso settings. Checks cover translation, visible landmark order, half size, rejected edits, Undo and Redo, version 10 and restoration of the original version 8 or 9 bytes. The display checks probe controls, both pitch limits, eye and nose pixels and the difference between near and hidden ears when tracing. A separate MCP client runs the pitch batch against the same Studio session and rechecks the pose after connection.

[Phase 170](PHASE-170.md) checks both wrists at three pairs of settings on each of seven prior layout versions. Compare 252 coordinates with an independent angle calculation and a half-size page. Verify exact wrist anchors, movement, collapsed forearms, Undo, rejected changes, version 11 save and reload, and recovery of the previous layout bytes after removal. The workspace tests hit every palm control and sample both painted knuckle centers at two widths and three DPIs. The bridge tests cover the new write tool and readback with and without a head.

[Phase 171](PHASE-171.md) compares 336 finger-base positions with independent polar coordinates before and after each wrist moves. The tests cover three spacing and angle combinations, seven underlying pose formats, proportional reuse, both orientations, invalid spacing, collapsed axes, exact history and version 12 save and reload. Removing the bases must reproduce version 11 bytes. The workspace tests sample all eight painted markers in edit and trace modes at two widths and three DPIs. The bridge tests check paired and single-hand edits with and without a head guide.

[Phase 172](PHASE-172.md) checks 336 fingertip positions and lengths before and after each wrist moves. Compare independent polar coordinates at full and half size across three settings and seven underlying pose layouts. Check both orientations, unequal lengths, intersecting segments with ordered tips, edits to palm width and base spacing, exact Undo and version 13 save and reload. Removing the finger guides must reproduce version 12 bytes. The workspace tests check painted lines and traced tips at two widths and three DPIs. The assistant tests cover revision checks, independent changes and readback with and without a head guide.

[Phase 173](PHASE-173.md) checks 1,008 projected positions and 1,008 segment lengths before and after wrist movement. Compare against independent rotations, half-size pages and mirrored hands. Check ordered tips with crossing middle segments, invalid settings, exact history, version 14 save and reload and restoration of version 13 bytes. Workspace tests sample all 16 joints in editing and tracing at two widths and three DPIs. The assistant tests verify both joint positions, separate turns and removal with and without a head guide.

[Phase 174](PHASE-174.md) checks independent free thumb coordinates and 96 pinch cases with wrist movement, mirrored hands, straight and bent fingers, fixed segment lengths and half-page scaling. Check version 15 round trips, legacy bytes, native controls and painted joints, stale revisions and both Live and MCP commands.

[Phase 175](PHASE-175.md) checks 48 hand projections per underlying test layout. Compare 2,448 anchors and 4,896 controls at half scale, verify knuckle rise, digit widths, wrist tangents, flips, motion, crowded bases and crossing rejection. Check layout 16 and exact version 15 recovery, controls at 96, 144 and 192 DPI, Undo and both assistant protocols.

[Phases 176–179](PHASE-179.md) check both card orders on mirrored straight and bent fingers, 16 reachable and 16 short thumbs, 20 shoe edge points at two scales and eight rolls. Check both floor levels, fixed pivots, leg lengths within 0.02 px, Plant, rejected edits and exact Undo. Test combined and separate version 17 records, version 16 recovery and the contact controls at 96, 144 and 192 DPI. Exercise the writable tool against the D Live fixture and confirm the read-only list stays at 16.

[Phases 180–181](PHASE-181.md) exercise a rigid frame and its inverse, a quarter turn of a cubic and a gradient-filled shape, selection scope, a locked neighbor, a collapsed axis, off-page geometry, stale inputs, drawing Undo and guide Undo. Check preview pixels and button hits at 618 and 1080 logical pixels across 96, 144 and 192 DPI with the offscreen workspace probes.

## Painting and materials checks

Studio 0.289.1 uses the [D driver](D-BUILD.md) for all 48 build targets, including comparison builds and fixtures. The paint checks cover journal replay, brushes, linked maps, masks, block projection, terrain export and checkpoint handoff. The local `--keyboard` check exercises the actual window with an isolated user profile. The release job runs the standalone launch check. Physical pen behavior, display differences and imports into a game engine still require separate testing.

## Windows downloads

The [release workflow](../.github/workflows/windows-release.yml) runs after changes land on `main`. It fetches that commit into a fresh Windows runner, checks the SHA-256 of the DMD 2.114.0 archive, then runs the full project build. The pinned digest comes from the archive verified with the [D release keyring](https://dlang.org/gpg_keys.html). Check the new release signature before changing the compiler pin.

The workflow compares the compiled editor with `build/BUILD.json`, then launches it in a folder containing only the executable. The test removes DMD from the process search path, waits for the window message loop, checks that the editor stays open and rejects runtime modules outside Windows. On success it publishes `Genesis-Art-Studio.exe` with a SHA-256 file in [Releases](https://github.com/Federic20-collab/Genesis-Art-Studio/releases). Each build has a numbered tag linked to its source. The [download link](https://github.com/Federic20-collab/Genesis-Art-Studio/releases/latest/download/Genesis-Art-Studio.exe) follows the latest successful release. A failed build never reaches publication. Maintainers can run the same workflow manually on `main`.

The executable is unsigned. To check a download, run `certutil.exe -hashfile Genesis-Art-Studio.exe SHA256` in its folder and compare with the matching release checksum. The assistant bridge is available from the source build.

## External components

The installed DMD license file and Win32 declaration headers identify the [Boost Software License 1.0](https://www.boost.org/LICENSE_1_0.txt). Project code uses [0BSD](../LICENSE). The original documentation, art and project records use [CC0-1.0](../LICENSE-CC0). The compiler, bundled tools, D libraries and Windows components retain their own terms. The repository contains no third-party toolchain or compiled binaries.

Before distributing any future binary, review its linked libraries, bundled files, origins and required notices. The checks cover resolved D import paths and direct DLLs. Transitive system dependencies, dynamically loaded code and future packages are outside these checks.

[Phases 182–189](PHASE-189.md) test fit ratios, rejected axes, both band ends, the midpoint, finite differences of the handle derivative, layer dependencies, selection recall and original view protection at six size and DPI combinations. The bridge checks both images, a rejected crop, stale tickets, discard, one-step acceptance and exact rendered output.

[Phases 190–199](PHASE-199.md) check interpolation, response, tapers, variation, gesture joins, the first and last samples at two simulated speeds, cuts, exact readback, invalid input and stale named brush saves. Test all seven control pages at three DPI settings and two window widths. Inspect a partial bridge edit and reset.

[Phases 200–209](PHASE-209.md) run the native dialog in a hidden window and exercise seven treatments at six angles, two positions and two feather settings. Validate gradient structure, repeatable seeds, Cancel, invalid inputs, one drawing Undo, locked neighbors and full group membership. Inspect linked edits, Bake and Flat over the bridge.

[Phases 210–219](PHASE-219.md) test seven attachment kinds, dialog validation, negative offsets, compression, gravity, local paint, inheritance and detachment. Insert a masked, clipped stack with name, layer, path and link collisions. Reject mismatched pages. Recover attached art and move the restored reference. Exercise the writable bridge against an independent Live drawing.

[Phases 220–229](PHASE-229.md) exercise comparisons on empty, masked, posed, shaded and densely overlapping drawings. Verify paired preview expiry, protected proposals, conflicting writes, recovery, new IDs, relative ordering and zero findings on a repeated read.

[Phases 230–239](PHASE-239.md) check a four-view sheet built from independent copies of Lagoon Variants. Exercise head drift, expression identity, two shared edits, a color override, an excluded view, stale metadata and native files, wrong parents and byte-exact rollback.

[Phases 240–249](PHASE-249.md) verify 2,048 objects on 128 rows, expression paging, unique copy names, full-ID Live requests, 8K output, accelerated viewport equivalence and recreated rendering resources. The spatial-index and higher-count storage probes are isolated.

[Phases 250–260](PHASE-260.md) verify scale, transparent families, stale inputs, incremental output and view orientation metadata in the DMD-only checks. The original background import used Blender 5.3.1. The current D exporter reopens and checks the four GLB files before installation. See [the projection check](PHASE-260.md).

[Phases 261–268](PHASE-268.md) exercise the isolated save interruption and recovery processes, history endurance, competing writes, pressure history and a full layer list at several simulated display scales. Separate hardware trials are still required.

[Phases 269–275](PHASE-275.md) exercise four-view expression changes, protected repeats, 200% crops and rejected rectangles with the existing study. Two separate local character trials are described in [the review](PHASE-275.md).

[Phases 276–280](PHASE-280.md) cover licenses, registered examples, 1,600 × 1,000 captures, an isolated source tree and standalone startup. The [release review](PHASE-280.md) identifies checks that require a separate workstation and an artist.
