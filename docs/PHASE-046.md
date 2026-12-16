<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 046 · PNG backgrounds

Choose **Transparent** to use the drawing over a photo or another color. Choose **White** to make every pixel opaque, including the space around the drawing. Each new export starts with transparency selected.

## Export at the current page size

1. Press **Ctrl+E** or choose **File → Export PNG…**.
2. In **Save as type**, choose **Transparent PNG** or **PNG on white**.
3. Enter a filename and choose **Save**.

In Phase 048 or newer, a third choice, [Trimmed transparent PNG](PHASE-048.md), removes clear outer margins while preserving soft edges. The two original choices keep the full dimensions.

## Export at another size

Choose **File → Export PNG at size…**. Enter the [dimensions and alignment](PHASE-045.md), then pick **Transparent** or **White** under **Background**. Choose **Next…**. The file dialog starts with that choice in **Save as type**. You can change it there before saving.

For example, export [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart) twice at **800 × 800** with **Center** selected. Give the files different names. The page fits into 800 × 500 pixels. Each 150 px margin is clear in the transparent file and solid white in the other. Some image viewers display transparent areas on white, so use a checkerboard or a colored background to see the difference.

White sits behind the visible artwork. Soft edges and translucent layers blend into the paper. Masks still hide paint and hidden artwork stays hidden. The exported PNG is a single image. The editable file keeps its layers, page dimensions and original colors. Export leaves Undo, Redo and unsaved edits alone. **Esc** cancels. SVG exports keep their transparent background.

## Live and assistants

For an equivalent read-only PNG, use [studio_preview](PHASE-010.md) with the following arguments.

```json
{
  "output": { "width": 800, "height": 800, "anchor": "center" },
  "background": "white"
}
```

With `output`, omitting `background` gives a transparent PNG. The ordinary half-size preview still defaults to white. The [Live command](LIVE.md) for the example is `preview fit 800 800 center white`. Use `transparent` for the other version. Studio returns PNG data without choosing a destination or changing the drawing revision. The preview limit remains 8 MiB.

## Verification and next check

The tests compare exported PNG bytes with the Live renderer and independently check fractional edge coverage, blank margins, masked gradients and partially transparent Multiply and Screen layers.

In [Phase 047](PHASE-047.md) or newer, press **F5** to check gaps and translucent edges against a checkerboard before exporting. White and transparent PNGs still use the background chosen in the export dialog.

[Back to the guide](../README.md) · [File commands](PHASE-004.md) · [Custom export size](PHASE-045.md)
