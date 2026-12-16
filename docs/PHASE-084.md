<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 084 · Review changes between drawings

Open [Compare saved drawing](PHASE-083.md) with **Ctrl+Shift+F11**. Choose an earlier version of the active drawing. Press **F12** for the next change, or **Shift+F12** for the previous one. These commands also appear under **File** during comparison.

Both panes frame the visible positions of the object in the two versions. Look in the status bar for the change number and stable ID. For example, comparing [Lagoon A](../art/eye-001/Lagoon-A.genart) and [Lagoon B](../art/eye-001/Lagoon-B.genart) shows `1 / 1   Changed #100`.

| Status | Meaning |
| --- | --- |
| Added | The ID appears only in the working drawing. |
| Changed | The same ID has different stored data, such as a point, paint, name, visibility or layer. |
| Reordered | Its data matches, but the object crossed another surviving object in the stack. |
| Removed | The ID appears only in the saved drawing. |

The list follows working draw order, then any removed objects in saved order. Navigation wraps. A move and a color change on one object count once. Hidden objects stay hidden. If both sides have no visible version to frame, the view stays put. Locked objects remain locked.

The comparison uses object IDs. For unrelated drawings, equal IDs may describe different artwork. Page and layer settings without an object change do not get an object ID.

Navigation leaves selection and history in place. Press the shortcut again after a Live edit or Undo to review the current differences.

## Windows verification

On 16 December 2026 a background Windows test compared both 137-object Lagoon versions. The first step framed exactly one change, ID 100. Selection stayed on ID 67 with the original revision and no Undo step. Accepting the other scene cleared the change list. Undo and backward navigation found ID 100 again. The object test also visited the endpoints of a 1,024-change comparison.

## Next check

An artist may want an earlier contour while keeping the new paint. Test bringing back just the path of a matching object with a single Undo. Block missing, hidden, protected, incompatible or out-of-bounds paths. [Phase 085](PHASE-085.md) adds explicit review selection and restoration of selected paths with one Undo.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
