<!-- SPDX-License-Identifier: CC0-1.0 -->
# Genesis Art Studio

Paint an illustration, draw editable curves, plan a pose or make a seamless texture. Genesis Art Studio is an offline **Windows x64** editor written in **D**. You can draw by hand or give a compatible local assistant access to a selected area.

[**Download the Windows editor**](https://github.com/Federic20-collab/Genesis-Art-Studio/releases/latest/download/Genesis-Art-Studio.exe) · [Release notes and SHA-256](https://github.com/Federic20-collab/Genesis-Art-Studio/releases/latest) · [User guide](docs/GUIDE.md) · [Build from source](#build-and-check) · [Licenses](#licenses)

![Neri, a pink-haired star courier in a full-body A-pose, open in Paint with the brush shelf, navigator and layers visible.](docs/Studio-289-Neri.png)

*Studio 0.289.0 • Neri at 22% zoom • 2640 × 3840 • 15 painted layers.* [See the original-size detail and how the painting was tested](docs/PAINT.md#neri-at-drawing-scale).

## Highlights in 0.289.1

This update corrects the version and license information in the About dialog. It also links the source register to the public commit history. The painting tools shown in the 0.289.0 screenshots are unchanged.

- Paint on 16 layers with ten brush tips, including wet paint, smudge, airbrush and custom nibs. Use masks and adjustments, revise a stroke and export a transparent PNG.
- Wrap a brush around a texture, link material channels, work across four terrain tiles or paint across the edges of a built-in 3D block.
- Press F6 to find a control, F2 to paint with the keyboard or F11 for full screen. Save the dock layout for your next session.
- Give a local client permission to inspect, propose or paint inside a selection. Save a private task checkpoint and resume on a fresh copy. The optional D bridge supports MCP and JSON Lines.
- Open Vector for editable paths, expressions and comparison views, or Figure for pose guides. The editor runs offline. Assistant clients and the sheet companion are separate tools built from source.

## Get started

Run `Genesis-Art-Studio.exe` directly. The download is unsigned and needs no installer or compiler. The first screen is **Paint**. If you have an older copy, open **Vector → File → About Genesis Art Studio** to check the version.

1. Choose **Studio ink** or **Soft round** and drag on the blank page. The first mark starts a local draft. Press **[** or **]** to resize the brush, **I** to pick color and **E** to erase.
2. Zoom with the wheel. Hold **Space** and drag to pan. Press **F** to fit the page or **Tab** to hide the docks.
3. Press **Ctrl+S** and choose a new name for an editable `.gaspaint` copy. Press **Ctrl+E** to export a PNG. Keep the editable file to change individual layers later.

## Recent features

| What you want to do | Where to start |
| --- | --- |
| [Paint and blend](docs/PAINT.md) | Choose a tip and open **Settings** for flow, edge, spacing and pickup. |
| [Correct one area](docs/FINISH.md) | Open **Layers** for masks, alpha protection, blend modes and reversible edits. |
| [Customize the workspace](docs/WORKSPACE.md) | Use **Layout** to change dock positions or save a preference. |
| [Make a tileable material](docs/MATERIALS.md) | In **Materials → Surface**, turn on **Wrap brush** and check the seams in a 3 × 3 preview. |
| [Paint terrain](docs/TERRAIN.md) | Choose **Land** to work across four connected tiles and export a tile pack. |
| [Paint on a block](docs/PROJECTION.md) | Open **3D**, brush over a corner and inspect the same texture in the flat view. |
| [Direct an assistant](docs/PAINT-LIVE.md) | Select a layer and drag a rectangle with **R**. Choose **Assistant** and start with inspection only. |
| [Resume work with a different client](docs/HANDOFF.md) | Save a private task checkpoint, then reopen it in a fresh copy with sharing off. |

![A single orange brush stroke crosses two faces in the Materials block preview.](docs/Studio-289-Block.png)

*Materials in 0.289.0.* The same orange stroke appears darker on the left face because of the preview light. The block supports painting and the sphere supports inspection. Custom mesh import and game-engine validation remain open.

## Live editing with an assistant

Use **Assistant** in Paint or Materials to share a selected rectangle or the whole page. A compatible client can inspect the painting, propose a stroke for review or paint live on a selected layer, mask or map. In Materials you can also authorize linked channels. The [painting bridge](docs/PAINT-LIVE.md) provides four tools. Studio has no built-in image generator. You choose the client and model. A client can send previews to its provider. Check its privacy settings before sharing. [Checkpoint and JSON Lines guide](docs/HANDOFF.md). The [vector assistant tests](docs/PHASE-229.md) cover the earlier editing protocol.

In **Vector**, open a saved working copy and press **Ctrl+L** to enable Live for a trusted local client. Studio checks, saves and redraws each committed drawing edit as it arrives. Pose moves update the separate guide. Unsaved manual changes pause assistant writes. Press **Ctrl+L** again to disconnect.

The [optional MCP bridge](docs/PHASE-009.md) is a separate executable built from source. In Vector it offers **89 tools**, including **17** available in read-only mode. Start with `.\build\studio-mcp.exe --config --read-only`. The assistant can [preview expressions](docs/PHASE-101.md) in read-only mode. A writable client can [show an expression beside the drawing](docs/PHASE-102.md), [shift hue](docs/PHASE-108.md) or [match appearance](docs/PHASE-129.md) on multiple objects in one edit. [Connection, permissions and commands](docs/LIVE.md).

## Vector and Figure

Choose **Vector** to work with `.genart` drawings. Press **N** to sketch, **Shift+B** to choose a brush, **V** to edit a path or **F1** for drawing actions. Choose **Figure** for pose guides. Finish any active operation, exit Pose and stop Vector Live before pressing **Ctrl+Tab** to return to Paint.

The examples below use the original vector tools. The Mira screenshots show 0.280.0. Lagoon and Amber Orbit show Phase 099. [Vector and Figure guide](docs/GUIDE.md) · [Pose guide](docs/PHASE-160.md) · [Vector limits and checks](docs/PHASE-280.md)

## Work with a character sheet

The optional [sheet companion](docs/PHASE-230.md) is built from source. Keep front, side, back and three-quarter drawings together. [Preview a shared color](docs/PHASE-237.md), [switch an expression](docs/PHASE-270.md) or [inspect a full-resolution detail](docs/PHASE-271.md). The [Blender handoff](docs/GUIDE.md#blender-reference-scenes) exports measured images and landmarks to four GLB scenes. Blender is optional.

## Draw with Mira

[**Download Mira**](https://github.com/Federic20-collab/Genesis-Art-Studio/raw/refs/heads/main/art/mira-001/Mira.genart) · [**Download the portrait**](https://github.com/Federic20-collab/Genesis-Art-Studio/raw/refs/heads/main/art/mira-001/Mira-Portrait.genart) · [Drawing tests and known limits](docs/MIRA.md)

Open `Mira.genart` with **Ctrl+O** and save a copy with **Ctrl+Shift+S**. Press **Shift+F3** to see the 16 original layers. Add a layer for coat shadows, then select **Raised sleeve** and click **+ Mask** to reproduce the 18-layer example below.

![Mira holding a letter in Genesis Art Studio. The Layers panel shows a sleeve mask and 18 of 128 slots in use.](docs/Studio-280-Mira.jpg)

Open the portrait and press **Ctrl+F11** to study the light and shadows side by side.

![Mira portrait in Studio's color and grayscale comparison view.](docs/Studio-280-Portrait.jpg)

## Try a saved expression

1. Download [**Lagoon-Variants.genart**](https://github.com/Federic20-collab/Genesis-Art-Studio/raw/refs/heads/main/art/eye-001/Lagoon-Variants.genart) and [**Amber-Lift.gaslook**](https://github.com/Federic20-collab/Genesis-Art-Studio/raw/refs/heads/main/art/eye-001/Amber-Lift.gaslook). Keep both extensions. Open the `.genart` drawing with **Ctrl+O**.
2. Press **Shift+F3** to see the **Iris** and **Wing** folders. Press **Ctrl+M** and choose `Amber-Lift.gaslook`. The iris turns amber and the tip of the wing rises 90 pixels.
3. Before saving, press **Ctrl+Shift+F11** and open the same `.genart` file for comparison. The left side shows your edit. The right side shows the saved drawing. **Ctrl+Z** restores both choices together.

To check a preset before changing the drawing, use **File → [Compare saved expression…](docs/PHASE-100.md)**. Choose [Apply or Close](docs/PHASE-103.md) at the top of the right pane. To keep the choices for later, use **File → [Save compared expression as…](docs/PHASE-104.md)**.

![The applied Amber Lift preset on the left raises the upper lid and changes the iris. The saved blue version is on the right.](docs/Studio-099-Review.jpg)

Press **Ctrl+Shift+M** and choose one or more variants. Click [Compare](docs/PHASE-105.md) to review them first or **Apply** to change the drawing immediately. In Layers, choose **Folders → Save shown variants as…**. A [saved expression](docs/PHASE-099.md) records the chosen layers by ID and name. Keep the drawing with it.

<details>
<summary>Explore more vector and figure features by task</summary>

| Task | Try it in Studio |
| --- | --- |
| [Preview a local correction](docs/PHASE-155.md) | Compare a proposed change with the original. Limit it to specific paths and a rectangle, then apply or discard it. |
| [Check a seam](docs/PHASE-154.md) | Compare a path, group, layer or mask with the full drawing. Ask a read-only assistant to measure a gap or overlap between two paths. |
| [Trace a preview pixel](docs/PHASE-153.md) | Ask a local assistant to locate the paths, groups and masks behind a point in its latest preview. Works in read-only mode. |
| [Keep fine outlines](docs/PHASE-159.md) | Use **Shift+wheel** over Width for 0.5 px adjustments. Fitting a drawing to half size turns a 3 px line into 1.5 px. Fractional widths need Studio 0.159.0 or newer. |
| [Check drawing capacity](docs/PHASE-158.md) | Choose **File → Drawing capacity…** to see free objects and layers, paths at the anchor or gradient limit, Undo and Redo counts and the history memory budget. |
| [Check foot contact](docs/PHASE-163.md) | Press **G** in the pose editor to add heels, toes and a floor. Select a foot point and press **Y** to lift it or **T** to plant it. |
| [Adjust body proportions](docs/PHASE-164.md) | In the pose editor, press **S** to cycle between shoulder spacing, torso length and hip spacing. Use **J** and **K** to change the highlighted distance while the ankles stay fixed. |
| [Sketch torso volume](docs/PHASE-165.md) | Press **V** in the pose editor. Adjust the rib cage and pelvis separately, then trace over their faint outlines. |
| [Compare viewpoints](docs/PHASE-166.md) | Choose **Forms → View** in the pose editor. Compare High, Level and Low on the same stance, or adjust pitch and perspective independently. |
| [Tilt a head](docs/PHASE-167.md) | Choose **Head** in the pose editor. Turn the face, adjust the eye line and spacing, then trace over the guide. |
| [Place facial landmarks](docs/PHASE-168.md) | Choose **Head → Face** to place the nose and mouth, adjust the mouth width and set both ears. The landmarks follow head movement. |
| [Look up or down](docs/PHASE-169.md) | Choose **Head → Pitch**. The eyes, nose, mouth and ears follow the head. Hidden marks stay out of the tracing guide. |
| [Plan the hands](docs/PHASE-170.md) | Press **O** in the pose editor. Adjust the angle, width, length and wrist taper of each palm. |
| [Space the fingers](docs/PHASE-171.md) | Choose **Palms → Bases**. Position the four finger starts and flip their order on either hand. |
| [Set finger lengths and spread](docs/PHASE-172.md) | Choose **Palms → Tips** to extend each finger from its base and adjust its angle. |
| [Bend finger joints](docs/PHASE-173.md) | Choose **Tips → Bend**. Adjust two joints per finger while keeping each segment at its original length. |
| [Pose the thumbs](docs/PHASE-174.md) | Choose **Bases → Thumb**. Set a free angle or try a pinch and check whether the index tip is within reach. |
| [Shape the hand](docs/PHASE-175.md) | Choose **Palms → Shape**. Curve the knuckle row, taper each digit and trace an outline that follows the wrist. |
| [Check a grip](docs/PHASE-176.md) | In Pose choose **Contact → Card** to place the thumb and index on opposite faces of a thin object. |
| [Check a stance](docs/PHASE-179.md) | Fit a [shoe](docs/PHASE-177.md), [offset each floor line](docs/PHASE-178.md) and roll about a planted heel or toe. |
| [Move artwork with a limb](docs/PHASE-181.md) | Select paths, open Pose, choose a wrist or ankle and press **Z**. Preview the turn and apply it as one drawing edit. |
| [Fit or bend a sleeve](docs/PHASE-182.md) | Cycle modes with **M**, compare with **B**, and [store the binding](docs/PHASE-187.md) for reuse. An assistant can [propose a movement](docs/PHASE-188.md) for review. |
| [Shape a line](docs/PHASE-190.md) | Press **Shift+W** for movable width points, pressure response, taper and seeded variation. **Shift+S** enables [adaptive stabilization](docs/PHASE-195.md). |
| [Light selected shapes](docs/PHASE-200.md) | Set a shared direction, choose one of [seven treatments](docs/PHASE-206.md) and [recolor linked shapes](docs/PHASE-208.md) while preserving their shading. |
| [Read a whole drawing at one revision](docs/PHASE-220.md) | Compare a complete drawing, pose and lighting with a saved in-memory reference. Protect important paths during a proposal. |
| [Define a reusable character](docs/PHASE-230.md) | Use the offline `studio-sheet` companion to compare four views and preview a shared color on separate native copies. |
| [Check the path limit](docs/PHASE-241.md) | Draw up to 2,048 paths on 128 rows. Check the history budget before a large edit. |
| [Prepare Blender references](docs/PHASE-250.md) | Export four GLB files with measured images, pose guides and swatches. |
| [Recover an unfinished path](docs/PHASE-263.md) | Use **File → Recover draft** and save the recovered drawing under a new name. |
| [Export a detail from a character sheet](docs/PHASE-271.md) | Use the sheet companion to save a face or hand crop at 50%, 100%, 200% or 400%. |
| [Review the development release](docs/PHASE-280.md) | See which checks passed and which hardware and art trials remain. |
| [Attach parts](docs/PHASE-210.md) | Build cuffs, seams, folds, hair and pins from a curve. [Refresh linked copies](docs/PHASE-216.md) and [insert layered drawings](docs/PHASE-218.md). |
| [Control a bend](docs/PHASE-162.md) | Select a limb in the pose editor. **B** changes bend direction, **L** changes the angle limit and **X** applies the side with both endpoints fixed. |
| [Pivot and plant](docs/PHASE-161.md) | In the pose editor press **P** to rotate limbs at fixed length. Press **A** to pin the left, right or both ankles while moving the hips. |
| [Plan a pose](docs/PHASE-160.md) | On a 1000 × 2000 page, load [Weight Shift](art/pose-001/Weight-Shift.gasguides) with **Ctrl+F7**. Press **Ctrl+Shift+F9** to move the joints, then **Enter** to trace. Save the guide separately with **Ctrl+F8**. |
| [Make room for a full figure](docs/PHASE-242.md) | Work with **128 layers including masks** and canvases up to **8192 × 8192 px**. Choose **File → Resize canvas…** and anchor the drawing at the top to add room below. |
| [Reuse a detail](docs/PHASE-150.md) | Press **F1** to save selected paths, insert a saved detail or export the selection as PNG or SVG. |
| [Switch expressions](docs/PHASE-096.md) | Select a layer in a variant folder and use **Ctrl+Page Up** or **Ctrl+Page Down**. [Combine up to 64 folders](docs/PHASE-242.md) in one edit. |
| [Check a saved version](docs/PHASE-083.md) | Save a copy with **Ctrl+Shift+V**. During a comparison, use **F12** to review a change and **Ctrl+F12** to select it. [Restore selected paths](docs/PHASE-085.md) from a related version. |
| [Draw a larger scene](docs/PHASE-241.md) | Studio 0.249.0 holds up to **2,048 objects** across all layers. Use this version or later above the previous 1,024-object limit. [Phase 119](docs/PHASE-119.md) reduces rendering storage and [Phase 120](docs/PHASE-120.md) speeds up zoomed redraws. |
| [Select behind a shape](docs/PHASE-122.md) | In **Edit**, point at overlapping objects. Press **Q** to step through them or **Shift+Q** to go back. [Hollow outlines](docs/PHASE-121.md) let you click through. |
| [Reuse artwork](docs/PHASE-126.md) | Use **Ctrl+C** or **Ctrl+X**. Paste in place with **Ctrl+V** or [at the pointer](docs/PHASE-127.md) with **Ctrl+Alt+V**, even in another drawing in the same window. |
| [Reuse a style](docs/PHASE-128.md) | Copy with **Ctrl+C**, then press **Ctrl+Shift+B** on compatible paths to apply paint and line settings. |
| [Draw from the center](docs/PHASE-125.md) | Choose Oval or Box and press **D**. Drag outward from the center. Hold **Shift** for a circle or square. |
| [Draw precise angles](docs/PHASE-123.md) | Hold **Shift** for 15° steps with Curve and Path. Hold it after starting a drag to [move along one axis](docs/PHASE-124.md). |
| [Bend a curve](docs/PHASE-117.md) | Select one path with **V** and **Ctrl+drag** between anchors to reshape the edge. |
| [Position an anchor](docs/PHASE-115.md) | Select one path with **V**. Right-click a square to move its anchor or a [round handle](docs/PHASE-116.md) to adjust the bend. |
| [Size a selection](docs/PHASE-114.md) | Press **Ctrl+T** to preview an exact width or height for one object or a set. |
| [Align objects](docs/PHASE-110.md) | Add the fixed object last. **Ctrl+Shift+A** aligns paths, [matches sizes](docs/PHASE-113.md), [spaces centers](docs/PHASE-111.md) or [equalizes gaps](docs/PHASE-112.md). |
| [Line up a character sheet](#drawing-a-reference-sheet) | Set shared body and face guides, compare neighboring views and align either eye to a front-view mark. |
| [Adjust color](docs/GUIDE.md#reusing-colors-and-gradients) | Match paint with **Ctrl+K** and replace it with **Ctrl+Shift+K**. Adjust tone with **Shift+K**, [hue](docs/PHASE-107.md) with **Shift+U** or [saturation](docs/PHASE-109.md) with **Ctrl+U**. |
| [Export a detail](docs/PHASE-049.md) | Frame a region with **Ctrl+R**. Set exact bounds, reuse a previous crop or set the output width or height. |
| [Follow an assistant](#live-editing-with-an-assistant) | Press **Ctrl+F6** to follow Live edits. **Ctrl+Shift+F** frames the last change. |

</details>

## Draw and edit

Open [**Amber Orbit**](https://github.com/Federic20-collab/Genesis-Art-Studio/raw/refs/heads/main/art/orbit-001/Amber-Orbit.genart) and press **Ctrl+F11**. Compare the bright rings and the planet's shadow in color and grayscale. Edit on the left, then press **Shift+F5** to swap the two views. The exported colors stay the same.

![Amber Orbit shown in color on the editable left canvas and grayscale on the right, with both panes at the same zoom.](docs/Studio-099-Values.jpg)

Explore [layers and masks](docs/GUIDE.md#organize-a-drawing-with-layers), [symmetry](docs/GUIDE.md#draw-both-sides-together) and [gradients](docs/GUIDE.md#editing-gradient-stops). In [Lagoon Prism](https://github.com/Federic20-collab/Genesis-Art-Studio/raw/refs/heads/main/art/eye-001/Lagoon-Prism.genart), press **Ctrl+F**, enter `#31`, press **Enter**, then **J** to edit the pupil's gradient stops.

## Drawing a reference sheet

Press **Shift+F7** to configure up to four views. Use **F8** for body landmarks and **Ctrl+Shift+F8** for [face levels and eye spacing](docs/PHASE-095.md). **F11** shows another column beside the canvas. Save your layout with **Ctrl+F8** and load it with **Ctrl+F7**.

Export [one PNG per view](docs/PHASE-086.md) with **Ctrl+Shift+P**. For 3D work, **Ctrl+P** creates a ZIP of [textured reference planes](docs/PHASE-087.md) with a [measured height](docs/PHASE-088.md). Extract the ZIP and import `References.obj` into your modeling scene. [Guide to reference sheets](docs/GUIDE.md#drawing-a-reference-sheet).

## Editable drawings and export

Use **Ctrl+S** to keep editable paths, layers, masks and gradients in a `.genart` drawing. **Ctrl+Shift+S** saves under a new name. After an interruption, try **Ctrl+Shift+R** to [recover a local draft](docs/PHASE-007.md).

| Output | Shortcut | Options |
| --- | --- | --- |
| PNG | **Ctrl+E** | Transparent, white or trimmed transparent background |
| [Right pane PNG](docs/PHASE-106.md) | File menu | Export a saved drawing or expression comparison at its own page size |
| PNG region | **Ctrl+R** | **B** for bounds, **R** to reuse, **S** for scale, **D** for exact size |
| SVG | **Ctrl+Shift+E** | Vector outlines for tapered lines |

[All save and export controls](docs/GUIDE.md#editable-drawings-and-export) · [Examples and file formats](docs/PHASE-004.md)

## Build and check

The editor, companion tools, build driver and tests are written in D. The [Windows workflow](.github/workflows/windows-release.yml) sets up the compiler on GitHub and calls the same D driver. Install [DMD for Windows](https://dlang.org/download.html) to build locally. Clone or extract this repository and run the following command from the project folder.

```text
dmd.exe -m64 -i=tools -run check.d
```

Open `build\Genesis Art Studio.exe` after the checks pass. The offline build also tests the examples, file formats, exports, assistant tools, licenses and checksums. The [release workflow](.github/workflows/windows-release.yml) tests the standalone editor without DMD on the search path.

[D build commands](docs/D-BUILD.md) · [Toolchain and checks](docs/TOOLCHAIN.md) · [Architecture](docs/ARCHITECTURE.md) · [File register](PROVENANCE.json) · [All phase guides](docs/)

## Licenses

| Original project files | Terms |
| --- | --- |
| D code, tests, build tools and the release workflow | [BSD Zero Clause License (0BSD)](LICENSE) |
| Documentation, artwork, screenshots and project data | [CC0 1.0 Universal](LICENSE-CC0) |

The [register](PROVENANCE.json) lists the license of each file. The split starts with Phase 020. Material published under CC0 in earlier commits remains available under CC0. The licenses apply to the extent of the contributors’ rights. Your own drawings are yours to license.

External tools, system libraries and third-party material keep their own terms. CC0 does not grant patent or trademark rights. See the [official legal code](https://creativecommons.org/publicdomain/zero/1.0/legalcode.en).

## Recording changes

1. Before creating a project file, enter its path, creation date, creator, source, inputs and license in `PROVENANCE.json`. Mark original text with the applicable SPDX identifier. For drawing and image formats, record the format and the editable inputs in the register. Keep the artwork checks in sync with any new paths.
2. Keep editable originals and review the changes. Check the origin and terms of new inputs and preserve any applicable third-party notices.
3. After reviewing intentional edits, append `--update-hashes` to the check command, inspect the diff and rerun the original command. Commit the reviewed files and checksums together.

The checksum list omits itself. Git preserves each version of the list. Checksums detect changes against a baseline. They cannot establish authorship or clear rights.

Keep private correspondence, personal drawings and local recovery files outside this public repository.
