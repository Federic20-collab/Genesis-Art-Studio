<!-- SPDX-License-Identifier: CC0-1.0 -->
# Genesis Art Studio architecture

Studio 0.289.1 starts in [Paint](PAINT.md). The [desktop](../source/studio/desktop.d) keeps separate Paint and Materials documents. Both use a [tiled raster engine](../source/studio/raster.d), a [checksummed journal](../source/studio/paintfile.d) and [scoped client requests](../source/studio/paintlive.d). The same engine handles brush samples from the artist and authorized Live strokes. [Layer effects](FINISH.md), [material channels](MATERIALS.md), [terrain](TERRAIN.md) and [projection](PROJECTION.md) share that history. A [task checkpoint](HANDOFF.md) stores the journal and editing context for a new working copy.

## Vector and Figure architecture

The vector editor stores editable vector paths and a layer stack in a versioned drawing. Navigation, comparison panes and reference guides stay separate from the artwork. Manual edits and accepted Live operations share the editor's undo history.

Phase 159 reads drawing formats 1–19. Figure layouts (`.gasguides`) and saved expressions (`.gaslook`) are separate files. The [artist’s guide](GUIDE.md) covers the controls. The sections below describe the implementation and how it evolved.

## Boundaries

| Part | Responsibility |
| --- | --- |
| Document | Store paths in drawing order with stable IDs, readable names, cubic anchors, handles, width values and solid colors. Use double precision in document units. |
| Editor | Select the topmost matching stroke and retain its stable ID. Preview a drag, then record one undoable change when the pointer is released. Cancel restores the original values. |
| View | Keep zoom, pan and screen scale outside the document. Convert pointer positions through the inverse view transform. |
| Windows host | Own the window, message loop, pointer input and DPI changes. Pass document edits to the editor. |
| Renderer | Convert paths to Direct2D geometry at draw time. Rebuild device resources from the document after a lost render target. |
| Storage and export | Write and validate versioned UTF-8 drawings. Preserve editable centerlines in the project file. Derive outlines for SVG and transparent PNG. |

## Vector implementation

[The Windows host](../source/app.d) owns one top-level window and one UI thread. It captures mouse drags and forwards input in client coordinates. The [view](../source/studio/view.d) is independent of Windows. It stores the document coordinate at the center of the viewport, a physical pixel zoom factor, and the monitor scale. [Phase 041](PHASE-041.md) stores the page size in the document's layer stack. A new drawing defaults to 1600 × 1000. Editing, history, file parsing, rendering and recovery use the page of the drawing they operate on. Changing dimensions refits both the editing view and any active preview. Formats 1–16 require 1600 × 1000. Format 17 includes the full layer table and accepts only the original six page sizes. [Phase 042](PHASE-042.md) adds format 18 with the same layer table and custom dimensions. [Phase 151](PHASE-151.md) increases the accepted range from 1–3200 to 1–8192 pixels on each side. The writer keeps the earliest compatible format for every drawing.

[Phase 043](PHASE-043.md) shares one resize operation between the editor and Live. The fixed point chooses a factor of 0, 0.5 or 1 for each dimension. Multiply each size change by that factor to find the translation. A private candidate holds all translated paths and gradient endpoints. The editor records the stack, page, selection and changed strokes in one history step. Live saves its validated candidate before applying the same history step.

For a reduction, the check includes cubic extrema, half the full outline width and the miter tips of closed paths, bounded by the renderer's join limit. The old page clips the protected bounds so an existing bleed can remain against the same edge. Hidden objects and masks participate. A lock blocks a size change. A repeated size produces no history entry.

[Phase 044](PHASE-044.md) adds an optional proportional fit. The smaller of the two destination-to-source ratios scales both axes. The anchor distributes the space left after scaling. CanvasFit retains the ratio as two integers to round outline widths exactly. Disabled outlines keep their stored width. The page limits bound the ratio from 1/8192 to 8192. Interactive transforms keep their own scale limits. Both paths share the same Bézier, gradient and coordinate validation. A fit maps the entire old page into the new one, so only a resize at the original scale needs the crop test.

The native Custom dialog uses a Win32 template built at compile time. Dimensions stay local to the dialog until Create. The editor then asks about unsaved work before replacing the document. An odd canvas has a half-pixel center coordinate on the odd axis. Guide placement preserves this fraction when centering, nudging or reflecting a copy.

The [workspace](../source/studio/workspace.d) draws the toolbar, a clipped viewport, a palette and a status bar. It uses original minimal D bindings for Direct2D and DirectWrite. The renderer reuses a brush and text formats. It resizes the window target as needed and retries once with a fresh target and brush if Direct2D reports device loss. A failed default target creation triggers a software fallback.

The platform-independent [stroke model](../source/studio/curves.d) stores the session ID, style and geometry. Open curves use two endpoints and two controls. A nonempty [contour](../source/studio/contour.d) supplies the geometry for a closed shape. Each of its 2–16 anchors has an incoming and outgoing cubic control. Boxes and ovals start with four anchors. Closing an open curve preserves the original cubic and adds a straight return segment. The [editor](../source/studio/editor.d) converts the pointer through the view's inverse transform and picks from the top of the drawing order. A selection stores membership and its primary row in the current drawing order. Insertion and removal restore order and retain IDs on undo and redo. One drag produces one reversible change. A canceled gesture restores its original state.

The [palette](../source/studio/palette.d) stores two 24-bit RGB values with independent opacity percentages and visibility flags. Hiding one color preserves its value and opacity. An open curve uses its stroke channel. The host converts between RGB and Windows COLORREF only at the color dialog boundary. A path under construction lives in the editor until committed. Completed shapes and open strokes share the same 1,024 object slots, IDs, stacking order and a history of up to 128 edits.

The [outline renderer](../source/studio/ink.d) derives an open stroke's outline from arc-length samples. Width is evaluated along the stroke and offsets are applied along the local normal. The renderer closes non-tapered ends with rounded caps. It caches the Direct2D path in document units until the stroke or required sampling density changes. The view transform applies zoom and pan. The page clips ink, while handles can extend onto the surrounding workspace.

For closed shapes, the renderer builds a Direct2D path from cubic segments, fills the interior with the even-odd rule and draws the optional constant-width stroke over the fill. Picking rejects distant objects using their control bounds, then samples edges at a density based on size and zoom. Interior tests use crossing parity only when fill is enabled. A hollow interior lets a pointer reach objects underneath.

## Drawing files and export

The [document codec](../source/studio/document.d) encodes the drawing in stacking order. A positive integer ID identifies each object even after renaming or moving it. Each committed edit has a revision number. Undo and redo restore the corresponding revision, so returning to the saved revision clears the unsaved indicator. A new edit after undo receives a fresh number. Opening a document resets the history and fits the page.

The [file commands](../source/studio/platform/dialogs.d) use [Windows file operations](../source/studio/platform/files.d) to load into temporary storage, then install a fully validated drawing in the editor. The saved input bytes are retained to detect external edits. The writer parses its own output and compares each active coordinate, style, ID and name before replacing a file.

The [SVG writer](../source/studio/svg.d) and Direct2D renderer use the same path construction. SVG and native-size PNG sample open strokes at document scale. The [PNG encoder](../source/studio/platform/png.d) draws through a separate Direct2D target at 96 DPI. Windows Imaging Component converts the pixels from premultiplied to straight alpha and encodes a PNG in memory. The host writes the completed bytes using the same staged replacement as drawing files.

[Phase 045](PHASE-045.md) uses the same PageFit ratio and offset for custom PNG export and sized Live previews. A RasterFrame carries output dimensions separately from the source page. Its temporary view maps original vectors into output pixels, retaining fractional stroke widths. When aspect ratios differ, each drawing pass clears the full bitmap and clips ink to the fitted page before compositing. Blank margins remain transparent or white according to the requested background. The export path reads the current scene without editing the drawing, changing history or advancing the Live revision.

[Phase 046](PHASE-046.md) passes a per-export background choice to the same RasterFrame used by Live. The native file dialog returns the chosen PNG type. The size dialog can preselect that type. No setting is stored in the drawing. For ordinary artwork, Direct2D clears the target to white or transparent before painting. For masks, clipping and blend modes, Studio composites on transparent pixels first and then fills any remaining coverage with white. This keeps paper outside the blend calculations.

[Phase 048](PHASE-048.md) can trim the transparent raster after fitting, clipping and compositing. A read lock supplies the byte stride of the premultiplied BGRA bitmap. Scanning each row from both ends finds the smallest rectangle covering all nonzero alpha values. The renderer releases the lock and passes the rectangle and its dimensions to the Windows Imaging Component PNG encoder. This preserves coordinates within the raster, including partially covered edge pixels. An empty scan returns before any file operation. Live retains the encoded dimensions for later chunks and the assistant bridge checks them against the requested bounds and PNG header.

[Phase 049](PHASE-049.md) keeps the export rectangle in the workspace. Its coordinates are integer page edges with exclusive right and bottom bounds. The temporary view retains the editing center and zoom or fits the larger viewport when the editor was fitted. A window resize updates both views. The host routes pointer and keyboard input to the frame while it is active and leaves editor history alone. A Live page size change clears the frame. The renderer dims the excluded area after drawing the scene. The file writer uses the same validated RasterFrame crop as Live at scale 100, independently of window DPI and zoom. Optional trimming happens within the rasterized region.

[Phase 050](PHASE-050.md) reuses the native canvas dialog template for numeric region entry. The dialog edits a separate rectangle. The integer parser distinguishes zero from invalid input, and PageRegion validates the complete frame against the source page. The workspace checks that the active page still matches before applying the rectangle. Only a wholly offscreen frame recenters the temporary view. File output and Live keep the same renderer.

[Phase 051](PHASE-051.md) stores one PageRegion in Workspace, separate from the temporary frame and document. A successful region write captures the requested page rectangle before the framing view closes. Recall uses the same applyBounds path as numeric entry. A successful New, Open or Recover resets the drawing view and clears the remembered frame. Page synchronization also clears it on a dimension change, including Live and history changes. Save as keeps the current drawing in memory.

