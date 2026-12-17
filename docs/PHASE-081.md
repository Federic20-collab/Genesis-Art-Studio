<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 081 · Replace one color through Live

Use [Find color](PHASE-079.md) first. Check the returned IDs and choose which ones to edit. This example uses a working copy of Lagoon Prism and changes only the first two white highlights.

```text
.\build\studio-mcp.exe --live "find-color fill #FFFFFF"
```

Use the revision from your search in place of 237.

```text
.\build\studio-mcp.exe --live --revision 237 "replace-color 2 67 68 fill #FFFFFF #ADECFE"
```

The same operation through `studio_replace_color` takes these arguments.

```json
{"revision":237,"ids":[67,68],"channel":"fill","source":"#FFFFFF","target":"#ADECFE"}
```

- Supply different six-digit RGB values and a nonempty list of unique object IDs. Pick `stroke` or `fill`. The latter includes every matching gradient stop.
- Each ID must match the requested paint at that revision. Hidden artwork, locked artwork, mask paths and disabled paint are ineligible. A mismatch or stale revision stops the entire operation. Inspect again before making a new request.
- A successful request saves once and returns the new revision. Unlisted objects, unrelated colors, stop positions, opacity and handles stay intact. **Ctrl+Z** restores the whole set.
- With a read-only connection, use the search alone. For a manual preview, use [Ctrl+Shift+K](PHASE-080.md). The assistant operation applies immediately.

## Windows verification

On 16 December 2026 a private Windows Live session loaded all 137 Lagoon Prism objects. A request for IDs 67 and 1 was rejected without changing the saved hash or status. Changing 67 and 68 from white to `#ADECFE` advanced revision 237 to 238. Seven white matches remained and exactly those two IDs matched the new paint. Retrying with the old revision failed. Reversing the change restored the original file hash. The compiled MCP tests passed all 48 tools, including replacing only a middle stop on both a radial and a linear gradient.

## Next check

Undo history belongs to the current session. Before trying a larger change, the artist needs a way to keep an editable version without redirecting the active drawing or its Live link. Test saving a separate copy with a new filename and verify the working file, selection and history stay intact. [Phase 082](PHASE-082.md) adds Save a copy and checks that the original remains active.

[Live protocol](LIVE.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
