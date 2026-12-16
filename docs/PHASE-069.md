<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 069 · Find the last Live change

If a small assistant edit is hard to spot, press **Ctrl+Shift+F** or choose **File → Frame last Live edit**. Studio centers the changed area and zooms to it. Your selection stays in place. Press **Shift+F** to see the selected objects or **F** to return to the whole page.

## Which area appears

- A new or moved path is framed at its new position. A change to several objects includes all their visible paths.
- A hidden or deleted path uses the place where it was visible before the change.
- An insertion does not enlarge the frame to include unaffected objects that simply shifted in the list. Reordering includes the objects whose stacking order crossed.
- A color, gradient or control point change frames the affected paths. This shows the shapes involved, without measuring individual changed pixels.

The command works for accepted Live requests and watched file changes. Inspection, a rejected edit or an unchanged command leaves the previous location intact. If an accepted update affects no visible paths, there is no area to visit. A new Live session starts with an empty location. The command never writes the drawing or creates an Undo entry.

## Windows verification

On 16 December 2026 the Windows candidate opened an isolated copy of Lagoon Prism with only Windows directories on PATH. With the large reflection (67) selected, a Live move of the small reflection (69) saved immediately. Ctrl+Shift+F centered the changed reflection at 1950.6% and kept object 67 selected. The revision, file hash and update count held steady. F returned to 54.1%. One Undo and Save restored the original SHA-256.

## Next check

An artist watching a series of small changes still has to press a shortcut after each one. Test an optional follow mode that brings distant changes into view automatically. Leave the camera steady for nearby edits and make it easy to return to manual navigation. [Phase 070](PHASE-070.md) adds opt-in tracking with a stable margin around nearby edits.

[Live editing](LIVE.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
