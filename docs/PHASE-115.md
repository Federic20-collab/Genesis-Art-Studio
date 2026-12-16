<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 115 · Position an anchor

Move one point on a closed shape or an open curve while keeping all other anchors in place.

## Raise one corner of the eye

1. Open [Lagoon A](../art/eye-001/Lagoon-A.genart) and use **Save as** for a working copy.
2. Press **V**, select **Upper lid / wing** and right-click the outer square at (1468, 324).
3. Choose **Position anchor…**. Leave X unchanged and enter **234** for Y. The preview raises that corner by 90 drawing pixels.
4. Choose **Apply** to keep the change or **Cancel** to discard it. Use **Ctrl+Z** for Undo. Compare the result with [Lagoon B](../art/eye-001/Lagoon-B.genart).

## Coordinates

X increases to the right and Y increases downward from the upper-left corner of the page. Enter coordinates with up to six decimal places, using a period as the separator. **Left 1**, **Right 1**, **Up 1** and **Down 1** move by one drawing pixel regardless of zoom. An untouched coordinate keeps its full precision.

Both adjacent handles follow a closed shape’s anchor. An open endpoint carries its own handle. Other anchors and gradient endpoints stay in place. The editor disables **Apply** if the point is unchanged, outside the page or would leave a handle beyond the drawing format’s limits.

## Live and assistant editing

Use the existing [`studio_point`](PHASE-009.md) tool with `kind` set to `anchor`. Use the current revision, object ID and zero-based node index. For Lagoon A, the upper lid is object 100 and the outer corner is node 3.

```text
42 anchor 100 3 1468 234
```

This [Live](LIVE.md) example assumes revision 42. A successful edit saves immediately.

## Windows verification

Hidden controls exercised the 90-pixel lift, fractional coordinates, one-pixel steps, invalid entries, an untouched higher-precision coordinate and the top page edge. The preview, Apply and Redo matched the 137 paths in Lagoon B. Undo restored Lagoon A and the two original files retained their bytes. Separate tests covered both ends of open curves and a move that would exceed handle limits.

## Next check

An anchor moves its attached handles together. Changing the bend independently still requires dragging a circle or issuing an assistant command. Test precise handle entry with independent, aligned and mirrored partner movement, including a handle outside the page. [Phase 116](PHASE-116.md) adds handle positioning and partner controls.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
