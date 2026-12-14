<!-- SPDX-License-Identifier: CC0-1.0 -->
# Prototype architecture

The first question is whether two people can refine the same stroke without losing work. Test that before investing in larger editing tools.

## Boundaries

| Part | Responsibility |
| --- | --- |
| Document | Store paths in drawing order with stable IDs, readable names, cubic anchors, handles, width values and solid colors. Use double precision in document units. |
| Editor | Select the topmost matching stroke and retain its stable ID. Preview a drag, then record one undoable change when the pointer is released. Cancel restores the original values. |
| View | Keep zoom, pan and screen scale outside the document. Convert pointer positions through the inverse view transform. |
| Windows host | Own the window, message loop, pointer input and DPI changes. Pass document edits to the editor. |
| Renderer | Convert paths to Direct2D geometry at draw time. Rebuild device resources from the document after a lost render target. |
| Storage and export | Plan for a versioned, readable local document. Keep the editable centerline intact when computing a tapered outline for SVG and transparent PNG. |

## Current implementation

[The Windows host](../source/app.d) owns one top-level window and one UI thread. It captures mouse drags and forwards input in client coordinates. The [view](../source/studio/view.d) is independent of Windows. It stores the document coordinate at the center of the viewport, a physical pixel zoom factor, and the monitor scale. The sheet size is fixed at 1600 × 1000 document pixels.

The [workspace](../source/studio/workspace.d) draws the toolbar, a clipped viewport, a palette and a status bar. It uses original minimal D bindings for Direct2D and DirectWrite. The renderer reuses a brush and text formats. It resizes the window target as needed and retries once with a fresh target and brush if Direct2D reports device loss. A failed default target creation triggers a software fallback.

The platform-independent [stroke model](../source/studio/curves.d) stores the session ID, style and geometry. Open curves use two endpoints and two controls. A nonempty [contour](../source/studio/contour.d) supplies the geometry for a closed shape. Each of its 2–16 anchors has an incoming and outgoing cubic control. Boxes and ovals start with four anchors. Closing an open curve preserves the original cubic and adds a straight return segment. The [editor](../source/studio/editor.d) converts the pointer through the view's inverse transform and picks from the top of the drawing order. Selection uses the current array index. Insertion and removal restore order and retain IDs on undo and redo. One drag produces one change record with the before and after values. A canceled gesture restores its original state.

The [palette](../source/studio/palette.d) stores two 24-bit RGB values and separate visibility flags. Hiding one color preserves its value. An open stroke always shows its outline. The host converts between RGB and Windows COLORREF only at the color dialog boundary. A path under construction lives in the editor until committed. Completed shapes and open strokes share the same 512 object slots, IDs, stacking order and 128-entry change history.

The [outline renderer](../source/studio/ink.d) derives an open stroke's outline from arc-length samples. Width is evaluated along the stroke and offsets are applied along the local normal. The renderer closes non-tapered ends with rounded caps. It caches the Direct2D path in document units until the stroke or required sampling density changes. The view transform applies zoom and pan. The page clips ink, while handles can extend onto the surrounding workspace.

For closed shapes, the renderer builds a Direct2D path from cubic segments, fills the interior with the even-odd rule and draws the optional constant-width stroke over the fill. Picking rejects distant objects using their control bounds, then samples edges at a density based on size and zoom. Interior tests use crossing parity only when fill is enabled. A hollow interior lets a pointer reach objects underneath.

Named paths, persistent documents and export remain future work. Keep controls, the grid and the view separate from saved geometry.

## First checks

1. **Blank canvas.** Launch and close cleanly. Resize the window, pan and zoom around the pointer. Verify document-to-screen-to-document round trips and check that navigation leaves document values unchanged.
2. **One tapered curve.** Drag a control handle, undo the drag and verify that the original values return. Save, reopen and compare the path ID, name, geometry, width and color. Confirm that changing zoom leaves the exported shape unchanged.
3. **One original eye, after approval.** Keep the eyelids, lashes, iris, pupil, highlights and shadows independently editable. Compare two revisions after lifting only the outer eyelid corner. Check that the other object records are unchanged.

Start with a blank document. Keep image generators, imported artwork and character project files outside the prototype. Tablet pressure, symmetry, masks, character guides and Blender integration can wait until the art test.
