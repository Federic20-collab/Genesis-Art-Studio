<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 015 · Named groups

Groups let you return to a selection after saving and reopening a drawing. Each part keeps its original position in the painting order. An iris and its highlights can share a group even when other objects sit between them.

## Organizing a drawing

1. In **Edit**, choose one or more visible, unlocked objects. Press **Ctrl+G** or open **Objects → Groups** and click **Group…**.
2. Enter a group name and press **Enter**. An existing name adds the selected parts to that group. Names are case-sensitive and use the same length and character rules as object names. A part can belong to one group at a time.
3. Click a group to select all its editable members. Ctrl-click toggles a group and Shift-click selects a range. **Ctrl+Enter** in search selects editable members of matching rows. The number in each row includes protected and hidden members.
4. Use **Ctrl+Shift+G** or **Ungroup** to clear membership for the current selection. Save with **Ctrl+S**. To rename an entire group, reveal and unlock its members, select the group and assign the new name.

Use the eye and lock icons to affect all members of a row, including the **Ungrouped** row. An orange mark below an icon indicates mixed states. Clicking a mixed eye hides all members. Clicking a mixed lock locks them all. Click again to show or unlock everyone in that row. The individual controls remain available in Objects. Each group action supports Undo.

## Working from names

In a copy of Lagoon, open **Groups** and click **By prefix**. This command assigns the part of each name before the first slash, trimming the adjacent spaces. For example, `Pupil / border` becomes a member of `Pupil`. It skips objects already grouped or locked, and names with an empty prefix or suffix. Clear the group filter to enable this drawing-wide operation. The two original studies stay unchanged.

## Storage and Live

A drawing with any named group uses `GenesisArtStudio 3`. Each record includes the [version 2 state](PHASE-008.md) followed by `group "Pupil"` or `group -` before the width. Older versions of Studio that only understand formats 1 and 2 cannot open format 3. Removing the last group restores the earliest format that represents all remaining state. SVG writes escaped `data-group` attributes on individual paths. Drawing order and raster output are independent of group names.

Use `studio_group` with `revision`, an array of unique `ids` and a `group` string. The empty string clears membership. The [Live pipe](LIVE.md) uses `REV group N IDS… "Name"` or `REV group N IDS… -`. An unknown ID, repeated ID, lock or invalid name rejects the entire edit. The bridge exposes the group on object inspections and includes it in object searches. Replacing an existing object through `put` retains its group.

## Verification

The [group tests](../tests/group_tests.d) cover up to 512 distinct names, mixed protection states, group filters, range selection, duplicates and Undo. File and recovery checks preserve Unicode names. The [eye test](../tests/eye_tests.d) verifies that grouping all 137 parts of Lagoon B makes 13 groups and yields identical PNG bytes. A separate Windows test renamed the seven Pupil parts together on a disposable copy. The saved text preserved all object names, geometry, paint and stacking positions.
