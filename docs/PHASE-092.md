<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 092 · Align facial features across views

Press **Ctrl+Shift+F7** or choose **File → Figure guides → Show face guides**. Studio shows three violet lines behind the drawing, centered on each column. The eye line is the longest, the nose line is the shortest and the mouth line sits below it. Zoom in for labels where space permits.

Press **Ctrl+Shift+F8** to open **Set face levels**. Enter three increasing whole numbers between 1 and 99, then choose **Apply**. **Defaults** restores 50%, 70% and 82% in the dialog. **Cancel** leaves the current guides alone. These values are adjustable drawing aids.

## Try it on a figure sheet

1. Press **Shift+F7** and set the [figure height](PHASE-055.md) in head units. The first unit runs from crown to chin.
2. Zoom in on the first head. For a crown at pixel 100 and chin at 200, setting the eye line to 44% places it at pixel 144. The body [landmarks](PHASE-056.md) still measure from crown to ground.
3. Press **F11** to compare columns. All three lines use the same height in both panes. **Ctrl+Shift+F7** hides just the face overlay. **F7** hides the entire guide system.

Clean view, region selection and the eyedropper hide the overlay. It creates no drawing objects, consumes no Undo steps and adds no lines to exported images. In this build the face settings last for the current Studio window.

## Windows verification

On 16 December 2026 hidden Windows dialogs for both face and body settings passed initialization, invalid value, ordering, Defaults and Apply checks. In-memory Windows render targets showed the three custom levels at the expected heights in all four columns and a matching pair of zoomed views at 96, 144 and 192 DPI. Clean view, region selection and the eyedropper hid the guides. The serialized drawing, revision and PNG bytes stayed unchanged. These checks exercised controls and rendering directly, without sending keystrokes to a desktop window.

## Next check

Saving a figure layout currently leaves the face settings behind. Extend portable layouts to remember those settings and their visibility. Verify that older files still load and malformed values cannot partially overwrite an active layout. [Phase 093](PHASE-093.md) preserves these settings and includes the enabled levels in measured view exports.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
