<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 004 · Editable drawings and transparent export

14 December 2026 · Local Windows x64 prototype

## Save a first drawing

1. Draw a curve with **B**, bend it with the round handles and choose a taper. Press **F2** to give it a name. Enter commits the name and Escape cancels. In a wide window you can also click the selected object's name beside **File**.
2. Press **Ctrl+S** and choose a local filename. Windows supplies the `.genart` extension. A star in the title indicates unsaved edits. The wide status bar also shows the save state.
3. Try another edit, then undo. Returning to the saved revision clears the star. Panning, zooming and changing the grid leave the drawing unchanged.
4. Choose **File → Open** and select the drawing. Studio fits the page and opens a nonempty drawing in Edit mode. Click an object to see its name and editable controls.
5. Keep the editable drawing and export a copy when needed. Exporting leaves the saved revision unchanged.

| File command | Shortcut | Result |
| --- | --- | --- |
| New | Ctrl+N | Start with a blank 1600 × 1000 page. |
| New canvas size | File menu | Choose a [preset](PHASE-041.md) or enter [custom dimensions](PHASE-042.md) before drawing. |
| Resize canvas | File menu | [Change the page](PHASE-043.md) around existing artwork or [scale it to fit](PHASE-044.md). Undo and Redo include the page and the drawing. |
| Open | Ctrl+O | Read and validate a local `.genart` document. |
| Save | Ctrl+S | Write the current project. The first save asks for a filename. |
| Save as | Ctrl+Shift+S | Choose a destination and continue editing that file. |
| Export PNG | Ctrl+E | Write a PNG at page size and 96 DPI. [Choose transparent or white](PHASE-046.md) in **Save as type**. |
| Export PNG region | Ctrl+R | [Frame a rectangular area](PHASE-049.md) at document scale and export a PNG. |
| Export PNG at size | File menu | [Fit the page into a PNG](PHASE-045.md) with exact pixel dimensions and a choice of background. |
| Export SVG | Ctrl+Shift+E | Write vector paths with stable IDs and title elements. |
| Rename object | F2 | Rename a selected curve or closed shape. Undo and redo include name edits. |

Finish a draft with Enter after placing at least three points or cancel it with Escape before using file commands. Unsaved changes trigger a Save, Discard or Cancel decision before New, Open or Close. There is no autosave or crash recovery. Save regularly.

## Working on the same drawing

Use the same `.genart` file in turn. Save a separate revision before handing it over. Identify an object by both name and ID. To move one control in a text editor, change only its coordinate pair, save as UTF-8 and reopen the new revision in Studio. Compare the records to confirm which objects changed.

A normal Save compares the file on disk with the last open or save. If another editor changed it or the file is unavailable, Studio offers Save as. Use a distinct name to keep both versions. There is no automatic merging, file locking across sessions or background synchronization.

## Version 1 format

The native drawing is UTF-8 text. The following two records demonstrate the order of the fields.

```text
GenesisArtStudio 1
canvas 1600 1000
objects 2

curve 1 "Arc"
  width 16 taper both
  stroke #1B1B25 on fill #77C8F2 on
  cubic 100 300   250 100   650 100   800 300

shape 2 "Triangle"
  width 8 taper even
  stroke #1B1B25 on fill #77C8F2 on
  nodes 3
  node 300 500   350 600   400 500
  node 600 500   500 500   550 600
  node 450 800   500 700   400 700

end
```

- Records run from back to front. The count must match the records. IDs must be unique integers from 1 through 4294967294. Renaming or deleting another object leaves existing IDs intact.
- A quoted name occupies 1–48 UTF-16 code units. Use visible characters without double quotes, control characters or leading or trailing spaces.
- Each point is an **x y** pair in document pixels from the upper left. A cubic lists start, first control, second control and end. Each closed node lists anchor, incoming control and outgoing control. The final segment returns to the first anchor.
- Open curves use a width of 1–96 px and one of `even`, `start`, `end` or `both`. Closed contours use constant outline width. RGB values and visibility are independent. The stored fill of an open curve becomes visible when closed if enabled.
- Coordinates use a decimal point. The writer uses up to 18 significant digits. It checks the recovered binary64 values against the source before writing. Anchors must lie on the page. Absolute control values are limited to 100 million document units.
- The parser accepts up to 4 MiB, 512 objects and 2–16 nodes per closed contour. Closing an existing cubic creates two nodes. Interactive Path construction takes at least three. Undo history, selection, zoom, pan, grid, active tool and pen preferences remain local to the session.
- The reader validates the entire file before installing a drawing. A write stages a sibling with the suffix `.writing`, flushes and closes it, then requests replacement. A pre-existing staging file blocks that write. Save under another name if necessary.

## Export behavior

By default both formats use the full page and leave out control handles, selection and grid. PNG defaults to a transparent background at document scale. Studio can also export a fitted size or add white paper to the PNG. The SVG uses a transparent viewport, cubic closed shapes and filled outlines for tapered strokes. Exported positions are rounded to five decimal places. Keep the native project to edit the centerline or change the taper later. Studio opens its own format only.

## Verification

- [Document tests](../tests/document_tests.d) check 12,000 numeric round trips, saved-revision tracking, Unicode names, editing after reload, stable IDs, rejected malformed or truncated input, collisions, external modifications and preservation of an existing drawing when validation fails. A capacity test round-trips 512 shapes with 16 nodes each.
- [The build check](../check.d) compares complete SVG files against approved hashes to verify object order, XML escaping, geometry and paint. It decodes the PNG independently and checks size, transparent areas, a partially transparent edge and overlapping fill and outline colors.
- In the Windows app, a test document with a tapered curve, filled oval and hollow box reopened with editable handles. Renaming the oval through F2 and saving a copy changed only the object's name. Exporting with the selection visible produced the same PNG bytes as the automated export. The SVG changed only in the object title.
- The copy reopened with the new name. Moving a single handle, canceling the New prompt and saving updated only that handle's two coordinates. Verification used temporary geometry. No character artwork or external images were added.

## Origin

Current code and tests use [0BSD](../LICENSE). Original artwork and documentation use [CC0-1.0](../LICENSE-CC0). The project [register](../PROVENANCE.json), [checksums](../SHA256SUMS) and local `build/BUILD.json` cover source and build provenance. The native format and exports carry drawing data. They do not assign a license to an arbitrary user's work. Record any original artwork intended for this project separately in the register before including it.

The original D bindings use the installed Windows SDK. The file workflow follows Microsoft's [common dialog structure](https://learn.microsoft.com/en-us/windows/win32/api/commdlg/ns-commdlg-openfilenamew) and [file replacement flags](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-movefileexw). The PNG implementation follows the [Windows Imaging Component encoding model](https://learn.microsoft.com/en-us/windows/win32/wic/-wic-creating-encoder) and [bitmap source interface](https://learn.microsoft.com/en-us/windows/win32/api/wincodec/nf-wincodec-iwicbitmapframeencode-writesource). The system libraries stay external under their own terms.