[Phase 052](PHASE-052.md) stores output scale in the temporary framing view. PageRegion computes the pixel dimensions for Studio, Live and the D assistant bridge. The input rectangle must fit the drawing and the scaled output must satisfy the 8192-pixel limit on each axis. The PNG writer and Live use the same RasterFrame scale with the origin in page coordinates. Each renders vectors at output resolution before optional trimming.

[Phase 053](PHASE-053.md) adds an exact width or height to RegionScale. The last edited dimension fixes one side. The other uses integer rounding with a minimum of one pixel. RasterFrame computes one uniform zoom from the fixed side and clips a rounded-up fractional edge to the original rectangle. The editor and both assistant interfaces share the sizing rules. The temporary dialog updates its partner field without reinterpreting a rounded value as a second size change.

[Phase 054](PHASE-054.md) adds a Navigator to the editing workspace. A second View fits the page into a fixed area in display units. Drawing and pointer input share that transform. A dedicated BlendCanvas and InkCache keep the thumbnail independent of the main view. The normal scene comparison catches temporary edits and Live replacements even when the object count stays the same. The viewport outline is clipped to the page and redrawn on top. Pointer capture restores the previous view on cancellation.

[Phase 055](PHASE-055.md) adds FigureGuides to the editing workspace. It stores a column count, an integer count of half heads, equal top and bottom margins as a percentage and a subdivision switch. Each vertical axis is the midpoint of its column. Horizontal levels divide the remaining height evenly. The renderer maps each line through the current View before drawing the artwork. The settings never enter the editor history or export scene.

[Phase 056](PHASE-056.md) adds four landmark percentages to the workspace. Each is a distance down the same figure span used for head measurements. Tags can move apart for readability without shifting the lines. Captured drags measure displacement from the original percentage and stop one percentage point from the adjacent lines. Escape, capture loss and pen cancellation restore the original value. The dialog validates a temporary copy before applying it.

[Phase 057](PHASE-057.md) captures the editor's guide settings on the window thread before processing a Live request. The read-only guides response uses the current document page and revision. It includes every layout value in one record. The assistant bridge validates the counts, ordering and coordinates against the same geometry functions before returning JSON. Visibility changes and adjustments never advance the drawing revision.

[Phase 058](PHASE-058.md) adds a small, versioned GuideLayout record alongside the palette and brush readers. It stores proportions and the landmark preference independently of page size. Parsing validates every field and the end of the record before replacing the workspace options. Saving uses the same flushed sibling file and final rename as other local saves. Neither operation changes the drawing path, history, file baseline or Live session.

[Phase 059](PHASE-059.md) maps the current FigureGuides columns to adjacent page rectangles. Rounding occurs on shared boundaries, including the final page edge. The editor uses the same PageRegion and output scale checks as a manual frame. An explicit column choice suggests a view-specific filename only while the frame matches that column. The assistant bridge uses the same calculation to supply preview crops.

[Phase 060](PHASE-060.md) moves the view center by the exact fractional column spacing. Moving past an end wraps to the opposite view at the same offset and height. Direct centering changes only the horizontal position. The editor maps the pointer through the same coordinate transform to draw markers over the other columns. Neither navigation nor these screen indicators enter the document or scene cache.

[Phase 061](PHASE-061.md) shares a path-bounds calculation between the guide targets and the editor. A column uses its exact axis, a landmark uses its configured height and the two edges use the top or bottom path extremum. A validated translation goes through the existing selection transform and history.

[Phase 062](PHASE-062.md) routes explicit IDs through the same bounds and translation functions as keyboard alignment. Live checks the drawing revision and the requested guide coordinate in the same request before writing the candidate document. An unavailable or moved target returns `guide-changed`.

[Phase 063](PHASE-063.md) handles a busy named pipe before the first transfer. The connection attempt waits for availability in cancellable intervals with a 250 ms budget. Transfers retain the existing cancellation, framing and disconnect paths. There is no replay loop around a read or a write.

[Phase 064](PHASE-064.md) shares the copy operation between reflection and view-to-view translation. The source must fit in one column by path extrema. A translation uses the fractional column pitch, with fresh IDs, independent group names and separate coat IDs. Layer order is restored before committing the new selection.

[Phase 065](PHASE-065.md) checks explicit source IDs, column count and view names before using the editor’s column copy function. The transaction records source and destination IDs before restoring layer order. The bridge validates the returned pairs for membership, uniqueness and separation between originals and copies.

[Phase 066](PHASE-066.md) extends the existing gradient stop reversal to a complete selection. Only editable closed paths with enabled gradient fills qualify. The editor and Live both validate the set before swapping endpoint colors and opacity, reversing the interiors and reflecting their positions. The gradient axes and overall fill opacity stay fixed.

[Phase 067](PHASE-067.md) uses the primary selected shape as the gradient source. The selection header shows its ID when all parts qualify. Both Live and the editor validate all gradients, keep source data intact and copy colors, stop positions and alpha into the existing destination axes. Each destination retains its own kind, handles and paint strength.

[Phase 068](PHASE-068.md) extends the axis gesture to multiple gradient fills in Edit. The editor snapshots the set on press and uses absolute page coordinates for both ends. The drawing shows the active shape’s handles while every gradient updates. Cancel and short drags restore the originals. The committed drag uses one group history entry. Live uses the same coordinate validation.

[Phase 069](PHASE-069.md) shares the selection framing calculation with a local snapshot of the last accepted Live change. Stable IDs separate insertion and deletion from actual reordering. The snapshot contains page bounds and a stroke allowance. The command changes only the view. A new Live session clears the snapshot.

[Phase 070](PHASE-070.md) uses the same change bounds on the window thread for optional camera tracking. The first change gets a contextual frame. Later changes use a 24 DIP inset and preserve zoom when they fit. This runs before repaint and acknowledgement without another assistant request.

[Phase 071](PHASE-071.md) splits the editing area before the Objects panel. The read-only column uses the current scene and a camera translated by the exact spacing between column axes. It shares the main vector geometry cache and has a separate blend bitmap. Clean view and region export use the full window.

[Phase 072](PHASE-072.md) stores an optional reference index in the workspace. The right camera resolves that choice against the working column on each redraw. Menu cancellation, automatic pairing and selecting a column have distinct results.

[Phase 073](PHASE-073.md) applies a display-only weighted grayscale conversion to the premultiplied bitmap after the layer composite. The display mode is part of the bitmap cache key for the working view, Navigator and reference. Sampling and export take their normal color paths.

[Phase 074](PHASE-074.md) adds a final optional grayscale flag to the Live preview request and to the existing read-only MCP tool. Only in-memory previews can opt into this conversion. The renderer reuses the display conversion after composition and before trimming. Color requests keep their original wire format.

[Phase 075](PHASE-075.md) can show the working area in the opposite color mode in the read-only pane. Both cameras share the same center, size and scale. The full page supplies the clipping rectangle even when the figure layout contains several columns.

[Phase 076](PHASE-076.md) uses a separate preview of the selected artwork while a native dialog is open. Each change starts with the stored RGB values. Only enabled paint and active fill stops participate. The working scene, reference and Navigator show the result, while history and serialization retain the originals until Apply.

[Phase 077](PHASE-077.md) uses the same paint eligibility and RGB calculation for Live as the native adjustment. A single validated request operates on the candidate document before the normal save, revision advance and redraw. The read-only tool list stays at ten.

[Phase 078](PHASE-078.md) collects matching editable objects in drawing order from the active stroke or fill RGB, taking the selected gradient stop when applicable. It keeps the original object primary when possible and reports a single count for all matching objects.

[Phase 079](PHASE-079.md) shares the editor’s paint search with Live. Each request scans the saved scene once, using membership to return each matching object ID once in drawing order. The bridge checks both selection and search replies for count, range, uniqueness and trailing data.

[Phase 080](PHASE-080.md) uses the same staged scene for tone and exact replacement. The dialog validates both hex fields and reapplies the proposed change to the original objects on each edit. The preview is visible to the renderer. While it is open, Live pauses edits. Applying a valid change records a single group. A search remembers its color for the same selection, revision and channel so an interior stop can be used after selection expands.

[Phase 081](PHASE-081.md) validates explicit object IDs against the same eligibility test as the read-only search. Every ID must match. Live applies the editor’s replacement operation to its private candidate, checks the file baseline, saves once and accepts one history change. The bridge sends one revision-checked request.

[Phase 082](PHASE-082.md) adds a create-only version of the project writer. It serializes and checks the same scene as Save, flushes a new staging file and moves it into place without replacing an existing destination. The copy operation takes a const editor and leaves the working path, baseline, revision, selection, history and recovery state intact.

[Phase 083](PHASE-083.md) holds a saved document separately from both the active editor and the scratch space for Open and Recover. The reference renderer uses its own geometry cache, the saved page bounds and the working camera. Manual edits, history, Live, recovery, sampling and exports read the working scene only.

[Phase 084](PHASE-084.md) builds a transient list of differences between two scenes. Stable IDs identify common objects. The forward and reverse passes mark both sides of any order crossing among surviving IDs. Stored fields are checked with the document equivalence rules. The controller tracks only the last ID, rebuilding from the current scenes on demand so Live edits and Undo are reflected.

[Phase 085](PHASE-085.md) maps each selected ID to the read-only saved version. The editor stages only the open cubic or the closed contour. Both sides must be visible, editable, outside mask paths and of the same kind. Page and clipping checks run before one history entry. Unchanged paths keep their transient fields and history.

[Phase 086](PHASE-086.md) uses the same shared pixel boundaries as column export. A bounded D writer packs precompressed PNGs, a JSON placement record and the portable guide layout into a single stored ZIP. Member names are fixed. The writer computes CRC-32 values and assembles the directory before a create-only save. The larger local PNG budget is limited to validated full-height columns. Live preview limits remain unchanged.

