<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 040 · Pencil and layers

This Windows milestone brings together Phases 022 through 039. Choose **File → About Genesis Art Studio** to check for **Phase 040** and **version 0.40.0**. The optional D assistant bridge reports the same version.

[Download the Windows x64 editor](https://github.com/Federic20-collab/Genesis-Art-Studio/releases/latest/download/Genesis-Art-Studio.exe) · [Download Amber Orbit](https://github.com/Federic20-collab/Genesis-Art-Studio/raw/refs/heads/main/art/orbit-001/Amber-Orbit.genart) · [Build from source](TOOLCHAIN.md)

![The Layers panel shows the three effects clipped to the planet in Amber Orbit](Studio-040.jpg)

## Try a lighting change

1. Run the standalone editor and choose **File → Open**. Open **Amber-Orbit.genart**, then use **File → Save as** for a working copy.
2. Press **Shift+F3**. The drawing has eight layers and 110 objects. The locked layers hold the background and the near side of the rings.
3. In **Planet light**, click the eye beside **Cloud belts**. The stripes disappear while the rings and moons stay visible. Click again to bring them back.
4. Select **Night side** and lower **Layer opacity**. The shadow fades. **Multiply** darkens the planet and **Screen** adds the highlight on **Sunlit mist**. The three upper layers all clip to **Planet**.
5. Choose **Folders → Duplicate folder** to try another lighting treatment. Studio adds four layers and 23 objects. Hide the original folder while you work on the copy. Switch their eyes to compare the two versions.
6. Save the editable drawing with **Ctrl+S**. Export a transparent PNG with **Ctrl+E** or an SVG with **Ctrl+Shift+E**.

## What's new since Phase 021

| Phases | Try this |
| --- | --- |
| 022–027 | Choose [Pencil](PHASE-022.md) with **N**. Try a [brush](PHASE-027.md), [steady a stroke](PHASE-024.md), edit [pressure](PHASE-026.md) or use the [vector eraser](PHASE-025.md). [Ink coats](PHASE-023.md) keep translucent joins even. |
| 028–030 | Draw with [mirror](PHASE-028.md), [radial](PHASE-029.md) or [kaleidoscope](PHASE-030.md) symmetry. Each repeated stroke takes one Undo step. |
| 031–035 | Arrange [layers](PHASE-031.md), adjust [opacity](PHASE-032.md) and [blending](PHASE-033.md), and limit paint with [clipping](PHASE-034.md) or [editable masks](PHASE-035.md). |
| 036–039 | [Organize layers in folders](PHASE-036.md), [hide or move a folder](PHASE-037.md), [drag to reorder](PHASE-038.md) or [duplicate a stack](PHASE-039.md). |

## Try a brush

Press **N**, then **Shift+B**. Choose the fifth starter brush and press **W**. The orange graph shows how the width changes along a stroke. Adjust a point, finish the profile and draw on a new layer. Saved personal brushes can differ from the starter set.

![The coral Pencil brush with its nine pressure controls](Studio-040-Brushes.jpg)

## Compatibility and checks

The editor runs on Windows x64 without DMD or an installer. The executable is unsigned. Compare the output of `Get-FileHash .\Genesis-Art-Studio.exe` with the SHA-256 file from the [same release](https://github.com/Federic20-collab/Genesis-Art-Studio/releases).

Keep the original file when moving between releases. Studio opens drawing formats 1 through 16 and writes the earliest compatible format. Amber Orbit uses format 15. Hiding a folder uses format 16. The Phase 021 editor cannot open those files. The current limits are 16 layer rows including masks and 512 objects. Revisit these limits when larger drawings make it hard to keep alternate versions in one file.

[Live](LIVE.md) saves each accepted assistant change and returns the revision for the next edit. Manual changes need a save before Live resumes. Rebuild the [optional bridge](PHASE-009.md) for all 37 tools. The public download contains the editor alone.

The offline checks load the [source example](../art/orbit-001/Amber-Orbit.genart), duplicate the complete folder, undo it and compare the saved drawing byte for byte with the original. The release workflow also launches the executable by itself with only Windows directories on the search path.
