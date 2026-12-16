<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 078 · Select matching paint

Choose **Edit** and select an object. Click **Stroke** or **Fill**, then press **Ctrl+K** or choose **File → Select matching color**. The status bar shows the channel, hex color and number of selected objects.

- **Stroke** looks for that outline color on open paths and closed shapes.
- **Fill** looks for that color in a flat fill or any active gradient stop. To search from a particular stop, press **J**, choose the stop and press **Ctrl+K**.
- With nothing selected, the current paint color supplies the search.
- The match uses exact stored RGB values across visible, unlocked artwork. Opacity is independent, so a transparent gradient stop still matches. Masks and disabled paint stay out of the results.

Each object enters once. The starting object stays primary when it matches. If there are no results, your selection stays in place. Looking for a color makes no changes to the drawing or Undo history.

The command selects whole objects. [Shift+K](PHASE-076.md) adjusts all enabled colors in the chosen channels, including the other stops of a selected gradient.

## Windows verification

On 16 December 2026 the Windows candidate opened a separate Lagoon Prism copy with only Windows on the launch path. An independent count in the drawing file found nine white fills. The background editor test selected exactly 67, 68, 69, 72, 74, 77, 78, 82 and 85 and kept reflection 67 primary. All 137 objects, the revision, the saved state and Undo stayed unchanged. The workspace test also searched from a partially transparent middle stop.

## Next check

An assistant currently needs to inspect shapes individually to find a shared paint color. Test a read-only query that returns the same IDs in drawing order without changing the artist’s selection. Include duplicate gradient stops and the largest supported set. [Phase 079](PHASE-079.md) adds the read-only search and tests maximum capacity.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
