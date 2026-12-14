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

Only the Direct2D factory binding and Windows test exist at Phase 000. The rest of the table describes the proposed design. The editor and document should have no Win32 or Direct2D imports. A single UI thread can own the first window and the Direct2D factory.

## First checks

1. **Blank canvas.** Launch and close cleanly. Resize the window, pan and zoom around the pointer. Verify document-to-screen-to-document round trips and check that navigation leaves document values unchanged.
2. **One tapered curve.** Drag a control handle, undo the drag and verify that the original values return. Save, reopen and compare the path ID, name, geometry, width and color. Confirm that changing zoom leaves the exported shape unchanged.
3. **One original eye, after approval.** Keep the eyelids, lashes, iris, pupil, highlights and shadows independently editable. Compare two revisions after lifting only the outer eyelid corner. Check that the other object records are unchanged.

Start with a blank document. Keep image generators, imported artwork and character project files outside the prototype. Tablet pressure, symmetry, masks, character guides and Blender integration can wait until the art test.