[Phase 087](PHASE-087.md) extends the view ZIP on request with four-corner OBJ planes and MTL material links. Each plane uses a shared ground and crown, normalized figure height, actual integer crop edges and the exact fractional center of its column. The common UVs assign the same upright orientation to every image. Studio never launches an importer.

[Phase 088](PHASE-088.md) converts the figure’s crown-to-ground height from millimeters to meters once per export. Horizontal offsets, depth and vertical margins use that scale. The window remembers the last successful height. A model section in the 3D placement file expresses landmark heights above the ground. The two-dimensional version keeps the original schema.

[Phase 089](PHASE-089.md) adds six separate, named line meshes to the 3D export. Each horizontal cross has one center vertex and four arms. It takes its elevation from the same measurements as `Views.json` and its span from the unrounded column width.

[Phase 090](PHASE-090.md) uses the existing Windows `advapi32` import to hash the in-memory bytes of each completed file before creating a ZIP. `Origin.json` records fixed names, lengths and SHA-256 values in payload order. The editor, assistant and pack share one producer version.

[Phase 091](PHASE-091.md) checks the control hull before building raster geometry. A two-pixel margin and a full stroke width keep open caps and antialiasing inside the test. Outlined closed contours go through Direct2D to preserve joins. Layer, mask and coat boundaries are resolved before skipping any path.

[Phase 092](PHASE-092.md) maps three ordered percentages into the first head unit of a figure. The working pane and reference pane share the same page coordinates. Two instantiations of the Windows percentage dialog handle body and face levels independently.

[Phase 093](PHASE-093.md) extends the portable guide format only for enabled or customized face levels. Version 1 defaults to hidden face lines. Both view packs carry the layout. Enabled face guides use shared page positions and arm lengths in the overlay, JSON and optional OBJ.

[Phase 094](PHASE-094.md) adds eyes, nose and mouth to the shared alignment targets. An opt-in extension to the Live guide read includes all three coordinates in one response. The assistant checks the percentages, order and calculated heights. Alignment checks the current target again before applying a single edit.

[Phase 095](PHASE-095.md) centers a pair of ticks on the front eye line. The canvas, alignment targets, Live and view exports share one calculation. Custom spacing uses guide format 3. Older layouts retain their original format with the default spacing.

[Phase 096](PHASE-096.md) uses the existing layer stack and a single history entry to switch folder alternatives. A shared validation step rejects partial clipping chains and locked content. Only the independent bases change row visibility. The folder is shown and the mask and clipping settings remain intact.

[Phase 097](PHASE-097.md) finds adjacent independent bases in panel order. A sole enabled base establishes the starting point. Otherwise the supplied row resolves to its owner or clipping base. The workspace changes its active layer after a successful history commit. Live uses the same lookup without changing the user’s focus.

[Phase 098](PHASE-098.md) uses the same validation for one or several variant folders. All IDs, folder boundaries, dependencies and locks are checked before changing the first layer eye. One history entry holds the result. Unlisted folders are untouched. The assistant sends a single revision-checked Live command.

[Phase 099](PHASE-099.md) stores choices as UTF-8 text in a separate `.gaslook` file. [Phase 151](PHASE-151.md) allows up to 32 choices in 16 KiB. Capture uses the same visibility and lock checks as Combine variants. Recall matches each base ID, folder name and layer name before passing all choices to `Editor.setVariants` in one call. The Windows picker has its own path. It leaves the drawing path, Live session and `.genart` format unchanged.

[Phase 100](PHASE-100.md) uses the saved comparison buffer for an expression snapshot. A shared, read-only layer plan checks every folder before the snapshot is replaced. The display keeps independent geometry and paint. Apply checks the original base IDs and both names, then validates current locks and clipping through the usual variant command. Path restoration stays exclusive to saved drawings.

[Phase 101](PHASE-101.md) uses the same temporary layer choices as the saved expression comparison. A revision check inside Live protects the interval between inspection and rendering. The response uses the existing PNG stream.

[Phase 102](PHASE-102.md) routes `show-variants` through a synchronous host callback. The host checks for an available pane before capturing a stable expression snapshot. Studio requests a repaint before replying. This does not enter the saved-edit path.

[Phase 103](PHASE-103.md) gives the comparison header separate rectangles for the title, Apply and Close. The normal pointer and keyboard dispatch calls the same command as the menu. The title accepts no action.

[Phase 104](PHASE-104.md) stores the explicit choices of the comparison using the existing `.gaslook` format. Studio checks the chosen layer and folder names against the working drawing, validates the choices on the snapshot and writes only those IDs.

[Phase 105](PHASE-105.md) passes the explicitly selected IDs from the native dialog to the comparison pane. Compare creates a snapshot, Apply uses the editor’s existing variant operation and Cancel returns neither an edit nor a proposal.

[Phase 106](PHASE-106.md) renders the pinned document with its own page size through the normal PNG writer. The command accepts only the active comparison buffer. It neither reads the current zoom nor applies any choices.

[Phase 107](PHASE-107.md) shares active stroke, fill and gradient traversal between tone adjustment and hue rotation. Hue is calculated in degrees times chroma. The minimum and maximum RGB channels stay fixed, with rounding only for the intermediate component.

[Phase 108](PHASE-108.md) uses the same `HueShift` operation for the manual preview and the Live command. The D bridge validates unique object IDs and submits the entire set with the inspected revision.

[Phase 109](PHASE-109.md) uses integer interpolation at fixed HSL lightness to move toward zero or maximum saturation. Each preview uses the committed paint. The writable bridge invokes the same operation on a validated set of IDs.

[Phase 110](PHASE-110.md) computes individual translations from exact Bézier path bounds. The editor uses the primary selection as reference. Live takes its ID explicitly. The operation validates the complete set before moving any path.

[Phase 111](PHASE-111.md) sorts a temporary index by Bézier path center with drawing order as a stable tie breaker. It interpolates interior centers directly from the endpoints and shares the alignment checks before moving any object.

[Phase 112](PHASE-112.md) subtracts the interior path extents from the distance between the inner edges of the fixed objects. A negative remainder outside the numerical tolerance stops the operation before any translations are made. Center spacing remains the default.

[Phase 113](PHASE-113.md) applies a separate centered scale to each selected path. The primary object stays fixed. The editor and Live use the same path measurements, gradient mapping and validation before committing a set.

[Phase 114](PHASE-114.md) uses one transform about the combined path center for the linked and independent size controls. Each edit is staged from the committed drawing. Invalid input hides the staged scene. Live validates the same transform against its own revision before saving.

[Phase 115](PHASE-115.md) shares the same anchor translation and handle validation between the native dialog and Live. The preview copies the original point on each edit. Apply records one path and Cancel releases the preview.

[Phase 116](PHASE-116.md) extends point editing to signed handle coordinates. The editor and Live validate both handles together. The original node supplies the opposite length on every preview.

[Phase 117](PHASE-117.md) uses the nearest point of a cubic at press time. The editor and Live share a two-handle displacement calculation. The drag uses the original curve on each move and leaves adjoining edges untouched. Modal previews finish separately from pointer gestures.

[Phase 118](PHASE-118.md) raises the limit to 1,024 objects and uses a temporary index for stable IDs. The editor and bridge share a 32,768-byte Live line limit. An unfiltered object page reads only its requested rows.

[Phase 119](PHASE-119.md) moves cached paths and blended image snapshots out of the fixed renderer structure. Each view manages its own rows with the existing Windows allocation helper. Growth transfers references to geometry and brushes. Discarding the cache releases the resources and their storage.

[Phase 120](PHASE-120.md) applies a conservative drawing-space crop to each interactive pane. Selected paths outside the crop retain cached geometry for a return pan but cannot contribute stale highlights. Comparison uses the local view before translation.

[Phase 121](PHASE-121.md) rejects distant contour edges before adaptive sampling. For any edge entirely to the right of the pointer, only the start and end sides of the pick ray can change fill parity.

[Phase 122](PHASE-122.md) lets the ordinary picker return either one hit or a front-to-back list. The workspace uses the current selection and pointer position to step through that list without retaining stale row indices.

[Phase 123](PHASE-123.md) shares the transform angle calculation with Curve and Path. The new endpoint projects onto a 15-degree ray and shortens at the page boundary. The original pointer press remains the origin for handle drags.

[Phase 124](PHASE-124.md) applies a dominant-axis constraint to the original drag displacement before page limits and group translation. A Shift transition refreshes the preview without accumulating offsets or recording an extra step.

[Phase 125](PHASE-125.md) constructs a centered box or ellipse by reflecting the cursor around the press. Both corners stay inside the page. A temporary crosshair belongs to the workspace overlay.

[Phase 126](PHASE-126.md) keeps a private selection snapshot in the workspace. It outlives a document change and is released on replacement or window exit. Paste stages the whole selection, assigns local IDs, groups and coats, then commits one layer insertion.

[Phase 127](PHASE-127.md) keeps the previous clipboard until an optional cut succeeds. Paste at Pointer centers the actual path bounds and clamps one shared translation to the target page before staging the edit.

[Phase 128](PHASE-128.md) applies a copied primary path’s appearance to a private selection candidate. Gradient endpoints use the relative positions within the source bounds. One rejected target discards the candidate.

[Phase 129](PHASE-129.md) routes a source ID and a set of destination IDs through the same appearance operation as the editor. Only the private drawing candidate is changed before a successful Live save. The assistant has no access to the editor clipboard.

[Phase 130](PHASE-130.md) opens a native popup from File or F1. The workspace records which commands are available and the opening point in view coordinates. The host pauses Live writes during the popup. Each operation uses the same workspace methods and validation as its keyboard shortcut.

[Phase 131](PHASE-131.md) shares the batched contact reader between pen updates and lifts. It samples the client origin once per batch, queues older contacts from oldest to newest and leaves the current packet for the normal move or release.

[Phase 132](PHASE-132.md) records a document point at menu opening. F1 and node menus round logical coordinates to the nearest signed client pixel before converting to screen coordinates.

