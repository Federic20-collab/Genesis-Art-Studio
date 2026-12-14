<!-- SPDX-License-Identifier: CC0-1.0 -->
# Prototype architecture

The first question is whether two people can refine the same stroke without losing work. Test that before investing in larger editing tools.

## Boundaries

| Part | Responsibility |
| --- | --- |
| Document | Store paths in drawing order with stable IDs, readable names, cubic anchors, handles, width values and solid colors. Use double precision in document units. |
| Editor | Select objects by ID. Preview a drag, then record one undoable change when the pointer is released. Cancel restores the original values. |
| View | Keep zoom, pan and screen scale outside the document. Convert pointer positions through the inverse view transform. |
| Windows host | Own the window, message loop, pointer input and DPI changes. Pass document edits to the editor. |
| Renderer | Convert paths to Direct2D geometry at draw time. Rebuild device resources from the document after a lost render target. |
| Storage and export | Plan for a versioned, readable local document. Keep the editable centerline intact when computing a tapered outline for SVG and transparent PNG. |

## Current implementation

[The Windows host](../source/app.d) owns one top-level window and one UI thread. It captures mouse drags and forwards input in client coordinates. The [view](../source/studio/view.d) is independent of Windows. It stores the document coordinate at the center of the viewport, a physical pixel zoom factor, and the monitor scale. The current sheet is immutable.

The [workspace](../source/studio/workspace.d) draws the toolbar, a clipped viewport and a status bar. It uses original minimal D bindings for Direct2D and DirectWrite. The renderer reuses a brush and text formats. It resizes the window target as needed and retries once with a fresh target and brush if Direct2D reports device loss. A failed default target creation triggers a software fallback.

The document, editor and storage rows describe future work. Keep platform imports out of the editor and document. In Phase 002, convert the pointer through the existing inverse transform before changing a path. Keep the optional grid out of the saved artwork.

## First checks

1. **Blank canvas.** Launch and close cleanly. Resize the window, pan and zoom around the pointer. Verify document-to-screen-to-document round trips and check that navigation leaves document values unchanged.
2. **One tapered curve.** Drag a control handle, undo the drag and verify that the original values return. Save, reopen and compare the path ID, name, geometry, width and color. Confirm that changing zoom leaves the exported shape unchanged.
3. **One original eye, after approval.** Keep the eyelids, lashes, iris, pupil, highlights and shadows independently editable. Compare two revisions after lifting only the outer eyelid corner. Check that the other object records are unchanged.

Start with a blank document. Keep image generators, imported artwork and character project files outside the prototype. Tablet pressure, symmetry, masks, character guides and Blender integration can wait until the art test.
