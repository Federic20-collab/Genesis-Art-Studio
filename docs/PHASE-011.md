<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 011 · Transforming objects

1. Select a visible, unlocked object. In a copy of Lagoon, **Ctrl+F**, `#67` and **Enter** select the large reflection.
2. Press **T** or click **Transform** at the bottom of Objects. Drag inside the frame to move. A square resizes around the opposite side or corner. The round grip rotates around the center.
3. Hold **Shift** during a resize for uniform scaling, or during a turn for 15° steps. Release to record a single Undo step. **Esc** during the gesture restores the starting object. **Esc** after release returns to Edit.
4. Use **Ctrl+arrow** to move a drawing pixel, or **Ctrl+Shift+arrow** to move ten. **Shift+H** reflects left and right, **Shift+V** reflects top and bottom, and **Shift+R** turns clockwise 90°.

The frame follows the actual curve with a margin for the stroke and handles. The margin stays large enough to grab at low zoom. Dragging past the page limit keeps the last valid result. Use the flip buttons for a reflection. Width, taper, paint, ID, name and stacking order survive these operations. The frame aligns with the page again after each turn.

## Assistant editing

The [Live protocol](LIVE.md) accepts `REV transform ID SX SY DEGREES [PX PY]`. For example, `REV transform 67 0.8 0.8 -15` shrinks the reflection to 80 percent and rotates it 15° counterclockwise. Replace `REV` with the current revision. The MCP tool `studio_transform` takes `revision`, `id`, `scaleX`, `scaleY`, `degrees` and an optional `pivot` array with two drawing coordinates. Both routes use the same operation.

Scale magnitudes range from 0.001 to 64. Use a negative factor for reflection. Degrees range from −3600 to 3600. The default pivot is the center of the geometric bounds. Scaling comes first. The operation rejects any result that puts an anchor outside the sheet. No file format changes are needed.

## Verification

The [geometry tests](../tests/transform_tests.d) sample 500 cubics, check exact quarter turns and compare transformed points on both open and closed paths. They cover zoom, grip targeting, cancellation, Undo, invalid scales, page limits and protected objects. The Live and MCP tests exercise the shared operation through both interfaces. In the Windows preview a disposable copy returned to its saved state after resizing, turning and nudging the reflection, then undoing three times.
