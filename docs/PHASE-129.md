<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 129 · Match appearance through Live

Give an assistant a source object and a set of destinations in the same drawing. Studio can copy the source appearance in one saved change while keeping the private clipboard local to the editor.

## Example

Ask a writable assistant to “use the appearance of the large leaf for both smaller leaves and keep their outlines in place.” Inspect the drawing with `studio_objects` and `studio_get` first. Use the actual IDs and current revision in place of these example values.

For a source with ID 17 and destinations 20 and 23 at revision 42, call `studio_match_appearance` with these arguments.

```json
{"revision":42,"source":17,"ids":[20,23]}
```

The [Live command](LIVE.md) for the same edit is `42 match-appearance 17 2 20 23`. A successful change returns `ok 43 saved`. Repeating it with revision 43 returns `ok 43 unchanged` when the targets already match.

## Limits

All objects must be visible, editable and outside mask rows. Use a separate source and up to 1,023 unique destination IDs. A locked path, mixed kind or invalid gradient mapping cancels the entire request. If the drawing changes, read the new revision and check the intended objects again. Let the artist finish any active gesture first.

[Paste appearance](PHASE-128.md) describes the pressure and gradient mapping. The assistant uses objects in this drawing only. The command cannot read or replace copied paths and is unavailable in read-only mode.

[Live tests](../tests/live_tests.d) verify the maximum set, save, reload, no-op and Undo. [Bridge tests](../tests/mcp_tests.d) also verify that rejected edits leave the saved file untouched.

## Next check

The recent drawing and selection shortcuts are hard to discover from inside the editor. Give them an in-app entry point that also works offline with just the executable. [Phase 130](PHASE-130.md) adds an offline menu and a compact shortcut reference.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