[Phase 133](PHASE-133.md) uses the same grid spacing for painting and placement. Snapping occurs after the initial hit test. A Path drag measures tangent length from the physical press, even when the anchor moves to an intersection.

[Phase 134](PHASE-134.md) records a reference point at press time. Moves use its original position plus the pointer displacement. The dominant axis comes from the unrounded displacement and the existing page and gradient guards apply last.

[Phase 135](PHASE-135.md) separates the fixed snap interval from the spacing used to paint grid lines. Visible lines stay on multiples of the actual step. The setting belongs to the view.

[Phase 136](PHASE-136.md) generates eight ordinary nodes for a rounded box. Four cubic quarters join straight segments. The chosen percentage uses the shorter dimension of the current drag.

[Phase 137](PHASE-137.md) constructs evenly spaced angles on the ellipse inside the drag box. The first point faces up. The eight menu choices fit the existing 16-node limit.

[Phase 138](PHASE-138.md) alternates outer vertices with inner vertices at 45% of the construction radius. A star is a single concave closed path without crossings.

[Phase 139](PHASE-139.md) rebuilds the current shape from the press and current pointer on each parameter change. Cancel restores the original settings. The status shows the current values.

[Phase 140](PHASE-140.md) allows an explicit preset geometry suffix only in the Live put path. The file reader continues to require nodes. The bridge validates the fields for each shape before allocating an ID.

[Phase 141](PHASE-141.md) shares the checked copy builder with mirror and figure copies. Each new batch transforms the original paths and checks its names, IDs and coat numbers against all earlier batches before a single history commit.

[Phase 142](PHASE-142.md) computes integer row and column offsets from the original selection, keeping the first cell as the source. Automatic filling measures the remaining space to the right and below the path bounds.

[Phase 143](PHASE-143.md) maps each repeated set from the original geometry by a multiple of the division angle. The F1 opening point determines the pivot, rounded to the chosen grid only when snapping is active.

[Phase 144](PHASE-144.md) reuses the repeat builder for a modal preview. The editor exposes only the staged paths while the preview is valid. Invalid inputs restore the source view. Apply checks the plan again and commits once. Live waits during the dialog.

[Phase 145](PHASE-145.md) captures generated IDs before regrouping by layer. The copy reply repeats the source list in drawing order once per new position. The bridge checks the number and order of batches and unique output IDs.

[Phase 146](PHASE-146.md) uses the selection bounds and the existing size-preview buffer for an independent translation. Only the edited coordinates contribute to the offset. Switching the reference point leaves the preview in place.

[Phase 147](PHASE-147.md) reads the union of selected path extrema from explicit IDs. Absolute placement translates all paths from that same reference in the private candidate. The measurement tool is the twelfth read-only operation.

[Phase 148](PHASE-148.md) collects the selected editable paths into a private document with the original page size and a fresh layer. The new-file writer verifies a lossless readback without changing the open path or disk baseline.

[Phase 149](PHASE-149.md) loads a single-layer drawing in the file scratch buffer. The editor shares placement calculations between direct insertion and the private clipboard, then assigns fresh identities to every inserted path.

[Phase 150](PHASE-150.md) uses the same one-layer selection as Save paths as drawing. The PNG and SVG writers read that temporary document at the original page size. The PNG writer can then trim transparent margins. The working document, save target and undo history stay in place.

[Phase 151](PHASE-151.md) raises the layer limit to 64 and shares one pool of variant options across eight-row dialog pages. The 8192-pixel limit applies to both the source page and the scaled PNG before trimming. Standard page presets and document syntax stay unchanged.

[Phase 152](PHASE-152.md) introduced a circular index for up to 128 history steps, originally backed by 4,096 changed positions. [Phase 157](PHASE-157.md) replaced that fixed pool with a byte budget. The File menu and Live share a read-only count of stored paths, layer rows, peak closed-path anchors and available Undo and Redo actions.

[Phase 153](PHASE-153.md) keeps the most recent mapped preview’s revision, framing, trim origin and expression choices across connections. PNG bytes remain local to the transfer. A one-pixel Direct2D render reuses the preview transform, tests effective layer coverage and checks individual paths in front-to-back order. An opaque normal row occludes rows behind it. Masks and clipping bases retain their own identities. The read-only query does not use a selection or change history.

[Phase 154](PHASE-154.md) retains an isolated preview map alongside the composite map. Both share a ticket sequence and expire on revision changes. The editor rebuilds isolated paths in scratch storage with layer effects detached. Seam inspection renders three one-pixel-wide or one-pixel-high strips and reports coverage intervals and path bounds. At the same revision the D bridge reads the two paths, splits each cubic at its extrema along the scan normal and bisects for crossings. No new document record or dependency is required.

[Phase 155](PHASE-155.md) keeps one proposed document separate from the editor, file watcher and ordinary preview buffers. A revision and proposal ID bind the two PNGs to the reviewed geometry. A full native pixel comparison in 1024 × 1024 tiles rejects changes beyond the requested rectangle. Apply and Live acceptance share the guarded save and history path.

[Phase 156](PHASE-156.md) compiles the same capacity profile against two fixed layouts. Only the offscreen test target receives the larger capacity flag. A variable-length in-memory snapshot stores active layers, paths and anchors. It is an experiment with no effect on the project format or the editor's storage.

[Phase 157](PHASE-157.md) retains up to 128 steps in 6 MiB, including the ring itself. A single record fits inline. Each compound step owns one allocation sized for changed paths, reversible anchors, selections and any changed layer table. A Live request releases its temporary document when the request ends. Undo storage is prepared before a guarded file write.

[Phase 158](PHASE-158.md) counts stops on closed paths with linear or radial gradients in the same scan as anchors. The optional Live suffix follows any history fields. Three separate test programs exercise normal and expanded layouts. The production arrays, project reader and save limit stay unchanged.

[Phase 159](PHASE-159.md) stores stroke and brush widths in a four-byte field with exact half-pixel steps. Page fitting rounds the rational scale in half-pixel units. Format 19 uses the complete layer records even for a default canvas. Draft and brush headers also change only when needed. Live reports the incoming size only after successful parsing and leaves the current baseline intact.

[Phase 160](PHASE-160.md) keeps 16 page-relative points in a guide separate from document paths. A drag computes each preview from the starting pose. A bounded list stores the current state and up to 32 changes. The guide file uses format 4 only for poses. Live checks both revisions and repaints accepted moves before acknowledging them.

[Phase 161](PHASE-161.md) keeps a second pose per history step as a reference for the segment lengths. A free edit that reshapes a limb replaces that limb's reference. An aspect ratio change rebases the retained steps. Pivots rotate in document pixels around the parent using the requested direction. A projected joint that already occupies its stored position leaves the child untouched. For a pinned leg, intersect circles centered at the new hip and the original ankle, using the reference thigh and shin as radii. The sign of the original bend selects the knee. A straight leg defaults outward. Reject collapsed segments, ambiguous centers, impossible reach and off-page results before committing either leg. Loading the saved layout establishes a fresh reference from the stored points. Control changes advance the pose revision without consuming pose history.

[Phase 162](PHASE-162.md) shares the two-circle calculation across pinned hips, endpoint reaches and switching sides. Each elbow and knee has its own side and maximum flexion. An integer cross product picks the side. The normalized dot product in document pixels checks flexion against the cosine of the maximum plus 0.01° for coordinate rounding. Only the readout rounds to whole degrees. Reject an unsatisfied rule before committing any point. Each drag sample starts from the original pose. Rules live outside Undo and the layout file. A local change invalidates pending pose tokens. A one-move client rule may tighten the affected limb's constraints.

[Phase 163](PHASE-163.md) stores four optional foot landmarks and a floor height alongside the 16 body joints in each pose step. Foot marks follow ankle deltas after successful joint solving. An invalid dependent point rejects the entire candidate. Compute contact from equality of page fractions, excluding a foot if either point falls below the floor. The minimum and maximum valid x coordinates bound the support span. Only drag input snaps near the floor. Visible poses with feet use layout 5 within the existing 2048-byte bound. Tracing includes foot outlines. Editor diagnostics stay out of artwork and export paths.

[Phase 164](PHASE-164.md) measures the shoulder, hip and pelvis-to-neck axes in document pixels. Each requested distance scales the corresponding vector. Shoulder and hip endpoints receive opposite rounded displacements so their midpoints stay fixed relative to the upper body and pelvis respectively. The torso moves the upper body together and scales the waist offset from the pelvis. A hip adjustment moves the knee by half the hip displacement, rounded by differencing half-coordinates to avoid accumulating half-unit errors. It updates that leg's reference lengths for subsequent pivots and reaches. Both ankles, foot marks and the floor stay fixed. Validate the entire candidate and knee rules before committing one pose step. The bridge derives measurements from the existing joint reply. Guide formats 4 and 5 already store all resulting coordinates.

[Phase 165](PHASE-165.md) stores two sets of four integers per pose in `BodyForms`. A form uses the shoulder or hip axis, its midpoint and the waist. Each evaluation rebuilds the center and projected radius vectors from current joints in document pixels. Rotate an ellipsoid about its local vertical, project orthographically from 15° above and align the result to the joint axis. The silhouette is an ellipse obtained by factoring the projected radius matrix times its transpose. Project the equator and vertical meridian separately. Surface normals distinguish their near and far arcs. An undefined axis suppresses the affected projection. Shape settings stay available. The editor and bridge use the same geometry. Layout 6 adds an explicit feet flag and two ordered form records to the 2048-byte pose format. Layouts without forms retain their earlier schema.

[Phase 166](PHASE-166.md) adds a shared viewpoint to both forms. Its principal point is halfway between neck and pelvis. With perspective above zero, focal distance in pixels is 200 times the longest shoulder, hip or torso span divided by the percentage. Both centers stay anchored in the drawing plane. The largest radius is at most 80% of that span, so perspective division stays bounded. Project a unit sphere point p to `center + Vp / (1 − k·p)` where V contains the three offset-adjusted radius vectors and k their depth weights. With d = 1 − k·k, the ellipse center shifts by s = Vk/d. Its shape matrix is VVᵀ/d + ssᵀ. Factor this matrix to obtain the outline vectors. Surface normals use the eye position for visible arcs. Parallel projection bypasses this division. Version 7 adds one signed pitch and perspective record to the form layout. Default views still use version 6.

