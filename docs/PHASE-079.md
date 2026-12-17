<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 079 · Find a paint color from an assistant

Use this to find every editable object that uses an exact stored RGB color. For the color of a rendered pixel after blending, use [sampling](LIVE.md) instead.

With Live enabled on a saved drawing, run the following in a terminal.

```text
.\build\studio-mcp.exe --live "find-color fill #FFFFFF"
```

On Lagoon Prism, the result contains nine IDs in back-to-front order. The revision varies with the session.

```text
ok 42 matches 9 67 68 69 72 74 77 78 82 85
```

The same query through `studio_find_color` takes these arguments.

```json
{"channel":"fill","color":"#FFFFFF"}
```

- The response includes `revision` and an array of `ids`. An empty list means no match.
- Use `stroke` to look at enabled outlines. Use `fill` to include flat fills and gradient stops. Letter case and opacity do not affect matching.
- The same [eligibility rules as Ctrl+K](PHASE-078.md) exclude hidden and locked artwork, masks and disabled paint. Repeated stops contribute just one ID.
- This is a read-only operation. It preserves the selection and history. Before an edit, verify the revision and the intended objects. Repeat the search if the drawing changed.

## Windows verification

On 16 December 2026 a private D Live session loaded all 137 objects from Lagoon Prism with only Windows on the launch path. The search returned the nine IDs shown above at revision 237. Selection, status and the saved file hash held steady. The compiled bridge advertised eleven inspection tools in read-only mode. The MCP tests also checked a middle stop and a fully transparent end stop on a separate saved gradient. All 47 tools passed.

## Next check

Changing a shared color with ordinary Fill misses interior stops. A tone adjustment also changes unrelated colors. Test replacing one exact RGB value on the selected objects, preserving the remaining stops, handles and opacity with one Undo. [Phase 080](PHASE-080.md) adds replacement with a live preview and one-step Undo.

[Live protocol](LIVE.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
