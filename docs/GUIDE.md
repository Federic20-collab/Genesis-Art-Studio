<!-- SPDX-License-Identifier: CC0-1.0 -->
# Genesis Art Studio user guide

Studio 0.289.1 starts in **Paint**. [Download the editor](../README.md#get-started) or [build it with DMD](D-BUILD.md).

| Workspace | First steps |
| --- | --- |
| Paint | [Brushes, drafts and PNG](PAINT.md) · [Layers and masks](FINISH.md) · [Keyboard and layout](WORKSPACE.md) |
| Materials | [Seamless surfaces](MATERIALS.md) · [Connected terrain](TERRAIN.md) · [3D block and sphere](PROJECTION.md) |
| Vector and Figure | [Start with an editable drawing](#start-with-a-working-copy) · [Plan a pose](PHASE-160.md) |
| Assistant | [Paint permissions](PAINT-LIVE.md) · [Resume a private checkpoint](HANDOFF.md) · [Vector Live](LIVE.md) |

The sections below cover **Vector** and **Figure**. The shortcuts in Paint and Materials differ.

## Start with a working copy

Choose **Vector** and check **File → About Genesis Art Studio**. Open [the waist-up study](MIRA.md), use **Ctrl+Shift+S** and save under a new name. Press **F1** for drawing actions. [Read the checkpoint review](PHASE-280.md) before relying on a new workflow.

## Check a character at drawing scale

After [capturing a version](PHASE-230.md), run `studio-sheet expression VERSION NEW` to try its stored layer choices on a copy. Use `studio-sheet detail VERSION Front 220 100 260 135 200 Detail.png` to inspect a rectangle at twice the source size. Choose your rectangle in page pixels, use a fresh filename and compare the [views and changes](PHASE-273.md).

## When saving is interrupted

If a `.writing` file is blocking a save, preserve it and the original. Choose **Save as** with a new name. After restarting, **Ctrl+Shift+R** opens recovery. Finish an unfinished path with Enter or cancel it with Escape, then save the recovered copy separately. See [the interruption test](PHASE-262.md) and [conflicting edits](PHASE-265.md).

## Blender reference scenes

Build `studio-sheet.exe` with the [source checks](TOOLCHAIN.md). Prepare a [four-view version](PHASE-230.md) with one column per view. Name the layers for [clothing](PHASE-252.md), [hair and accessories](PHASE-253.md). Use new output names. This example assumes a 1,740 mm character. Run it from the Studio source folder.

```text
.\build\studio-sheet.exe planes .\v1 1740 .\plates
.\build\studio-sheet.exe check-planes .\v1 .\plates
```

Create a fresh folder containing one self-contained GLB for each view and a projection report.

```text
.\build\studio-sheet.exe scene .\v1 .\plates .\Study
```

In Blender, choose **File → Import → glTF 2.0** and select `Study\Front.glb` or another view. Select the imported camera and match the render aspect to your page. Whole is centered. The four individual plates sit to the right. To overlay a part, hide Whole and set the part’s local X to zero. Save your own Blender file. Check `Study\Report.json` for the [projection result](PHASE-260.md). For updates use a [new package](PHASE-258.md). Blender remains separate from the editor and build.

[Studio 0.249.0](PHASE-241.md) allows 2,048 objects, 128 layer rows and [16 MiB per native file](PHASE-247.md). Keep a version compatible with older readers when sharing large work.

With the [source build](TOOLCHAIN.md), collect four native drawings, poses and expressions into a [character definition](PHASE-230.md). [Compare views](PHASE-236.md) and [preview a shared change](PHASE-237.md) in a new folder.

Ask an assistant to [review the whole drawing](PHASE-220.md). Capture a reference before editing, compare the affected IDs and [check protected features](PHASE-227.md) after the correction.

Press **F1** on the canvas for [Drawing actions](PHASE-130.md). Choose **Drawing shortcuts…** for a quick reference that works offline. **File → Drawing actions…** opens the same menu. For actions that use a location, point at the page before pressing **F1**.

| I want to… | Start here |
| --- | --- |
| Make a first drawing | [Shapes and paths](#draw-and-edit) · [Pencil](#draw-freehand) · [Brushes](#save-and-reuse-a-brush) |
| Work on details | [Canvas size](#choosing-a-canvas-size) · [Navigator and comparisons](#viewing-the-artwork) · [Reference sheets](#drawing-a-reference-sheet) |
| Organize artwork | [Layers](#organize-a-drawing-with-layers) · [Expressions](#folders-and-expressions) · [Groups](#saving-named-groups) |
| Adjust color and light | [Reusing colors](#reusing-colors-and-gradients) · [Shadows and light](#add-shadows-and-light) · [Gradient stops](#editing-gradient-stops) |
| Compare and restore | [Saved versions](#keeping-an-editable-version) · [Recovery](#recovering-unfinished-work) · [Undo a Live edit](#undoing-a-live-edit) |
| Share a drawing | [Live editing](#live-editing-with-an-assistant) · [Editable files, PNG and SVG](#editable-drawings-and-export) · [3D reference planes](PHASE-087.md) |

## Draw and edit

1. Choose **Oval** (`O`) or **Box** (`R`) and drag on the white page. Hold Shift for a circle or square. Press **D** to [draw from the center](PHASE-125.md) and **D** again to return to a corner.

   Choose **F1 → Shapes** for [rounded boxes](PHASE-136.md) with a 10%, 20% or 40% corner radius. **R** restores a plain box.

   Choose **F1 → Shapes → Polygon** for [three to eight, twelve or sixteen sides](PHASE-137.md). Hold **Shift** for a regular polygon.

   Choose **F1 → Shapes → Star** to [draw four to eight points](PHASE-138.md). Press **D** to draw from the center.

   While dragging a preset, press **↑** or **↓** to [adjust the shape](PHASE-139.md). Use **←** and **→** for star depth.
2. Select **Fill** in the bottom bar and click a swatch. Select **Stroke** to change the outline. **Custom…** opens the Windows RGB picker. Use **Outline**, **Fill** or **Both** at the top to control visibility.
3. Choose **Path** (`P`) to place your own points. Click for a corner or drag for a smooth point. After three or more points, click the first again or press Enter.
4. Choose **Edit** (`V`). Move square anchors or pull round handles to reshape the selection. Drag the fill or outline to move the whole shape. Escape clears the selection and Ctrl+Z undoes an edit.
5. For a tapered line, choose **Curve** (`B`), drag, then bend the line with the round handles. Hold **Shift** during the drag to [snap the line to 15° steps](PHASE-123.md). With **Path**, hold **Shift** when placing the next anchor. Press **C** to close the selected line with an editable return edge.
6. Scroll to zoom. Pan by dragging with the middle button, holding **Space** while dragging, or switching to **Pan**. Press **0** for Fit, **1** for actual size or **G** for the alignment grid.

To [center a detail](PHASE-132.md), point at the page and choose **F1 → Center view here**. Zoom and selection stay unchanged. Press **F** to fit the page again.

Press **Shift+G** to [snap new shapes and anchors to the grid](PHASE-133.md). Press it again for free placement. Hiding the grid with **G** also turns snapping off.

Choose **F1 → Grid and snapping** for [fixed spacing](PHASE-135.md) in drawing pixels or **Follow zoom**. Very dense intervals stay active even when the display skips some lines.

### Space for a detailed drawing

[Phase 241](PHASE-241.md) allows **2,048 objects across all layers**. Each shape takes one slot. A long Pencil stroke may split into several curves, and symmetry can multiply that count. Hidden objects still count. From [Phase 119](PHASE-119.md), rendering buffers grow as you draw. Closing a saved comparison or the Navigator frees its private rendering storage. If a copy or symmetry stroke would exceed the limit, Studio leaves the original drawing intact.

Keep a separate copy before sharing with someone on an older build. Studio 0.117.0 accepts at most 512 objects, coat numbers through 512 and files up to 4 MiB. A smaller drawing can still contain a higher coat number after you erase other strokes. Use Studio 0.118.0 or later for those files.

## Live editing with an assistant

Open a saved working copy and press **Ctrl+L**. Studio applies, saves and redraws each committed drawing edit. You can connect a local tool through the [Live client](LIVE.md) or use the optional [MCP tools](PHASE-009.md) in a compatible assistant such as Qwen Code. The [source build](../README.md#build-and-check) includes the separate assistant bridge. Run `.\build\studio-mcp.exe --config --read-only` for a local inspection-only configuration. Omit `--read-only` to make editing tools available when you choose to enable them.

Assistants can use [`studio_guides`](PHASE-057.md) to read the current figure proportions, view centers and landmark positions. This works in read-only mode.

The bridge [handles brief overlaps between local clients](PHASE-063.md). A free connection opens immediately. The bridge never resends an edit automatically.

Press **Ctrl+Shift+F** to [zoom to the last Live change](PHASE-069.md) while keeping your selection. **Shift+F** frames your selection and **F** fits the page.

**Ctrl+F6** turns [Follow Live edits](PHASE-070.md) on or off. Turn it on to see where an assistant is drawing. The view stays steady for nearby adjustments.

Assistants can [find an exact paint color](PHASE-079.md) with `studio_find_color`. The read-only search includes gradient stops and keeps your selection.

With editing enabled, [`studio_replace_color`](PHASE-081.md) can change one exact color on IDs you choose from the search. All targets must match the source paint. One Undo restores the whole set.

## Choosing a canvas size

Choose **File → New canvas size → Custom…** to start a new drawing with a width and height from 1 to 8192 pixels each. **Swap** exchanges the two numbers. **Ctrl+N** keeps the original 1600 × 1000 page.

With whole-pixel widths, [custom dimensions](PHASE-042.md) use drawing format 18. Use **Phase 151 or later** for a side over 3200 pixels or a drawing with more than 16 layers. The five additional [presets](PHASE-041.md) use format 17 and need Phase 041 or newer. Check **File → About Genesis Art Studio** to see which version you have.

To change the page around existing artwork, choose **File → Resize canvas…**. Keep **Center** to split the change across opposite edges or choose **Top left** to keep coordinates fixed. By default the drawing keeps its size and Studio blocks a [canvas resize](PHASE-043.md) that could crop artwork.

Check [**Scale artwork to fit**](PHASE-044.md) to enlarge or reduce the whole page proportionally. Fitting a 1600 × 1000 drawing onto an 800 × 800 square with **Center** leaves 150 pixels above and below it. **Ctrl+Z** restores the original artwork and page in one step.

[Half-pixel widths](PHASE-159.md) let a 3 px outline become 1.5 px when you halve the page. Fit rounds enabled outlines to the nearest 0.5 px, with ties rounded up and a 0.5 px minimum. An outline that rounds above 96 px blocks the fit. Use **Shift+wheel** over Width or **Shift+Left/Right** with Width focused to adjust a stroke by 0.5 px. The eraser still uses whole pixels.

Use **Save as** before sharing work with an older Studio. A drawing with any half-pixel width uses format 19 and needs Studio 0.159.0 or later. A stored brush or unfinished path with a half-pixel width also needs this version.

If Live says **Canvas size differs**, preserve the open drawing with **Save as** under another name. Open the incoming file separately to compare. For a deliberate resize, use **File → Resize canvas…** on the version you want to keep.

## Viewing the artwork

[Zoomed views](PHASE-120.md) skip distant paths when painting the screen. Pan back to see them again. This is automatic and leaves the drawing, selection and exports intact.

Press **F4** for a clean, fitted view with no panels, selection handles or alignment grid. Drag to pan and scroll to zoom independently. **F4** or **Esc** restores the editing view. The optional [assistant preview](PHASE-010.md) renders a page or detail directly from the drawing, even when the editor is zoomed elsewhere. A client with read access to Live can receive the visible artwork as PNG.

Press **F5** or choose **File → [Transparency grid](PHASE-047.md)** to see which parts of the page are clear. A checkerboard shows through gaps and soft edges. Press **F5** again for white. This works in Clean view too. The squares stay out of samples and exports.

Press **Shift+F5** for [Grayscale view](PHASE-073.md) to check light and shadow. Press it again for color. The eyedropper, swatches and exported files keep their original colors.

**Ctrl+F11** shows [the same detail in color and grayscale](PHASE-075.md) side by side. Edit on the left and click **Swap** or press **Shift+F5** to exchange the two displays.

An assistant can request an independent [grayscale preview](PHASE-074.md) with `studio_preview` and `grayscale` set to `true`. Your own display stays as you set it.

Press **F6** for the [Navigator](PHASE-054.md). It shows the whole drawing while you work on a detail. Drag across the thumbnail to move around the page at the current zoom. Scroll over a detail to center it and zoom.

## Drawing a reference sheet

Press **F7** to line up front, side and back views. Press **Shift+F7** for [Figure guides](PHASE-055.md). Choose up to four columns, set the height in head units and adjust the margins. The guides appear behind the artwork and stay out of rendered PNG and SVG files. The reference ZIPs include guide data separately.

Press **F8** to show [landmark lines](PHASE-056.md). Drag the Shoulders, Waist, Hips or Knees label to adjust its height in all views. **Shift+F8** accepts exact percentages.

Use **Ctrl+Shift+F7** to show [face guides](PHASE-092.md) for the eyes, nose and mouth. **Ctrl+Shift+F8** sets the three heights as percentages from crown to chin. They follow the [comparison view](PHASE-071.md) too.

Choose **File → Figure guides → Edit pose guide…** or press **Ctrl+Shift+F9**. Drag an elbow to move the wrist with it. **Shift-drag** moves one joint. **Tab** cycles through joints and arrow keys move the selected branch. **Ctrl+Z** and **Ctrl+Y** affect only the pose while this editor is open. **Reset** starts again from the current landmark levels.

**Pivot** (**P**) keeps limb lengths fixed. Drag an elbow or knee to swing the whole limb, then drag the wrist or ankle to change its bend. **Pins** (**A**) cycles through the left ankle, right ankle, both and off. Green bars mark the pinned ankles. Move the pelvis or a hip to bend a pinned leg. A move beyond reach rolls back on release. [Try the Weight Shift exercise](PHASE-161.md).

Select a limb to display its [bend controls](PHASE-162.md). **B** cycles Side auto, left and right. **L** cycles Limit off and 15° through 165°. Shift reverses each cycle. **X** applies the chosen side while keeping both endpoints fixed. With a rule active and Pivot off, dragging a wrist or an unpinned ankle bends the limb to reach the pointer. To reshape a limb with Shift-drag, choose Side auto and Limit off, turn off Pivot and release its pin. Save the points with Ctrl+F8. Settings reset when a layout loads.

Choose **Feet** or press **G** for [heel and toe landmarks](PHASE-163.md). Drag the blue square to set the floor. Drag a heel or toe individually or Shift-drag the pair. **T** plants the selected foot and **Y** lifts its marks. The green support bar spans the outer contacts. The vertical line compares the pelvis position with that span. Press **G** again to remove the foot guide. A visible pose with feet saves in layout version 5 and requires Studio 0.163.0 or later.

For [body proportions](PHASE-164.md), select the pelvis for **Hips**, the neck for **Shoulders**, or the waist or head for **Torso**. The blue highlight shows the measured axis. Click the measurement or press **S** to cycle. Click **−** or **+**, or press **J** or **K**, to adjust by 1 document pixel. Hold **Shift** for 10. The readout rounds to the nearest pixel. Measurements follow tilted axes. Torso is the straight distance from pelvis to neck. Ankle and foot positions stay fixed even with pins off. Hip edits reshape the legs and change their reference lengths. Undo with **Ctrl+Z**. Save the visible guide separately with **Ctrl+F8**.

Press **V** or click **Forms** for [rib cage and pelvis guides](PHASE-165.md). Select a form with **C**. Press **D** to cycle through width, height, depth and turn. Use **J** and **K** to reduce or increase the displayed value by 5, or 10 with **Shift**. The joint positions stay fixed. **Done** closes the controls and leaves the guides visible. **Remove** clears both, with **Ctrl+Z** to restore them. A visible pose with forms in the original view saves as layout version 6. Use **Ctrl+F8** with a new filename to preserve the original.

With Forms open, press **W** or choose [View](PHASE-166.md). **High**, **Level** and **Low** set the pitch to 30°, 0° and −30° at 60% perspective. Choose **D** to switch between pitch and perspective, then **J** or **K** to adjust the value. The cross shows the shared focus. The horizontal line appears when the horizon falls on the page. **Back** returns to the form controls and **Done** leaves the guides visible. A custom view saves in layout version 7. Set pitch to 15° and perspective to 0% for the original parallel view.

Choose [Head](PHASE-167.md) or press **N** in the pose editor. Select **Tilt**, **Turn**, **Pitch**, **Eyes** or **Spacing**. Use **−** and **+** or **J** and **K** to change the value by one, or hold **Shift** for ten. **D** cycles settings. **Front** resets tilt, turn and pitch while keeping the eye proportions. **Done**, **N** or **Esc** closes the controls. **Remove** restores the simple oval. **Ctrl+F8** saves a separate version 8 guide layout with a level head and no added face marks.

With Head open, select [Pitch](PHASE-169.md) or press **U**. **K** looks up and **J** looks down, up to 40° either way. Hold **Shift** for 10° steps. The torso camera stays fixed. Turned-away facial marks appear hollow or dashed in the editor and drop out of the tracing guide. Any nonzero head pitch uses a version 10 layout for Studio 0.169.0 or later.

Choose [Palms](PHASE-170.md) or press **O** in the pose editor. Pick **Left** or **Right** with **C**. Use **D** to cycle through **Angle**, **Width**, **Length** and **Wrist**. Press **J / K** or click **− / +** to change the value by one, or hold **Shift** for ten. Each guide follows its forearm. If **No axis** appears, move the wrist away from its elbow. **Done**, **O** or **Esc** closes the controls. **Remove** clears both guides. With palms enabled and finger bases off the entire pose saves in a version 11 layout, including any forms, head and face guides. Save under a fresh filename for Studio 0.170.0 or later.

Inside Palms, choose [Bases](PHASE-171.md) or press **I**. The orange dot marks the index finger. **C** switches hands. Pick **Index**, **Middle**, **Ring** or **Little** using the buttons or **D**. **J / K** moves that marker one percentage point along the knuckle edge. Hold **Shift** for ten. The controls keep at least ten percentage points between neighbors. **Flip** or **I** reverses the order on this hand. **Back** or **Esc** returns to Palms. **Remove** in Bases clears the dots and any attached finger lines from both hands and keeps the palms. Save the visible guide separately with **Ctrl+F8**. Bases without finger lines use layout 12, which requires Studio 0.171.0 or later.

From Palms or Bases, choose [Tips](PHASE-172.md) or press **T**. The editor adds any missing bases and starts in **Length**. Use **C** for the other hand and **D** to cycle fingers. Choose **Length** with **I** or **Spread** with **T**. **J / K** adjusts the value by one, or ten with **Shift**. The controls stop before a crossing or a reversal of fingertip order. **Esc** or **Back** returns to Bases. **Remove** in Tips clears the eight lines, bends and thumbs and keeps the bases. With bends and thumbs off, **Ctrl+F8** saves a version 13 guide layout for Studio 0.172.0 or later.

From Tips, choose [Bend](PHASE-173.md) or press **B**. Use **C** to switch hands and **D** to cycle fingers. Choose **Near** with **I** for the joint closest to the palm or **Far** with **T** for the joint closest to the fingertip. **J / K** turns the selected joint one degree, or up to ten with **Shift**. Each joint turns relative to the preceding segment. **Back**, **B** or **Esc** returns to Tips. **Remove** in Bend straightens all eight fingers while preserving lengths and spread. Save a separate layout with **Ctrl+F8**. Bends require version 14 and Studio 0.173.0 or later.

From Bases, choose [Thumb](PHASE-174.md). **H** opens it from Palms or Bases, adding any missing finger guides. **C** switches hands. **D** selects Root, Length, Angle or Bend. Use **J / K** for one unit or hold **Shift** for ten. **T** selects Pinch and automatically aims at the index tip. A green ring means contact. An orange ring means the thumb fell short or could not fold far enough. **I** restores Free and the stored angles. **Back**, **H** or **Esc** returns to Bases. **Remove** here clears both thumbs and any attached outlines. With thumbs enabled and Shape off, save a separate version 15 guide layout with **Ctrl+F8**.

From Palms, press **Q** or choose [Shape](PHASE-175.md) for a continuous hand outline. This adds any missing bases, fingers and thumbs. Choose **Form** with **I** to adjust the knuckle arc, taper, forearm flare and thumb width. Choose **Digits** with **T** for the other four widths. **C** switches hands and **D** cycles fields. **J / K** changes the value by one percentage point, or up to ten with **Shift**. Press **Q** again to switch between **Axes** and **Clean**. **Back** or **Esc** returns to Palms. **Remove** inside Shape removes only the two outlines and their knuckle rise. Use **Ctrl+F8** to save a new version 16 guide layout.

Choose **Contact** in Pose. Press **2** for a [card grip](PHASE-176.md), **3** for a [shoe](PHASE-177.md), **4** for a [separate floor](PHASE-178.md) or **5** for [foot roll](PHASE-179.md). Use **Add** if a guide is missing. **C** switches sides. **D** cycles fields and **J / K** change the value. Hold Shift to step faster or reverse the field cycle. **X** uses the last button, which adds, resets or zeroes the current group. **Esc** returns to the main pose controls. Card, shoe and depth settings use layout 17. Feet can sit on different support lines. A positive roll holds the toe and raises the heel.

To [move artwork with a joint](PHASE-180.md), first select the artwork in Edit. Open Pose, line up the guide, select a wrist, elbow, knee or ankle and choose **Bind** or **Z**. Drag to preview. **P** toggles fixed-length pivots. [Apply](PHASE-181.md) with **Shift+Enter** for one undoable drawing edit. **Esc** releases the binding and retains the current pose. Only the selected paths move. The temporary binding ends when applied or canceled.

Use **M** for [Fit](PHASE-182.md) or [Bend](PHASE-183.md), **D** for the transition and **B** to [compare](PHASE-186.md). Check [handles and gradients](PHASE-184.md) and include [linked rows](PHASE-185.md). **Store** saves a [binding](PHASE-187.md) for the unchanged source drawing. Choose **Load** from Pose to try another target.

### Shape Pencil lines

Use **W** for pressure. Press **Shift+W** to cycle [width](PHASE-190.md), response, minimum pressure, start taper, end taper, variation and seed. Drag a dot horizontally and vertically on Width, or drag across the other strips. **W** finishes. **Shift+S** selects [adaptive stabilization](PHASE-195.md). Use **F2** on a focused [brush slot](PHASE-197.md) to name it. Inspect the result [at export size](PHASE-199.md).

### Light filled shapes

Use **File → Light and material** for [direction](PHASE-200.md), [cel shadows](PHASE-201.md), [highlights](PHASE-202.md), [contact](PHASE-203.md) and [feathering](PHASE-204.md). Try [skin or hair](PHASE-205.md), [material presets](PHASE-206.md) and [surface variation](PHASE-207.md). **Link** assigns a group for explicit [recoloring](PHASE-208.md). Apply replaces existing fill gradients. Bake preserves the visible result without the recipe. Check the [final colors](PHASE-209.md) after export.

### Attach and reuse parts

Choose **File → Attached parts** on one open reference. Add a [sleeve](PHASE-210.md), [seam](PHASE-211.md), [folds](PHASE-212.md), [pendant](PHASE-213.md), [hair](PHASE-214.md) or [pin](PHASE-215.md). Select the reference again for each new group. After editing the guide, select the resulting parts and **Refresh**. Use **Instance** for a [linked copy](PHASE-216.md), **Local paint** for overrides or **Detach** for [independent art](PHASE-217.md). Move complete same-size stacks with [Insert layered drawing](PHASE-218.md). Check [recovery and transfer](PHASE-219.md) before relying on a complex layout.

With Head open, choose [Face](PHASE-168.md) or press **M**. Adjust **Nose**, **Mouth**, **Width** (mouth span), **Ears** (center level) or **Ear size** with **J / K** or **− / +**. The eyes, nose and mouth stay at least four percentage points apart vertically in the head frame. **Back**, **M** or **Esc** returns to Head. **Remove** in Face removes only the new marks. **Remove** in Head removes the entire head guide. With Face enabled and head pitch at zero, **Ctrl+F8** saves a separate version 9 layout for Studio 0.168.0 or later.

Use **Save** or **Ctrl+F8** while the pose is visible to keep it in a separate `.gasguides` file. **Enter** leaves a tracing guide behind the ink. **Esc** hides the pose and keeps it available in this window. A pose is absent from drawing files, recovery copies and artwork exports. Try [Weight Shift](../art/pose-001/Weight-Shift.gasguides) on a 1000 × 2000 canvas with **Ctrl+F7**. See [pose controls and limits](PHASE-160.md).

Press **Ctrl+F8** to [save a guide layout](PHASE-058.md) as a `.gasguides` file. Press **Ctrl+F7** to apply one to the current page. Your drawing remains open. [Face settings](PHASE-093.md) travel with your layout. Enabling face guides also includes three measured levels in 3D exports.

Press **Ctrl+R** and choose **Column** to [export an individual reference view](PHASE-059.md) at the full height of the page.

For all configured views at once, press **Ctrl+Shift+P** or choose **File → Export figure views as ZIP**. The [view set](PHASE-086.md) includes one transparent PNG per column, a portable guide layout and exact placement data.

For an offline 3D handoff, press **Ctrl+P** or choose **File → Export 3D reference planes**. Enter the [figure height in millimeters](PHASE-088.md). Extract the ZIP, keep its files together and import `References.obj` in a separate modeling scene. The [reference planes](PHASE-087.md) share a ground line and scale.

To see measured heights in the same scene, import [Landmarks.obj](PHASE-089.md) with the same scale and axis settings. Hide individual guides as you work.

Both ZIP exports include [Origin.json](PHASE-090.md) with the Studio version, filenames, byte counts and SHA-256 checksums. Use it to check that extracted files still belong to the same pack.

[Partial exports and Live detail previews](PHASE-091.md) skip distant paths automatically. This can save time on large sheets with many objects outside the chosen view.

Press **F9** or **Shift+F9** to [compare corresponding details](PHASE-060.md) in the next or previous column. **Ctrl+F9** shows matching pointers in the other views.

**F11** opens the [next column beside the canvas](PHASE-071.md). Work on the left. The reference on the right follows the same height, zoom and horizontal offset. Press **F11** again to close it.

Click the column names above the reference or press **Shift+F11** to [pin a particular column](PHASE-072.md). Choose **Automatic** to return to the next view.

Select one or more objects and press **A** to [align them to a guide](PHASE-061.md). A column sets the horizontal center. A landmark sets the vertical center. Crown and ground use the top and bottom edges.

An assistant can [align several objects in one Live edit](PHASE-062.md) with `studio_align_guide`. The editor checks the target position and drawing revision before saving.

Press **A** to [center selected paths on the eyes, nose or mouth](PHASE-094.md). Assistants can request `face` in `studio_guides` and use the same positions. Use **Front spacing** in **Ctrl+Shift+F8** to set [both eye centers](PHASE-095.md). Press **A** to align paths horizontally to either mark.

Select a detail within one column and press **Shift+A** to [copy it to another view](PHASE-064.md). Its position relative to the column center stays the same. The copy is selected for editing.

For the same operation through Live, [`studio_copy_view`](PHASE-065.md) returns the ID of each new object alongside its original ID.

## Keeping an editable version

Use **Ctrl+Shift+V** or **File → Save a copy** to [keep a separate version](PHASE-082.md) under a new name. The copy includes unsaved edits. Your drawing, Undo history and Live connection stay open. The star still means the working file needs **Ctrl+S**.

Press **Ctrl+Shift+F11** to [compare a saved drawing](PHASE-083.md) with the current one. Edit on the left. The saved version stays on the right as you pan, zoom and watch Live changes. Click **Close** on the filename to return to one view.

While comparing versions, press **F12** for the [next changed object](PHASE-084.md) and **Shift+F12** to go back. Both panes frame the change without disturbing your selection.

Use **Ctrl+F12** to select the reviewed object. **Ctrl+Shift+F12** [restores the selected paths](PHASE-085.md) from the saved version while keeping the current paint, gradients and layer assignments.

## Recovering unfinished work

Studio keeps a local recovery copy of unsaved edits after each completed gesture, including individual Path anchors. The star in the title means the drawing itself still needs **Ctrl+S**. After an interruption use **File → Recover draft** or **Ctrl+Shift+R**. The restored drawing opens as an unsaved copy with Live off. See [Phase 007](PHASE-007.md) for what is preserved and when Studio removes drafts.

## Hiding and locking objects

In **Objects**, click the eye to hide a part from the canvas and exports. Click the padlock to keep it visible and protect it from editing. Select a row to use **Ctrl+H** for visibility and **Ctrl+Shift+L** for locking. Both changes support Undo. The [format and lock guide](PHASE-008.md) explains how Live and older builds handle these states.

## Draw freehand

Choose **Pencil** (`N`) and drag. Hold **Shift** when you start to capture finer detail. Click **Steady** or press **S** to [reduce hand jitter](PHASE-024.md) with Low or High stabilization. Each stroke is one Undo step. Switch to **Edit** (`V`) to refine the resulting curves, or use **Objects → Groups** to move a multi-part stroke together. See the [Pencil guide](PHASE-022.md) for controls and Live drawing.

### Draw both sides together

Choose **Pencil** (`N`) and press **Y** to turn on [symmetry](PHASE-028.md). Draw on either side of the teal guide. **Shift+Y** lets you drag the guide or choose a horizontal axis. Press **Enter** to use it. Both sides appear while you draw and share one Undo step. Press **Y** again to turn symmetry off.

### Draw a radial pattern

Choose **Pencil** (`N`), press **Shift+Y**, then **R** for [Radial](PHASE-029.md). Drag the center and use the minus and plus buttons to choose 2–16 sectors. Press **Enter** and draw one stroke. The other strokes appear around the center as you draw. **Ctrl+Z** removes the whole set and **Y** toggles symmetry.

### Organize a drawing with layers

Use **File → [Drawing capacity…](PHASE-152.md)** to count free object and layer slots, check canvas dimensions and find the first closed path at the anchor limit. Hidden and locked artwork counts. The report also shows available Undo and Redo actions.

[Gradient capacity](PHASE-158.md) counts both endpoints of a linear or radial gradient. **Most stops in a gradient** shows zero when there are none. **Gradients at the limit** counts paths with eight stops. Use **Ctrl+F** with the ID under that count to find the first one. To change the ramp without adding a ninth stop, adjust an existing stop or remove an interior one first.

The editor holds 2,048 objects. The [production checks](PHASE-248.md) exercise this capacity at 8K. Check **History storage** for the [shared Undo and Redo budget](PHASE-157.md). Up to 128 edits fit within 12 MiB. A large change can retire older steps sooner. Save a separate version before replacing most of a drawing.

[Phase 242](PHASE-242.md) allows **128 layers including masks**. The empty search box in the full Layers panel shows how many slots are in use. A folder groups existing layers. Each mask takes one slot. If a copy would exceed the limit, the existing drawing and history stay intact.

Press **Shift+F3** to open [Layers](PHASE-031.md). Choose **+ New**, name it with **F2** and start drawing. Use the eye to hide a layer or the lock to protect it. To move existing artwork, select it, choose a destination layer and click **Move selection here**. [Drag a layer name or folder header](PHASE-038.md) to the mint line and release to change the stacking order. **Ctrl+Z** reverses the entire move. Use **Raise** or **Lower** for one step.

To try a variation, [duplicate a layer](PHASE-039.md) with **Ctrl+Shift+D** in Layers. Its mask and any attached clipped layers come with it. For a complete folder, choose **Folders → Duplicate folder**. Switch the folder eyes to compare the versions.

### Folders and expressions

Select a layer and choose **Folders → New folder from layer…**. Name it, then use **Include layer above** or **Include layer below**. Click the [folder header](PHASE-036.md) to collapse or expand the list. Use the [folder eye](PHASE-037.md) to hide or show all members while keeping individual eye settings. Choose **Folders → Raise folder** or **Lower folder** to move the whole stack.

For expressions or alternate colors, put the alternatives in one folder on separate base layers. Choose **Folders → [Show only this variant](PHASE-096.md)** to switch the visible choice. Each variant keeps its masks and clipped shading. Press **Ctrl+Page Down** or **Ctrl+Page Up** to [step through variants](PHASE-097.md), even with the folder collapsed.

Use **Ctrl+Shift+M** to [combine variants](PHASE-098.md) across up to 64 folders. Use **Previous** and **Next** to see eight folders at a time. Choices on other pages are kept until you apply or cancel. For example, choose an eye and a mouth together, leave colors alone and undo the whole expression with **Ctrl+Z**.

Choose [Compare](PHASE-105.md) in that dialog to see **New expression** beside your drawing. **Keep current** leaves a folder out of the proposal. Use **Apply** to adopt the choices or **Close** to dismiss them. If Compare is unavailable, close any open comparison and make room for both panes.

To [save an expression](PHASE-099.md), open **Layers** with **Shift+F3** and choose **Folders → Save shown variants as…**. Name the `.gaslook` file, then use **Ctrl+M** to recall it. Each eligible folder with one visible base contributes a choice.

Try the [Lagoon Variants walkthrough](../README.md#try-a-saved-expression) before saving your own. The preset stores layer IDs and exact names. Renaming a selected layer or folder can prevent recall. If an included folder is locked, the whole edit stops.

Use **File → [Compare saved expression…](PHASE-100.md)** to preview an expression on the right. [Apply](PHASE-103.md) adopts the layer choices in one Undo step. **Close** dismisses the comparison and leaves the working drawing as it is. The equivalent commands are **File → Apply compared expression** and **Ctrl+Shift+F11**.

To keep a proposal for later, use **File → [Save compared expression as…](PHASE-104.md)** while the comparison is open. It writes only the folders requested in the proposal. **Layers → Folders → Save shown variants as…** captures eligible folders from the working drawing instead.

### Fade a sketch for tracing

Open **Layers** with **Shift+F3**, select the sketch and drag [Layer opacity](PHASE-032.md) to 30%. Lock the sketch and choose **+ New** to draw over it. One **Ctrl+Z** reverses an entire slider drag.

### Add shadows and light

Press **Shift+F3**, add a layer above colored artwork and choose [Multiply or Screen](PHASE-033.md). Use **Multiply** for shadows or **Screen** for highlights. Adjust **Layer opacity** to soften the effect.

Select one or more objects and press **Shift+K** to [lighten or darken their colors](PHASE-076.md). Preview a percentage toward white or black and choose Stroke, Fill and stops, or both. **Apply** makes one undoable edit.

Use **Shift+U** to [shift hue](PHASE-107.md) across the same channels. Choose 1 to 180 degrees and a direction. A positive 120° shift turns red into green. The preview keeps neutral grays, opacity and gradient positions intact. Cancel to leave the drawing untouched.

Press **Ctrl+U** to [adjust saturation](PHASE-109.md). Decrease mutes colors toward gray. Increase strengthens colors while keeping neutral grays unchanged. Preview strokes, fills and stops separately or together.

A writable assistant can [adjust tone](PHASE-077.md), [shift hue](PHASE-108.md) or [change saturation](PHASE-109.md) across multiple objects in one Live save. All three commands preserve opacity.

### Paint inside a shape

Draw a filled shape on its own layer. Open **Layers** with **Shift+F3**, choose **+ New** and click [Clip below](PHASE-034.md). Draw a stripe across the shape. The stripe stops at the edge, and you can move it later. Choose **Unclip** to reveal the whole stripe.

### Hide part of a layer

Press **Shift+F3**, select the artwork and choose [+ Mask](PHASE-035.md). Use Pencil to paint away part of the layer. **Reveal** switches the effect to show only the painted area. Click **Bypass** to compare the original. The artwork and mask remain separately editable.

### Draw a kaleidoscope

Choose **Pencil** (`N`), press **Shift+Y**, then **K** for [Kaleidoscope](PHASE-030.md). Choose an even count from 4 to 16, drag the center and press **Enter**. Draw a curve between two guide lines. Studio mirrors it into the next sector and repeats the pair around the center. Press **Ctrl+Z** to undo the entire stroke.

### Save and reuse a brush

[See the six starter brushes in the Phase 040 editor](Studio-040-Brushes.jpg).

Open **Library → Brushes** (`Shift+B`). Click a sample to draw with it. Adjust the width, color, opacity, taper, [pressure](PHASE-026.md) or stabilization, then **Shift-click** a slot to save your brush for other drawings. To restyle an existing line, select it with **Edit** (`V`) and **Ctrl-click** a brush. The [brush guide](PHASE-027.md) covers the six starter settings, replacing slots and assistant tools.

### Vary the width along a stroke

Choose **Pencil** (`N`) and draw with a pressure-sensitive Windows pen. For a mouse, press **W** and drag the nine dots in **Pressure**. The graph runs from the beginning of the line to the end. Raise the dots for thicker ink. Select one open curve with **Edit** (`V`) and press **W** to adjust it afterward. The [pressure guide](PHASE-026.md) covers Reset, pen input, assistant controls and file compatibility.

Studio also [reads batched contact points at lift](PHASE-131.md). The last contact sets the final pressure when the pen reports zero on release.

### Erase part of a line

Choose **Erase** (`E`) and drag through a Pencil or Curve stroke. Adjust the diameter with **Size** or `[` and `]`. Press **Esc** during the drag to cancel, or **Ctrl+Z** afterward to undo the whole cut. The [vector eraser](PHASE-025.md) leaves editable pieces and skips closed shapes, hidden objects and locked strokes.

### Keep translucent lines even

New Pencil strokes apply opacity once, including at corners and crossings. For an older stroke, select its group and click **One coat** or press **Ctrl+J**. Use **Ctrl+Shift+J** for separate paint. [Phase 023](PHASE-023.md) explains how to combine matching curves and when a drawing needs file format 7.

## Mirror a selection

Draw on the left half of the page and press **M** with one or more objects selected. Drag the guide to preview a reflection. Press **Enter** to make independent copies or **Esc** to cancel. **Shift+M** reflects from top to bottom. [Mirror Copy](PHASE-021.md) also works through Live.

## Reusing colors and gradients

Press **Ctrl+K** to [select matching paint](PHASE-078.md). Stroke finds the same outline color. Fill includes flat fills and all active gradient stops. While editing a gradient, the current stop supplies the color.

Use **Ctrl+Shift+K** to [replace one exact color](PHASE-080.md) in the selection. Preview the change, then apply it with one Undo step. You can start with Ctrl+K to find a color across the drawing.

Press **I** and move over the artwork to inspect a color. Click to use it or press **Esc** to cancel. **Shift+I** includes the white page. See the [eyedropper guide](PHASE-020.md).

Press **L** or click **Library**. Select a filled shape, choose **Lagoon → Prism** and press **J** to edit the stops. On **Personal**, Shift-click a color or gradient slot to store the current color or gradient for other drawings. See [Phase 019](PHASE-019.md) for all 18 built-in gradients, personal storage and Live controls.

## Editing gradient stops

Select a filled shape, press **J** and click the top color bar to add a stop. Drag its dot on the bar or canvas. Choose a color below and use the slider to set opacity for that stop. **X** selects the next stop. **Delete** removes an interior stop. Choose **Done** to return to the overall fill controls. [Phase 018](PHASE-018.md) covers the eight-stop limit, keyboard controls and Live editing.

Try [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart) in a working copy. Press **Ctrl+F**, enter `#31`, press **Enter**, then **J** to see the pupil's five colors. Try `#67` for the radial reflection. View the [transparent PNG](../art/eye-001/Lagoon-Prism.png) or [SVG](../art/eye-001/Lagoon-Prism.svg).

Press **Shift+X** to [reverse the gradients](PHASE-066.md) on one or more selected shapes. The handles stay in place. One **Ctrl+Z** restores the whole set.

To [match gradient colors](PHASE-067.md), select the receiving shapes first and add the source last. Press **Shift+J**. The stops match and each shape keeps its own handles, kind and overall opacity.

With multiple gradients selected in Edit, [hold **Ctrl+Shift** and drag](PHASE-068.md) to set both handles on all of them. The gesture preserves each shape’s own colors and opacity.

## Painting a gradient

Select one filled shape and click **Gradient** at bottom right or press **J**. Choose **Linear** for a sweep of color or **Radial** for a highlight. Drag either handle on the canvas. Click **Start** or **End** and choose a swatch. Press **J** again to finish. **Solid** keeps the start color and removes the gradient. See [Phase 017](PHASE-017.md) for examples and assistant controls.

To try the feature, open [Lagoon with a radial reflection](../art/eye-001/Lagoon-Gradient.genart) and use **Save as** to make a working copy. Press **Ctrl+F**, enter `#67`, press **Enter**, then **J**. The guide shows the existing gradient without changing the drawing.

## Softening a shadow or highlight

Select one shape, click **Fill** in the bottom palette and drag **Opacity** toward 50%. The outline keeps its own strength. Choose **Stroke** to adjust it separately. A single **Ctrl+Z** reverses the entire drag. To select a fully transparent object, use **Objects** (**F3**). See [Phase 016](PHASE-016.md) for keyboard controls, file compatibility and assistant editing.

## Saving named groups

Open **Objects → Groups**. Select parts and press **Ctrl+G** to give them a shared name. **Ctrl+Shift+G** clears membership. In a working copy of Lagoon, **By prefix** makes 13 groups from the existing names in one step. The group eye and lock controls affect the entire row. [Phase 015](PHASE-015.md) explains how groups survive saving, Undo, recovery and Live editing.

## Selecting several parts

To [reach behind a painted shape](PHASE-122.md), choose **Edit** (**V**) and hover over the overlap. Press **Q** to step from front to back or **Shift+Q** for the opposite direction. The status shows the position, ID and name of the current object.

Press **V** and Shift-click visible parts or drag from empty space around a set. In Objects, Ctrl-click individual rows or Shift-click a range. [Outline picking](PHASE-121.md) skips distant edges when a click falls inside many overlapping outlines. **Ctrl+F**, type `pupil` in [Lagoon A](../art/eye-001/Lagoon-A.genart), then **Ctrl+Enter** to select all seven matches. Use **T** to transform them together. Assistants can inspect the selected IDs through Live. See [Phase 014](PHASE-014.md).

## Undoing a Live edit

**Ctrl+Z** reverses the most recent accepted change, including a complete file replacement or an assistant transform of several objects. **Ctrl+Y** restores it. Undo puts Live on hold so you can inspect the difference. Press **Ctrl+S** to keep your version. See [Phase 013](PHASE-013.md) for session history limits.

## Refining an outline

To [bend a curve directly](PHASE-117.md), select one path with **V**. Hold **Ctrl** and drag the line between two anchors, away from the round handles. The marked point follows the drag. Both ends stay fixed. Release to keep it or press **Escape** to cancel.

Select one path with **Edit** (**V**). Right-click a square and choose [**Position anchor…**](PHASE-115.md). Enter X and Y in drawing pixels or use the one-pixel buttons. Smaller Y moves the point up. Its handles follow it. **Apply** creates one Undo step. **Cancel** restores the original.

Right-click a round handle to [position it precisely](PHASE-116.md). A square’s menu can also reach the incoming or outgoing handle. On a closed path, move the opposite handle with **Align** or **Mirror**, or leave it in place. The anchor stays fixed.

On a closed shape, right-click a curved edge to insert a point without changing the curve. Right-click a square to smooth it, make a corner or remove the anchor. **Ctrl** while dragging a round handle aligns its partner. Add **Shift** to mirror the length. See [Phase 012](PHASE-012.md).

## Transforming a selection

To [move in a straight line](PHASE-124.md), begin dragging with **Edit** (**V**) and then hold **Shift**. The larger movement chooses the horizontal or vertical axis. Release Shift to move freely. Holding Shift before clicking still changes the selection.

With **Shift+G** active, drag an anchor to [snap it to the grid](PHASE-134.md). Drag the body of a selection to snap its combined upper-left corner while keeping the pieces together.

To [align objects](PHASE-110.md), select the paths you want to move and Shift-click the fixed reference last. Press **Ctrl+Shift+A**. Check the name and ID beside **Fixed**, then choose the edges or centers to match. Each path moves independently. **Ctrl+Z** reverses the set.

To [measure and position artwork](PHASE-146.md), choose **F1 → Measurements and position**. Change X or Y using the upper left or center of the selection. The dimensions exclude stroke width.

To [match sizes](PHASE-113.md), use **Match width**, **Match height** or **Match both dimensions** in the same menu. Each object keeps its center and outline thickness. Match only a horizontal line’s width or a vertical line’s height.

To [space centers evenly](PHASE-111.md), select at least three objects and press **Ctrl+Shift+A**. Choose **Evenly across a row** or **Evenly down a column**. The outermost centers stay fixed, regardless of which object you added last.

For mixed sizes, use **Equal gaps across a row** or **Equal gaps down a column** in the same menu. Studio [measures the space between path edges](PHASE-112.md), excluding outline thickness. If the objects cannot fit, move the outer objects farther apart.

Press **Ctrl+T** to [resize a whole selection](PHASE-114.md). Enter a width or height to preview the change around the combined center. Clear **Keep proportions** to set both dimensions yourself. Press **Enter** to apply or **Escape** to cancel.

Select an object, press **T** and drag a square to resize or the circle to turn it. Hold **Shift** to keep proportions or snap to 15° steps. **Ctrl+arrow** moves by one drawing pixel, or ten with **Shift**. The Objects panel also has flip and quarter-turn buttons. [Phase 011](PHASE-011.md) covers shortcuts and precise assistant transforms.

To [repeat a selection](PHASE-141.md), choose **F1 → Repeat selection**. A row or column of three includes the original. The gap uses the fixed grid interval or 16 px in automatic mode.

Choose a [rectangular repeat](PHASE-142.md) in the same menu for a 2 × 2, 3 × 3 or 4 × 4 grid. **Fill right and down** calculates how many complete cells fit.

To [repeat around a point](PHASE-143.md), select the artwork, point to the center of the circle and press **F1 → Repeat selection**. Choose 4, 6, 8 or 12 positions.

Use **F1 → Repeat selection → Custom grid** to [preview an exact grid](PHASE-144.md). Enter the displacement per column and row. Negative steps move left or up.

## Copying between drawings

Select one or more editable objects and press **Ctrl+C**. Open the destination in the same Studio window, choose a visible unlocked layer and press **Ctrl+V** to [paste in place](PHASE-126.md). The pasted objects are selected. **Ctrl+Z** removes them in one step. The private Studio clipboard clears when you close the window.

To [save only selected paths](PHASE-148.md), choose **F1 → Save paths as drawing**. The new `.genart` contains one layer. The current drawing and its unsaved changes stay open.

To [insert a saved detail](PHASE-149.md), use **F1 → Insert paths from file** for original coordinates, or point at the page and use **F1 → Insert paths here**. Both insert onto the active layer.

To [export the selected paths](PHASE-150.md), choose **F1 → Export paths as PNG** or **Export paths as SVG**. PNG starts with trimmed transparency. Choose a full page in the file type list for transparency or white. SVG keeps the page size.

Use **Ctrl+X** to [cut the selection](PHASE-127.md). Point at the destination and press **Ctrl+Alt+V** to center the copied set there. At a page edge Studio shifts the whole set to keep its paths inside.

To [paste appearance](PHASE-128.md), copy a source with **Ctrl+C**. Select one or more paths of the same kind and press **Ctrl+Shift+B**. A copied gradient follows the bounds of each target. On open lines, this transfers thickness, taper and pressure.

A writable assistant can [match appearance](PHASE-129.md) between objects in the current drawing. Give it the source ID and the destination IDs. The editor clipboard stays private.

Use [studio_create_primitive](PHASE-140.md) to draw a preset shape. The assistant supplies its bounding corners in drawing pixels and can specify a gradient or stroke.

To [repeat existing details](PHASE-145.md), use `studio_repeat_grid` or `studio_repeat_ring`. Each command saves the whole set once and returns the new IDs.

Inspect [combined bounds](PHASE-147.md) with `studio_measure`, available in read-only mode. A writable assistant can use `studio_position` to align the center or upper left with a drawing coordinate.

## Finding and arranging objects

Press **Ctrl+F**, type `iris dark` or `#55` in [Lagoon A](../art/eye-001/Lagoon-A.genart) and press **Enter**. Use **Shift+F** to zoom to the selected part. **F** brings the whole page back. **F3** toggles the object list.

The frontmost object appears first. **Page Up** and **Page Down** step through the matches. **Ctrl+D** makes a copy above the original. **Ctrl+]** moves forward and **Ctrl+[** moves backward. Hold Shift with either shortcut to go all the way. See [Phase 006](PHASE-006.md).

## Lagoon and live editing

For a [local correction](PHASE-155.md), ask a writable assistant to propose changes to specific path IDs inside a rectangle. Ask it to wait for your decision if you want to decide in Studio. In a free comparison pane, the approved drawing appears on the left and the proposal on the right. **Apply** saves one undoable edit. **Discard** closes the proposal without writing. Both actions restore the previous view. If the pane is unavailable, the assistant can still show the paired PNGs and accept or discard the proposal.

Ask a read-only assistant to [inspect a preview pixel](PHASE-153.md) before editing an overlap. It can name candidate objects, show their layer and group and distinguish a mask from colored artwork. Use the original PNG coordinates. Studio retains the [two latest composite and two latest isolated mappings](PHASE-226.md). A drawing revision expires all four.

To [check a seam](PHASE-154.md), ask the assistant to compare the same crop in the composite and an isolated component. Give it the two path IDs and a horizontal or vertical line through the join. Say whether the parts should touch, overlap or have a gap if you know. Ask for the measured interval, the visible result and the boundary handles before deciding on a correction.

![Original Lagoon eye, relaxed and lifted](../art/eye-001/Lagoon-pair.png)

The [first eye study](PHASE-005.md) has two editable versions. The wing on the right is 90 px higher. The other 136 objects match exactly. Open [A](../art/eye-001/Lagoon-A.genart) or [B](../art/eye-001/Lagoon-B.genart) through **File → Open** and use **Save as** to make a working copy outside this repository. Page Up and Page Down select overlapping objects in drawing order.

Click **Live** beside File or press **Ctrl+L** to let a trusted local assistant work on that copy. Studio saves and repaints each committed Live drawing edit. Save pose guides separately with **Ctrl+F8**. Direct file saves also refresh the canvas. A local edit pauses assistant writes until you save or return to the saved revision. Live can be turned off at any time.

Ask a read-only assistant to [preview a different expression](PHASE-101.md). It receives the rendered PNG. Your canvas and file keep their current expression. To review a saved preset in Studio, choose **File → Compare saved expression**.

With a trusted writable assistant, ask to [show an expression in Studio](PHASE-102.md). The right pane says **Live proposal**. Click **Apply** in that pane to adopt the layer choices, then **Ctrl+S** to save. **Ctrl+Shift+F11** closes the comparison.

See [Live editing](LIVE.md) for the D command-line client, Qwen and other assistant workflows, access limits and the command reference.

## Editable drawings and export

Run the downloaded `Genesis-Art-Studio.exe` on Windows x64. If you [build from source](../README.md#build-and-check), open `build\Genesis Art Studio.exe`.

Use **File** to start a new page, reopen a drawing, save an editable copy or export the whole page. A star in the title marks unsaved edits.

| Action | Shortcut |
| --- | --- |
| New / Open | Ctrl+N / Ctrl+O |
| Save / Save as | Ctrl+S / Ctrl+Shift+S |
| Save a copy without switching files | Ctrl+Shift+V |
| Rename the selection | F2 |
| Export PNG at the page size | Ctrl+E |
| [Export right pane as PNG…](PHASE-106.md) | File menu during an expression or saved drawing comparison |
| [Export PNG region…](PHASE-049.md) | Ctrl+R |
| [Set exact region bounds](PHASE-050.md) | B while framing |
| [Reuse last region](PHASE-051.md) | R while framing |
| [Change region export scale](PHASE-052.md) | S while framing |
| [Set output width or height](PHASE-053.md) | D while framing |
| [Export PNG at size…](PHASE-045.md) | File menu |
| Export SVG | Ctrl+Shift+E |

Choose **File → Export right pane as PNG…** while comparing an expression or saved drawing. It renders the pinned artwork with its own page size and colors. **Ctrl+E** continues to export the working drawing.

Choose **File → Export PNG at size…** to fit the whole drawing into an image from 1 to 8192 pixels on each side. The page keeps its proportions. Pick one of nine positions for the extra space. The editable page and Undo history stay unchanged.

[Choose a PNG background](PHASE-046.md). **Ctrl+E** opens the file dialog with **Transparent PNG** selected. Switch **Save as type** to **PNG on white** for an opaque image. **Export PNG at size…** also offers both backgrounds alongside the dimensions.

[Trim transparent margins](PHASE-048.md) by pressing **Ctrl+E** and choosing **Trimmed transparent PNG** under **Save as type**. Studio keeps every pixel with visible paint. **File → Export PNG at size…** also offers a trim checkbox. The saved PNG can be smaller than the size you enter.

Press **Ctrl+R** and drag a rectangle to [export a detail](PHASE-049.md). Drag inside to move it or pull a corner to resize it. **Enter** opens the PNG dialog. **Esc** returns to the drawing. The frame uses page pixels at any zoom.

Press **Ctrl+R**, then **B**, to [set exact bounds](PHASE-050.md). Enter X, Y, width and height in page pixels. Choose **Apply** to review the frame, then **Enter** to export.

Press **Ctrl+R**, release Ctrl, then press **R** to [reuse the last region](PHASE-051.md). The rectangle follows the last successful region export. Opening another drawing or changing the page dimensions clears it.

[Export a region at 1×, 2× or 4×](PHASE-052.md). Choose the PNG scale in the footer or press **S** while framing. A 640 × 640 detail at 2× renders directly from the vectors at 1280 × 1280. Each output side can be up to 8192 pixels before trimming.

Press **D** while framing to [choose the exact PNG width or height](PHASE-053.md). Studio keeps the other side proportional. Use **B** to change the rectangle on the page.

**Keep the `.genart` file for editing.** It preserves the original control points, taper, colors, names and drawing order. SVG expands tapered lines into outlines. Both exports omit hidden objects, grid and selection. SVG keeps a transparent background. Manual drawing edits still need Ctrl+S. Live commands save their own changes.

For personal drawings, choose a folder outside the source repository and its temporary `build` folder. See the [file format and collaboration guide](PHASE-004.md) before adding work to this project.

[Back to the project](../README.md) · [Live command reference](LIVE.md) · [Build and checks](TOOLCHAIN.md)