[Phase 167](PHASE-167.md) attaches an optional head frame to the head joint. In document pixels its vertical radius is the smaller of 6.1% of page height and 16% of page width. The horizontal radius is 78% of that. At local height y in [−1, 1], the chord has half-width √(1 − y²). Multiply this by sin(turn + asin(fraction)) to place the centerline (fraction zero) or either eye (signed spacing fraction). The chosen bounds keep both eyes on the front hemisphere. Scale to the oval and rotate clockwise about the joint. The renderer and assistant use the same projection. It is independent of the torso camera and the sheet face grid.

Guide layout 8 requires the feet and forms presence flags. When forms are present a custom flag follows the ribs and pelvis records and a custom view follows only when flagged. The final head-guide record holds four integers. Without the guide the writer uses the previous schema. The drawing format is unchanged.

[Phase 168](PHASE-168.md) extends the head frame with optional face marks. The nose and mouth center sit on the meridian. The mouth corners use opposite fractions of the local chord. Ear guides sample the side meridians at fractions −1 and +1 from the top of each ear to its base. The sign of the turn identifies the far ear. Both ears share a center level and full height. Keep the nose at least four percentage points below the eyes and the mouth at least four below the nose. Validate the entire change before committing a pose step.

Layout 9 appends a required `face-marks` record with five integers after the version 8 head record. Omitting these marks restores version 8 with the earlier head settings intact. The optional final record also appears in Live replies. The shared head projection provides both the rendered guides and assistant coordinates.

[Phase 169](PHASE-169.md) rotates the head up or down about its local horizontal axis before turning and applying the oval scale and page tilt. For a unit point (x, y, z) with positive y down and positive z toward the viewer, pitch p produces y′ = y cos p − z sin p and z′ = z cos p + y sin p. Turn t then produces x′ = x cos t + z′ sin t and depth = z′ cos t − x sin t. A depth of at least −10⁻¹⁰ includes the rim. Use the same samples for the assistant and the editor. Clip crossing segments by interpolating depth. At level pitch retain the straight eye chord. At other pitches sample the visible eye latitude and bend the mouth span along the surface. The oval stays centered on the joint.

Without palms and with nonzero pitch, layout 10 places `head-pitch DEGREES HAS_MARKS` immediately after `head-guide`. The 0 or 1 flag controls the subsequent face record. At zero pitch write the original layout 8 or 9. The layout reader accepts only canonical version tokens 1 through 16. The separate drawing format is unchanged.

[Phase 170](PHASE-170.md) adds two optional wrist trapezoids in pose history. Rotate each normalized forearm vector by that hand's signed angle. Advance by its length to the knuckle midpoint. Offset the two centers along the perpendicular by half the corresponding span. One size unit is 1% of the reference head height, the lesser of 12.2% of page height and 32% of width. Coincident joints suppress only that projection. The guide stores eight integers, so moving a wrist or resizing the page requires no cached corners.

With palms present and finger bases off, version 11 writes `base N` before the old body, where N identifies its existing pose format (4–10). Append `palms`, `left ANGLE WIDTH LENGTH WRIST` and `right ANGLE WIDTH LENGTH WRIST` after that body. Removing palms restores the previous writer path. Live places the same two rows after optional forms and before an optional head, using spaces.

[Phase 171](PHASE-171.md) stores optional finger bases inside the palm pair. Version 12 uses the same base N and palm records as version 11, then appends `bases`, `left INDEX MIDDLE RING LITTLE FLIP` and `right INDEX MIDDLE RING LITTLE FLIP`. Live places these records directly after the palms. Reject unordered or crowded rows before committing the change. Clearing palms also clears both rows.

Project the four centers along the knuckle edge in palm space. By default the left hand starts at edgeA and the right at edgeB. For a position p use the fraction p/100 of the way from the starting edge to its opposite. Flip exchanges the endpoints for that hand. A collapsed forearm keeps all five settings and suppresses the projection. No finger positions are stored as page coordinates.

[Phase 172](PHASE-172.md) adds an optional finger guide to the bases. Layout 13 appends `fingers` and two rows labeled `left` and `right` after the base rows. Each row has four lengths followed by four signed spread angles, both in index-to-little order. Live uses the same order. Removing the lines restores version 12.

In the palm frame the forward displacement is finger length times cosine of spread. The lateral displacement is finger length times sine of spread, directed toward the little finger. Apply handedness and flip when projecting to the page. Validate all six pairs on each hand in local coordinates. Tip positions must increase along the knuckle edge. Also check separation at the shorter forward reach of each pair. Since the guides are straight, lateral separation varies linearly over that shared interval. This catches crossings even when the tips alone look ordered. Validate again when changing palm dimensions or base spacing.

[Phase 173](PHASE-173.md) stores two optional turns per finger. Version 14 appends `finger-bends`, then two rows labeled `left` and `right`. Each holds four near turns and four far turns in index-to-little order. The Live reply places those rows after the fingers. Version 13 remains byte-identical after clearing bends and thumbs.

[Phase 174](PHASE-174.md) writes version 15 when thumbs are present without outlines. After `fingers` and optional `finger-bends`, append `thumbs` and two rows labeled `left` and `right`. Each holds five integers in root, length, angle, bend and pinch order. Live uses the same order with spaces. Derive positions from the current palm and index on every projection. Store both manual angles even in pinch mode. The solver clamps index distance to the attainable interval before placing the two segments. A collapsed forearm has no projection.

[Phase 175](PHASE-175.md) writes version 16 for hand outlines. Append `hand-shape` after the two thumb rows, then `left` and `right` rows containing arc, taper, flare, thumb width and four widths from index to little finger. Live uses the same order. For base position `x` in percent from the index edge, translate each axis forward by `palmLength * arc / 100 * (1 - ((x - 40) / 60)²)`. Check centerline order with the flat row and the raised row, both with and without bends. Pinch targets the shifted index tip.

[Phases 176–179](PHASE-179.md) use layout 17 only for non-default contact records. Write `contacts N` followed by `layout V` and the full body of layout V, including its base when applicable. Append `grip` if bit 1 is set and `shoes` if bit 2 is set. Each section has left and right integer rows. Grip requires Shape and stores order, tilt, gap and slide. Shoes require feet and store cuff height, toe, sole and depth. Reject empty, mismatched and out-of-page records. Live replies put shoes immediately after the feet and grip immediately after hand shape. Earlier schemas remain readable.

The palm frame places two targets on a projected card. The thumb solver retains its two lengths. Clip only the rear pad contour using 32 chords per affected cubic. The shoe uses an ankle-relative collar and a heel-to-toe basis. Depth adjusts the shared floor by a signed thousandth of page height per unit. Roll rotates the moving mark and ankle around the fixed mark in pixel coordinates. Reuse the two-segment leg solver and reject failed edits before committing a pose step.

[Phase 180](PHASE-180.md) captures a parent and child in page pixels. Divide the dot and signed cross products by the product of the original and new lengths for cosine and sine. Rotate around the original parent, then translate by the parent displacement. Preserve unit scale, including for a shorter projected limb. Reject either span below 0.01 px.

[Phase 181](PHASE-181.md) allocates one temporary scene at Bind. The editor retains the source. Before painting, derive selected rows from the same original geometry and leave other rows alone. Use the existing ink and blend pipeline for display. Check page, revision, members, anchors and displayed endpoints before Apply. Commit with the existing selection transform and drawing history. Release storage on cancellation, completion, drawing reset or shutdown. No drawing or guide schema change.

Project one open chain of 51 knots per hand. Start and end on the forearm, share tangents through the two wrist edges and round each fingertip with a pair of cubic segments. Limit cap depth to 72% of the final phalanx length. Compute the geometry on demand from the pose. The editable artwork, its 16-node path limit and the drawing format are unchanged.

In palm coordinates, the three headings are spread, spread plus near, and spread plus near plus far. The lengths are 45%, 32% and 23% of each straight finger length. Zero turns reuse the original tip. Project handedness and flip only after computing the local points. Preserve the underlying straight guide and check the bent path as well. Require joints and tips forward of the base line and tips in order. Check nonadjacent segments within a finger and all nine segment combinations across each finger pair. Reject contact, including collinear overlap.

See [Phase 004](PHASE-004.md) for the grammar and collaboration workflow.

## Local assistant connection

The [link](../source/studio/platform/link.d) adds a folder notification handle and one overlapped pipe event to the Windows message loop. When Live is off, the host uses the ordinary message loop. With Live on, it waits for either an event or window input. The [session](../source/studio/live.d) validates one command against a revision number and prepares a separate candidate document. The file layer checks the baseline again after staging the new bytes. The host updates the editor and requests an immediate repaint before acknowledging a changed command. This path does not require polling or a worker thread.

A directory notification triggers a comparison of the active file with the saved baseline. The editor keeps its current view and selection, and accepts a complete replacement as a single undoable change. The editor protects unfinished gestures, unsaved work and pending redo history. Manual saving advances the live revision and releases the hold. See [Live editing](LIVE.md).

## Object list and order

The object list indexes the editor's array from front to back. Search, scrolling and framing change only workspace state. Each row points to an array slot, rebuilt from the current drawing on refresh. The selected ID survives a Live reorder. A one-object move records the old and new positions in the undo history. Multi-object revisions exchange only the changed positions. A duplicate becomes an ordinary insertion and gets its own ID.

The toolbar and bottom palette use the full client width. The view and its input region shrink by the width of the dock. A fitted canvas refits on this change. A custom view keeps its zoom and document center. The frame command includes the Bézier control hull and outline width, bounded by the usual zoom limits.

## Drawing layers

