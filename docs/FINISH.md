<!-- SPDX-License-Identifier: CC0-1.0 -->

# Finish a painting

Start with a [painting](PAINT.md). Use **Ctrl+S** and an unused name to make a working copy. Press **L** or choose **Layers**. The arrows below the tabs move between color layers. Layer 1 is the bottom of the painting. **Back to tools** returns to the palette.

## Keep a clean edge

1. Paint a solid shape on its own layer. Enable **Keep alpha**. Use a wide airbrush across the boundary. Color changes inside the shape and the exact existing opacity stays in place. Erasing, clearing and moving the paint are blocked until you turn this off.
2. For a separate highlight, choose the next layer up and enable **Clip below**. Paint across the boundary again. The highlight is visible only over the base. Several consecutive clipped layers can share the same base. Hiding that base hides the group. Clip below preserves the group's opacity. The upper paint can still extend beyond the visible edge.
3. Choose **Paint mask**. Brush over part of the highlight to hide it. Erase the mask to bring it back. **Invert** reverses which areas show. **Return to paint** restores the color target. **Mask** switches the effect off and on without losing the mask. Each layer has its own mask.
4. Enable **Protect hidden paint** to keep covered pigment safe when painting on that color layer. A partially covered pixel receives a reduced amount. Switching off the mask disables this protection. The ordinary **Lock** protects both color and mask for the current session.

Keep alpha preserves an existing soft halo. Start it before shading, or use a separate mask to repair a boundary. **Mask from alpha** in Area copies the layer's current coverage into the mask within the selection. This compounds the opacity of partially transparent edges. Inspect them before applying.

## Light and color

Click the blend name to cycle through Normal, Multiply, Screen, Overlay, Soft light, Add and Color. Color uses the source hue and chroma with the backdrop's linear luminance and limits out-of-gamut channels. **Opacity** controls the layer contribution. **Light**, **Contrast** and **Chroma** turn on **Grade**. Use Grade to compare with the original colors.

For an adjustment layer, pick an empty layer above the paint and choose **Grade below**. Adjust the visible paint underneath with the same controls. Use the layer's mask and opacity to control where and how strongly the adjustment applies. Its own paint is set aside while this option is on. Turning it off restores that paint and leaves any enabled local grade in place. Grade below and Clip below are mutually exclusive. The vector backdrop and material values remain separate.

## Edit an area

Choose **Area → Select** and drag a rectangle. **Step** sets the amount for Grow, Shrink and the direction buttons. **Fill** uses the current paint or value and brush opacity. **Clear** removes paint or resets scalar values to zero. With no rectangle, these actions affect the whole page. Feather softens the inner boundary for these area operations. The selection boundary for ordinary strokes stays rectangular.

Use the arrows, flips and quarter turns on a selected rectangle to move or transform it. Rotation keeps the upper left corner fixed. Stay within the page. The source is cleared and color is composited over the destination outside the original rectangle. Mask and material data replace destination values. Move a layer's paint and mask separately. Disable alpha and hidden paint protection before transforming color.

Use **Original** and **Edited** to compare the preview. From the edited view choose **Apply** or press Enter. Choose **Discard** or press Escape to cancel. Applying an area edit makes a single undo step. Layer settings take effect immediately and also support undo.

## Change a recorded stroke

Choose **History** on the target layer or mask. Use **First**, **Latest**, **Earlier** and **Later** to browse the current branch's brush strokes. Erasers, area operations and layer settings remain in the journal and are skipped by the picker.

**Use recorded brush** recalls the original settings. Change color or value, diameter and opacity, then choose **Save revision** with a new filename. Studio replays the journal with those changes, including later smudges that depend on the earlier paint. It checks the replay before writing the new file. The original project stays available. If a changed stroke prevents a later edit from replaying, the revision can be refused. Unlock layers before revision. Full replay may take time on a long painting.

## Color and exchange

Color layers use linear sRGB primaries with premultiplied 16-bit components. Contrast pivots around 18% linear light. Light shifts by up to half the channel range. Numerical maps and masks remain linear scalar values. The white canvas background is a viewing aid.

**Ctrl+E** writes a flattened 8-bit PNG of the visible result. The editable project keeps its complete journal. **File → Import PNG as painting** decodes a PNG through Windows into 8-bit straight color and alpha and starts a new project. Treat input as sRGB. There is no custom ICC conversion, high-bit-depth interchange or recovery of layers from PNG. Fully transparent pixels lose hidden RGB. Near zero alpha, small premultiplication errors may grow when converted to straight color.

The automated checks cover blend midtones, transparent edges, alpha protection, reversible masks and grades, selected transforms, dependent stroke replay and a PNG round trip. The round-trip fixture allows one 8-bit step per component. It does not establish that tolerance for arbitrary profiles or every near-transparent color.
