<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 140 · Construct editable shapes through Live

Let an assistant draw a box, oval, rounded box, polygon or star with the same geometry used by the drawing tools.

## Example

With a writable connection, read the current revision and canvas dimensions. For a five-point star, call `studio_create_primitive` with these example arguments.

```json
{"revision":42,"kind":"star","tips":5,"depth":55,"name":"Glint","start":[10,20],"end":[210,220],"fill":"#678ABC"}
```

Choose `box` or `oval` for plain shapes. For `rounded`, radius is 5–45% of the shorter side and defaults to 20%. For `polygon`, specify 3–16 sides. A `star` takes 4–8 tips and an optional depth of 35–90%, default 55%. Provide a stroke, fill or both. The two corners must be on the page with nonzero width and height.

## Live format

In a [Live put](LIVE.md) shape record, replace the node list with `preset 10 20 210 220 star 5 55`. The bridge allocates a fresh ID. The raw put command follows the usual replacement rules for a supplied ID. Studio stores the resulting cubic nodes. The file format stays the same.

[Live tests](../tests/live_tests.d) cover malformed requests and file readback. [Bridge tests](../tests/mcp_tests.d) exercise the tool across the actual Live connection.

## Next check

A repeated detail still needs a separate paste and move for each copy. Prepare an undoable row or column of editable copies and check that all copies fit before changing the drawing. [Phase 141](PHASE-141.md) adds rows and columns in one edit.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