[Phase 031](PHASE-031.md) stores up to 16 named layers in [LayerStack](../source/studio/layers.d). Layers and strokes run back to front. Stable layer IDs associate objects with rows even after reordering. The panel displays rows in reverse order. A stable permutation regroups objects after a move. Cached layer visibility and lock flags combine with individual object flags for rendering and editing. A shared paint coat ends at a layer boundary.

The editor tracks an active layer separately from the saved stack. History records structural layer changes even if the drawing is empty. Recovery retains an unfinished contour's destination. Live validates the complete candidate and writes it before applying it to the editor.

Drawing format 10 follows `objects N` with `layers M` and M records such as `layer 1 visible editable "Background"`. Each version 9 object record gains a preceding `on ID` line. The reader rejects unknown layer references, duplicate IDs or names and out-of-order membership. Formats 1–9 use the default layer.

[Phase 032](PHASE-032.md) adds an integer opacity to each row. When any layer is below 100%, format 11 requires `opacity PERCENT` before every layer name. Formats 1–10 imply 100%. The editor previews changes on a separate array of strokes and commits the stack and inherited values together on release.

The canvas, raster exports, sampler and Live preview share the [Direct2D renderer](../source/studio/ink.d). It composites each partially transparent layer once around its contiguous run of objects. A second Direct2D resource handles nested coats. The [SVG writer](../source/studio/svg.d) nests coat groups inside the layer group. Fully opaque layers need no extra surface or group.

[Phase 033](PHASE-033.md) adds Normal, Multiply and Screen. When a drawing without clipping uses a non-default mode, format 12 includes `blend MODE opacity PERCENT` on every row. Formats 1–11 imply Normal. Selection, Undo, recovery and Live share the same stack. Drawings with only Normal layers and no masks retain the direct rendering path.

For blended drawings the [renderer](../source/studio/platform/png.d) rasterizes each non-Normal layer separately and batches adjacent Normal layers. Without masks, two premultiplied BGRA surfaces suffice regardless of stack depth. The blend operates on encoded RGB. With premultiplied source and destination channels s and d and their respective alphas a and b in the range 0–1, Multiply gives `s(1-b) + d(1-a) + sd`, Screen gives `s + d - sd` and alpha is `a + b - ab`. Paper is applied after compositing. The Windows canvas caches a viewport-sized image until the view or artwork changes. The SVG root isolates its contents and layer groups carry the CSS blend mode.

### Layer clipping

[Phase 034](PHASE-034.md) stores `clip on` or `clip off` before `blend` in every format 13 layer record. A stack must start with an independent layer. Each clipped stroke inherits the ID of the nearest independent row below it. The [stack](../source/studio/layers.d) resolves these IDs after changes, including when a base is empty. A missing run of base strokes contributes zero coverage. A locked clipped row must keep its base ID.

The rasterizer isolates the base, then composites each clipped layer onto that surface with source-atop. For the same premultiplied values as above, Normal gives `sb + d(1-a)`, Multiply gives `d(1-a) + sd` and Screen gives `d + s(b-d)`. Alpha stays at `b` through the entire stack. Only the base mode blends the result with earlier layers. Without additional layer masks, the renderer reuses up to three bitmaps independent of the number of clipped layers.

SVG uses the base paths twice by reference. An alpha mask provides coverage, and a filtered copy supplies the underlying color for the isolated group. The base opacity wraps the result. The picker tests actual base geometry at the pointer. The vector eraser tests sampled contact spans against the same geometry.

### Editable layer masks

[Phase 035](PHASE-035.md) adds `mask none`, `mask hide` or `mask reveal` before `clip` on each format 14 layer row. A mask immediately follows its artwork in file order. Masks cannot be first, nested, clipped or blended. Raising or lowering the artwork carries the mask with it. Clipping skips mask rows. The stack derives `maskFor` on mask paths and the enabled `layerMask` on artwork. An empty Reveal mask supplies zero coverage even when there are no mask paths. The eye bypasses the mask without changing the saved mode.

The canvas, sampler, raster export and Live preview render the mask into a reusable fourth surface. After mask row opacity and shared paint coats, each premultiplied channel of the target, including alpha, is multiplied by mask coverage for Reveal or its complement for Hide. This happens before the clipped layer combines with its base. The SVG writer uses luminance masks and color matrices to preserve the same paths and coverage independently of RGB. Undo, recovery and Live use the same validated layer stack and document parser.

### Layer folders

[Phase 036](PHASE-036.md) stores a folder name and collapsed flag on each participating artwork row. Format 15 places `folder none`, `folder open "NAME"` or `folder closed "NAME"` before the format 14 mask field on every row. Mask rows store `folder none` and inherit membership from the artwork immediately below. The stack rejects separated runs of the same name, inconsistent fold states and explicit membership on masks. Dissolving the last folder restores the earliest compatible representation.

The [list](../source/studio/objects.d) inserts a header before the frontmost row of each folder. Its index is the bottom artwork rank plus the layer limit, outside the range of actual rows. Search lists matching layers and mask rows directly. Keyboard navigation skips open headers and visits a closed folder as one unit. The active paint target remains a layer ID. Folding changes the saved stack through history and Live without rebinding strokes or changing compositing.

[Phase 037](PHASE-037.md) stores a separate folder eye. Format 16 adds `folder-hidden on` or `folder-hidden off` before the format 15 folder field on every row. Each artwork member of a folder must agree. Masks and unfiled rows store `off`. A mask inherits its owner's folder eye. The stack combines this with the row's hidden flag when binding strokes, selecting a paint destination and validating object order. The original eye and mask bypass settings are independent. If no folder is hidden, the writer uses the earlier format.

A folder move exchanges adjacent runs on a private stack. Both runs include attached masks. The editor checks locks and compares each clipped layer's base ID before and after the exchange. A stable permutation regroups the paths by layer. One history entry holds the result. Live uses the same candidate checks, protects locked masks and writes the file before acknowledging a changed edit.

[Phase 038](PHASE-038.md) resolves direct placements by source and target artwork ID. A proposed move identifies the source block and the boundary in the original back-to-front stack. The [layer stack](../source/studio/layers.d) exchanges contiguous runs on a private copy and checks locks, membership, mask targets and all clipping bases. The [list](../source/studio/objects.d) maps the boundary to a visible gap, accounting for folder headers and collapsed members.

The host captures the pointer and defers single clicks until release. Four logical pixels of motion start a drag. A timer scrolls the list near its edges while the pointer is held. During a drag, Live writes pause and the editor keeps the original drawing. Release revalidates the proposed placement, regroups strokes and remaps selection in a single history entry. Escape, capture loss and resize cancel the preview. Live uses the same placement rules with one revision check and one save.

[Phase 039](PHASE-039.md) reuses the same block boundaries for duplication. Each source row and its paths occupy contiguous ranges. The planner checks capacity, locks and clipping boundaries before allocating any IDs. The editor appends fresh rows to a private stack, rotates them directly above the source and binds each copied path to the corresponding new row. The original drawing remains the source for every lookup. Group names and coat IDs are independent across the two versions.

The editor commits the rows, paths and selection together. Undo swaps the prior stack and active layer back into place. Live applies the same operation to its private document and returns the layer ID pairs after saving. It keeps the artist's active layer and original object selection.

## Recovery

On refresh the host compares the current unsaved revision, pending path and path style with the last attempt. Completed gestures trigger synchronous local snapshots. A draft contains a versioned recovery header, unfinished anchors with incoming and outgoing handles and an ordinary native document. Both parts must decode to the same values before publication. Clean revisions, in-progress drags and unchanged pointer events skip writes.

A separate file created with exclusive access and delete-on-close marks a draft as active. Restoration checks the filename, folder, marker and bytes before installing an untitled, dirty editor. The original drawing path and live connection are detached. The user can save the recovered drawing wherever they choose. An interrupted writer may leave a staging file. The next edit on a recovered document uses a fresh slot. See [Phase 007](PHASE-007.md).

## Object visibility and locks

The native document keeps two independent per-object flags. Hidden parts disappear from the shared Direct2D display and PNG pass as well as the SVG writer. The hit test skips both hidden and locked parts. The list still selects them. Local state controls and history remain available. Direct editing, duplication and stacking of a protected selection are disabled. The Live protocol checks a target lock before applying a command.

The [version 2 writer](PHASE-008.md) emits an explicit state line on each object in a drawing that needs one. A drawing with only visible, unlocked, ungrouped items with solid colors at full opacity keeps the original version 1 encoding. Comparison for file round trips and lock checks excludes transient box corners and unused contour slots.

## Optional MCP bridge

The [D stdio server](../assistant/server.d) translates typed tool calls to local Live operations. It has no network listener, user-supplied path, shell or file-opening tool. [Input schemas and validation](../assistant/catalog.d) share the same definitions. Each call opens the [fixed local endpoint](../assistant/pipe.d) for one operation, then releases it. Reads and ID allocation verify a consistent revision across the full scan. Calls are serialized and a rejected edit is never replayed.

There are two separate gates. The client can expose inspection tools only. The artist must also enable Live in a Studio window. The [tool handlers](../assistant/tools.d) use the editor’s document parser. The bridge runs as a separate executable and uses the D standard library supplied with DMD. The offline fixture exercises the same D session on standard streams inside an isolated build folder. See [Phase 009](PHASE-009.md).

## Clean view and image previews

The window preserves its editing viewport during clean view. Only the temporary viewport navigates. Clean view hides editing overlays and shares the workspace background with the editor. Live remains in the same event loop.

The [transparency grid](PHASE-047.md) is a workspace flag. The renderer fills the page before drawing guides and compositing the scene. The Direct2D render target owns a cached 2 × 2 bitmap brush. Nearest-neighbor sampling repeats the tile every 24 device-independent pixels from the displayed page origin. The brush transform follows the page during panning and keeps each cell the same size during zoom. If brush creation fails, visible rows use the swatch checker routine. Discarding the target releases the brush. The background choice stays outside the artwork cache, editor history, sample map, PNG and SVG writers and Live protocol.

