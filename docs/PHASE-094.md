<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 094 · Align artwork to a face level

Select one or more paths, press **A** and choose **Center on eyes**, **Center on nose** or **Center on mouth**. The selection moves vertically as one unit. Each object's horizontal placement stays the same. The face lines appear when alignment succeeds.

Set the [face levels](PHASE-092.md) first with **Ctrl+Shift+F8**. Studio uses the vertical center of the selected paths, including curve extrema. Select both eyes together to preserve a deliberate difference in height. Align them separately if each should be centered on the same line.

One move uses one Undo step. Repeating the command on an aligned selection leaves the drawing alone. The same [alignment limits](PHASE-061.md) apply to locked objects and moves outside the page.

## Assistants

Call `studio_guides` with `{"face":true}` for the current drawing revision, `faceVisible` and the three pairs of `percent` and `y` values in `face`. This works in read-only mode. The unextended request and the original [Live](LIVE.md) `guides` response remain available.

For an authorized edit, pass the exact `y` coordinate and its matching name to [studio_align_guide](PHASE-062.md). For example, on a sheet with the crown at 100 and chin at 200, an eye line at 42% gives this request for two paths at revision 42.

```json
{"revision":42,"ids":[17,25],"guide":"eyes","position":142}
```

A successful Live move saves immediately. It leaves the user's guide visibility alone. If the guide moved after inspection, the request returns `guide-changed`. Read the current levels again before deciding whether the move still makes sense.

## Windows verification

On 16 December 2026 the Windows tests verified a four-column custom response, a held request, stale position rejection and the original guide read. The assistant used one request to inspect a 1537 × 911 sheet. It aligned a test path to all three fractional heights, checked the saved anchor, refused outdated positions and returned unchanged for repeated moves. The other path stayed in place. The workspace test moved two paths and a gradient together and restored the original bytes with one Undo. The controls were checked through the application code without opening a desktop menu.

## Next check

Centering both eyes leaves their horizontal spacing entirely manual. Give the front view adjustable paired eye positions measured from its own axis. Verify that changing the spacing preserves the other facial heights and leaves existing drawings alone. [Phase 095](PHASE-095.md) adds adjustable paired eye centers, horizontal alignment and measured X positions.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
