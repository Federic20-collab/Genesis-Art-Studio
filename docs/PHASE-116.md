<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 116 · Position Bézier handles

Adjust the bend of a path without moving its anchors.

## Edit a bend

Press **V**, select one path and right-click a round handle. Enter X or Y, or use the buttons to step by one drawing pixel. The preview updates as you type.

If a handle is hidden under its anchor or sits off the page, right-click the square. Choose **Position incoming handle…** or **Position outgoing handle…**. [Position anchor…](PHASE-115.md) still moves the square together with its handles.

## Choose how the opposite handle moves

| Option | Effect on a closed path |
| --- | --- |
| Leave the other handle in place | Adjust only the handle you chose. |
| Align and keep the other length | Keep the partner at its original distance on the opposite side of the anchor. The edited handle must have a direction. |
| Mirror direction and length | Put the partner directly opposite at the same distance. |

Open curves have a single handle at each end. They use independent movement. Handle coordinates can be negative or extend past the page. Enter up to six decimal places. Each coordinate must stay within ±100,000,000 drawing pixels.

Switching modes always starts from the original node. **Apply** records both handles in one edit. **Ctrl+Z** reverses it. **Cancel** leaves the curve unchanged. The mode applies only to this edit.

## Assistant editing

The existing [`studio_point`](PHASE-009.md) tool uses `kind` set to `in` or `out`. Omit `coupling` for independent movement. Use `link` to align the partner or `mirror` to match both lengths. For an open curve, use `out` at node 0 or `in` at node 1.

```text
42 out 17 0 200 -20.75 mirror
```

This [Live](LIVE.md) example adjusts the outgoing handle of the first node on closed path 17 at revision 42. A failed partner calculation rejects the entire edit.

## Windows verification

A native dialog test moved a handle to (200, −20.75) around an anchor at (200, 200). Mirroring put the other handle at (200, 420.75). Aligning kept its original 40-pixel length. Switching back to independent restored the original partner. Tests also checked both open endpoints, invalid values, Cancel and Undo.

## Next check

Reshaping an edge by its controls requires knowing which handle affects the point of interest. Test dragging a point on the edge itself, keeping the endpoints and neighboring edges fixed, with Cancel and one Undo. [Phase 117](PHASE-117.md) adds direct edge dragging and a corresponding assistant command.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