The [preview protocol](../source/studio/preview.d) accepts bounded document coordinates and renders through the same Direct2D and WIC path as PNG export. It has no destination path. A single in-memory PNG is sent in sequential base64 blocks and released on completion, disconnect, replacement or revision change. The assistant validates dimensions, revision, offsets and PNG framing before returning an image. See [Phase 010](PHASE-010.md).

## Object transforms

[Transform geometry](../source/studio/transform.d) solves the derivative of each cubic for a tight geometric box. Object framing also includes controls for editing. A gesture uses the initial geometry until release. Scale and rotation apply to every anchor and control, while width and taper remain independent. Studio validates the complete result before committing an edit. Mouse, keyboard and Live share the same geometry code. See [Phase 011](PHASE-011.md).

## Local curve refinement

[Node geometry](../source/studio/nodes.d) locates the nearest point using roots of the squared distance derivative. It gives anchors priority within the editor grip radius. Closed shapes use de Casteljau subdivision for new anchors, including the edge returning to the first point. Explicit coordinates describe the result of smooth, corner and linked-handle edits. There are no persistent constraints or new file fields. See [Phase 012](PHASE-012.md).

## Compound edits

[History](../source/studio/history.d) keeps reversible changes and numeric revision identifiers. Single updates exchange one object. Inserts and removals retain one object and its index. An order change retains both indices. A compound edit records the positions that differ, a count and the old and new selections. Undo and Redo exchange only these positions. A circular index retains up to 128 complete steps within a 6 MiB budget. After Undo a successful edit frees the discarded Redo branch and assigns a fresh revision.

[Phase 013](PHASE-013.md) uses this model for whole document replacements from disk and sets of transformed objects. The geometry code checks every member before committing any of them.

## Interactive selection

[Selection](../source/studio/selection.d) tracks the primary index, membership, marquee and ordered set operations. A changed order or external replacement remaps selections by stable ID. A drag retains the original geometry for every selected member until release. Set operations use the same history and shared transforms as Live. The workspace traces the cached Direct2D paths of selected members in a separate pass. Clean view and exports omit selection overlays. See [Phase 014](PHASE-014.md).

## Named groups

[Groups](../source/studio/groups.d) are flat sets of objects with the same nonempty name. A bounded hash table maps each row to its frontmost representative. Membership leaves drawing order unchanged. The Groups tab aggregates visibility, locks, selection and object counts. `GenesisArtStudio 3` stores a group field alongside the existing state fields on every object. The writer emits the oldest format that preserves the drawing. Recovery, Live and SVG metadata carry the same names. See [Phase 015](PHASE-015.md).

## Original acceptance checks

1. **Blank canvas.** Launch and close cleanly. Resize the window, pan and zoom around the pointer. Verify document-to-screen-to-document round trips and check that navigation leaves document values unchanged.
2. **One tapered curve.** Drag a control handle, undo the drag and verify that the original values return. Save, reopen and compare the path ID, name, geometry, width and color. Confirm that changing zoom leaves the exported shape unchanged.
3. **One original eye.** Keep the eyelids, lashes, iris, pupil, highlights and shadows independently editable. Compare two revisions after lifting only the outer eyelid corner. Check that the other object records are unchanged. See [the verified study](PHASE-005.md).

Start with a blank document. Keep image generators, imported artwork and character project files outside the prototype. Pressure and symmetry are available in Pencil. Masks, character guides and Blender integration can wait until the art test.

## Paint opacity

[Phase 016](PHASE-016.md) adds two integers to each paint. A drag keeps the original stroke and pen until release, so Undo and draft recovery each see one edit. Hit testing skips a fully transparent channel. The renderer sets brush alpha independently before each fill and outline draw. SVG uses a filled ribbon for open strokes, so their stroke percentage becomes the ribbon's `fill-opacity`.

If any stored percentage differs from 100, the document writer uses at least version 4. Every record then includes state, group and opacity in that order. Recovery uses its own version 2 wrapper only for a translucent pen on an unfinished path. The embedded drawing chooses its version independently.

## Gradient fills

[Phase 017](PHASE-017.md) stores the second RGB color, mode and axis in the closed shape. The first RGB and the overall fill opacity stay in the paint. This keeps gradient geometry out of the pen. Switching off a fill preserves its shading. File version 5 adds these fields. Draft recovery embeds the same document. Live accepts an axis and its colors together in one revision.

Both endpoints are document coordinates. Moving, duplicating and transforming objects maps those endpoints along with the anchors. A radial brush uses the distance between the mapped points as its radius. Separate edits to individual Bézier nodes leave the gradient in place. The editor keeps the selected stop and the handle gesture outside the document.

The [renderer](../source/studio/ink.d) caches each gradient brush on the Direct2D target that created it. A paint edit drops the brush and keeps the closed path geometry. Replacing the render target drops both. PNG and preview draws have a separate cache cleared after each draw. Direct2D clamps colors beyond the stops. SVG uses matching user-space coordinates with sRGB interpolation and keeps fill opacity on the path.

## Multi-stop gradients

[Phase 018](PHASE-018.md) keeps the first and last RGB values from Phase 017 and adds endpoint opacity plus up to six interior stops. Each position and opacity is an integer percent. The editor projects canvas drags onto the existing axis and clamps the new position between adjacent stops. A bar insertion and the rest of the same drag share an Undo record. New stops sample the current RGB channels and opacity before insertion.

The strip and shape share the Direct2D gradient brush builder. The strip shows local stop alpha over a checkerboard. A canvas or preview draw also multiplies each alpha by fill opacity. SVG emits `stop-opacity` within the gradient definition and `fill-opacity` on its path. Fully clear portions of the fill pass pointer picks through to the next visible object.

Version 6 carries a complete ordered list for each active gradient. A reader validates all positions, opacity ranges, count and endpoint colors. Earlier documents imply two opaque endpoints. The separate Live `stops` operation replaces a list in one revision, preserving the axis, fill switch and global alpha.

## Palette storage and transfer

[Phase 019](PHASE-019.md) keeps the active palette tab in the workspace. The [preset model](../source/studio/presets.d) stores RGB and gradient stops with a fixed unit axis. Applying a preset reuses an existing axis of the same kind or fits one to the destination bounds. The editor records one change and the Live command uses the same transfer function on its candidate drawing. Saved drawings contain only their applied values.

[Personal palette storage](../source/studio/platform/swatchfile.d) uses a versioned text file with 16 RGB swatches and six ordered gradient lists. The writer validates its output by parsing it back before a guarded replacement. An existing file must still match the loaded bytes. A new file uses a no-replace move. Only an explicit manual store can change these slots. Live inspection reads the window's in-memory snapshot. A successful store advances the Live revision without changing drawing history.

## Canvas sampling

The [eyedropper](PHASE-020.md) uses the [PNG renderer](../source/studio/platform/png.d) up to the straight-alpha conversion. The converter copies BGRA pixels into a [PixelMap](../source/studio/preview.d) at document resolution. One map occupies 6,400,000 bytes. Hovering and panning reuse that map. The loupe converts the pointer from view coordinates to a document pixel and shows its neighbors without reading the screen.

Studio clears the map on dismissal, completion or a Live change. A Live session keeps its own map for one revision and background. A changed revision, a different background or disconnect discards it. Sampling and painting in one request uses the pre-edit image. The editor and Live share the RGB assignment code, with their usual Undo and save paths.

## Freehand Pencil

The [Pencil fitter](../source/studio/pencil.d) samples in page coordinates. Pointer spacing and fitting tolerance scale with the inverse view scale. The fitter uses cumulative distance along the samples to estimate the cubic parameter. It solves for the two handle lengths along the endpoint tangents, splitting at a corner or the largest sampled deviation if needed. The recursion switches to midpoint subdivision after ten levels to bound stack depth.

During a manual drag, the renderer reads the existing staging buffer. Canceling leaves document history, IDs and the saved revision alone. On release the editor commits all the new curves together. The [Live command](LIVE.md) uses the same fitter on a private candidate and acknowledges the edit after saving. Each piece is an ordinary open cubic, so the existing group, transform, recovery and export code handles the result. See [Phase 022](PHASE-022.md).

## Pencil symmetry

The [symmetry guide](PHASE-028.md) belongs to the current editor. The workspace borrows the mirror-copy controls to stage a new axis. It commits the position only on confirmation. Changing the guide leaves drawing history untouched. The renderer draws the working guide under the ink, outside the document, and omits the guide and cursor in Clean view.

The [fitter](../source/studio/pencil.d) validates the reflected samples, stabilizes and fits once, then uses the existing reflection mapping on the resulting cubics in the free portion of the staging buffer. It assigns unique IDs to the originals and then the reflected pieces. Both sides share a fresh coat and group. Taper starts and ends independently on each side. A line lying entirely along the guide has a single set of pieces. Only the complete candidate can enter history or a Live save.

Live requests can supply a private axis. The editor's Pencil switch and the assistant's request never override each other. A new or opened document starts with symmetry off and the vertical guide centered.

### Radial symmetry

[Phase 029](PHASE-029.md) stores the mirror axis, sector count and pivot in a `PencilGuide`. Zero sectors selects reflection internally. A radial guide has 2–16 sectors. The workspace stages the guide while the artist moves it. Confirming applies the settings to future Pencil strokes. An assistant can supply a separate guide per edit.

Sector zero is the fitted original. The fitter maps each other sector directly from the original by rotating its anchors and handles clockwise through `360 × index / sectors` degrees. This avoids accumulating rounding errors. The cursor and fitter use the same page test as the final anchors. The fitter checks samples in every sector, checks the combined curve count and assigns IDs only after every transform succeeds. A full set shares a coat, group and history entry. Sector count and guide coordinates stay outside the drawing format.

### Kaleidoscope symmetry

[Phase 030](PHASE-030.md) adds an alternating reflection to the same guide, with an even sector count from 4 through 16. Measure angles clockwise from the upward ray. For sector angle θ and zero-based index i, an even sector rotates the original by iθ. An odd sector reflects the original across the vertical through the pivot, then rotates by (i + 1)θ. The guide itself always draws rays spaced by θ. The cursor and fitted curves both use the same mapping from the original.

When a reflection leaves every fitted anchor and handle fixed within 0.00000001 page pixels, each reflected copy coincides with a rotation. The fitter skips every odd index before checking available space or assigning IDs. It reevaluates this during preview so drawing away from a mirror line restores the paired copies. The same check applies to a single mirror guide.

## Pencil stabilization

The [optional stabilizer](PHASE-024.md) runs before the cubic fit. Two cursors advance along the original sampled polyline. Each integrates position over distance up to one boundary of a centered window. Their difference divided by the window length gives the average position, with fractional segments included at either end. The filter makes a linear pass over the captured points and remeasures the filtered path for the fitter. Off bypasses filtering.

The window shrinks near endpoints. The first and newest points stay fixed, and each preview starts from the raw trace. The pointer gesture captures its radius at press time in display units divided by view scale. Live chooses a radius in page units for each request. The editor keeps its setting outside drawing history. No additional values enter recovery, drawing files or exports.

## Shared stroke opacity

[Phase 023](PHASE-023.md) gives every multi-piece Pencil stroke a fresh coat number. The range was 1–512 and is now 1–1,024. The [selection code](../source/studio/selection.d) handles manual and Live assignments. Copies receive fresh numbers so crossing a source and its copy builds up paint. Group names have no effect on compositing. Individual geometry, selection outlines and hit tests still use separate curves.

The [renderer](../source/studio/ink.d) finds each consecutive run of visible open curves with the same positive coat, stroke RGB and stroke opacity. For translucent runs of two or more curves, it draws the original outlines at full strength on a Direct2D layer, then composites that layer once at the requested opacity. The layer belongs to the target, clips to the control hull plus cap allowance and is reused until the cache is cleared. The [SVG writer](../source/studio/svg.d) uses the same run boundaries and emits a group with one opacity attribute around individually named paths.

A nonzero coat requires drawing format 7 or later. Every record adds `coat N` between opacity and width. A zero value means independent paint and is required on closed shapes. Active gradients still carry their complete list of stops. Readers of versions 1–6 give every object coat 0. Saving after the last coat has been cleared returns to the oldest format that preserves all other properties.

## Reusable Pencil brushes

[BrushBook](../source/studio/brushes.d) lives on the editor, outside drawing snapshots. Each of six slots holds width, taper, RGB, stroke opacity, stabilization and nine pressure levels. Choosing a brush copies its settings into Pencil. Applying one to a curve changes the stroke style and pressure in one history entry. Fill, geometry, identity and stacking order stay with the curve. A cut curve supplies its nine local pressure samples when captured. Taper starts over the full interval when applied.

The brush and palette files share [checked storage](../source/studio/platform/swatchfile.d) with separate baselines. Brush files have a `GenesisArtStudioBrushes 1` header and the same six-slot payload returned by Live. The reader validates all slots before changing memory. Saving checks the serialized copy and the previous disk contents. Only the artist can write these files. Saving a slot advances an active Live revision without dirtying the drawing. A brush stroke uses the current window's slot on the same saved-edit path as Pencil. Drawings have no external brush dependency.

## Pen pressure

The [pen input module](../source/studio/platform/pen.d) reads [Windows pen packets](https://learn.microsoft.com/en-us/windows/win32/api/winuser/ns-winuser-pointer_pen_info) in client coordinates. The host tracks one pen ID through contact, cancellation or release. For a coalesced update it walks the latest 128 [history packets](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getpointerpeninfohistory) in time order and fits the preview once. Contact pressure maps to 1–100 percent. A missing first reading uses full pressure. A missing later reading or lift retains the last pressure.

[Pencil](../source/studio/pencil.d) keeps each percentage paired with its position during sampling and buffer compaction. After stabilization and fitting, each curve stores nine equally spaced width percentages. The fitter multiplies interpolated input pressure by the artist's profile at the distance along the entire gesture. Adjacent spans use the same force at their shared endpoint. Taper applies independently. The [eraser](../source/studio/eraser.d) restricts the source interval when cutting. Editing a cut curve samples its visible interval into a fresh nine-point profile.

Format 9 adds `pressure FROM TO P0 P1 P2 P3 P4 P5 P6 P7 P8` after `range` in every record. It requires `0 <= FROM < TO <= 1` and nine integers in 1–100. Closed shapes use full pressure. All-100 profiles require the full interval. Versions 1–8 imply full pressure. The writer selects the oldest compatible format. See [Phase 026](PHASE-026.md).

## Vector eraser

The [eraser](../source/studio/eraser.d) keeps one list of intervals into the original curves. Each pointer segment sweeps a disk between its endpoints. A control-hull test skips distant curves. For the others, contact is estimated along sampled chords at a fixed subdivision scale of 16, independent of the current view. Linear interpolation of the stroke radius on each chord turns the moving disk test into two circle tests and a strip test. A tap needs just one circle. Tight bends and grazing contacts are approximate.

The retained intervals track both cubic parameters and normalized arc length. De Casteljau subdivision extracts each surviving cubic from the original controls. The arc lengths map to the original width profile. The canvas, hit testing, exported paths and raster previews all use the same restricted profile. Each redraw uses staged objects, leaving the drawing and ID counter untouched until release. A failed cut discards the entire gesture. Live runs the same geometry against an explicit set of source rows, saves the candidate and installs it as one history entry.

Format 8 adds `range FROM TO` after `coat` in every record. It requires `0 <= FROM < TO <= 1`. Closed shapes and even strokes require `0 1`. Versions 1–7 imply that full interval. A drawing needs version 8 only while it contains at least one cropped taper. See [Phase 025](PHASE-025.md).

## Mirror Copy

[Reflection](../source/studio/mirror.d) uses a negative scale on one axis about the guide. It builds a candidate in drawing order, reusing the editor's staging buffer for the preview. Rendering that candidate leaves the current document, ID counter and history intact. While the guide is open, the host holds Live updates and limits input to placement, navigation and confirmation. Confirming rebuilds the candidate and commits a single history entry. Canceling simply returns the renderer to the document.

Live builds the same candidate in its private document. A successful save returns the source and copy IDs in drawing order. The original objects remain at their indices through the insertion point. Each new group gets a suffix based on its first copied ID, skipping collisions with names in the document. The guide is never serialized. See [Phase 021](PHASE-021.md).

## Limb motion and review

[Fit](PHASE-182.md) resolves each point along and across a normalized axis. Multiply only the axial coordinate by the reach ratio. Bend blends the original and fitted offsets with a cubic smoothstep about the root. Apply the Jacobian to each control vector. Check connected layer membership, page bounds and revision before committing. A version 1 binding uses stable IDs and a 32-bit consistency stamp over canonical drawing bytes. The stamp is for detecting accidental changes. Assistant proposals share the native warp, limited pixel proof and [transactional save](PHASE-189.md).

## Width and pressure

[Format 20](PHASE-192.md) extends the format 19 record with a dynamics row between pressure and width. It stores a distance range, five levels, three interior positions, response, floor, entry, exit, variation and seed. The normalized response is `p + (50-response) × 0.02 × p × (1-p)`. A bounded multiplier preserves existing picking bounds. Adaptive smoothing limits changes in integration radius to the distance traveled so both cursors advance monotonically. Library format 3 appends six names or empty markers and full-range settings.

## Editable lighting

Format 21 includes `light` before the format 20 dynamics row. Keep base RGB separate from generated stops. Project cubic extrema onto the clockwise light direction, then resolve each preset into an ordinary linear or radial fill. Independent vector editing remains possible. Rebuilding replaces manual stop edits. Bake before preserving a hand-adjusted gradient. A [linked change](PHASE-208.md) requires set equality with all paths carrying the same positive link. The preview and Live write both start from the committed drawing.

## Attached paths

Native format 22 adds a part record before lighting. The record carries a source ID, piece index and count, layout parameters, biased signed offsets, rest length and local appearance flag. A 128-segment distance table samples the source curve. Edge curves use local tangents. Strand handles use the original cubic derivative. Refresh reads independent sources only and rebuilds a staged selection. A failed operation discards the candidate. A [stack transfer](PHASE-218.md) rebinds layers and remaps internal references before a single history commit.

[Phases 220–229](PHASE-220.md) transfer a native snapshot and a 128-square BGRA overview in revision-checked blocks. The editor clears both on revision change or disconnect from Live mode. Each bridge process keeps four references. The client checks pose records on both sides of the transfer. Earlier single-preview behavior is superseded by two composite and two isolated mappings.

[Phases 230–239](PHASE-230.md) add a separate D character tool. It validates native files, measurements and per-view presets before writing a fresh version directory. Stable view names and fixed file extensions constrain input paths. Shared paint matches the original path and named part within each view. A new snapshot is read back before installation.

[Phases 240–249](PHASE-240.md) expand the editor and bridge to 2,048 objects, 128 layers, 64 variant folders, 16 MiB per native file, 12 MiB of history and 64 KiB per Live line. The renderer culls distant outlines conservatively. Legacy reader and wider contour profiles stay separate from the installed configuration.

[Phases 250–260](PHASE-250.md) derive five plates per measured view, verify each against its source and export a GLB file per view through the D sheet companion. Only fixed view and category names become file paths. DMD builds the exporter. The companion reads the package offline, embeds all plates and reopens the four new files for verification.

[Phases 261–268](PHASE-261.md) exercise interruption between flush and replacement with a conditional test hook. The isolated writer and reader use their own directory. A read-only staging check gives the editor a specific Save as message. Existing siblings and contested files remain protected.

[Phases 269–275](PHASE-269.md) add separate expression versions using the same variant planner as the editor. Detail exports come directly from the verified paths at the requested scale. The full-figure trials use private editable study files outside the source tree.

[Phases 276–280](PHASE-276.md) keep the standalone editor, optional source companions and external modeling application separate. Screenshots are native offscreen renders of the existing samples. Release staging uses the editor and its own checksum only.
