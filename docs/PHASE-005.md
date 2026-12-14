<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 005 · Lagoon

14 December 2026 · Original eye study and live editing test

![Two versions of the Lagoon study with a lower wing on the left and a lifted wing on the right](../art/eye-001/Lagoon-pair.png)

The teal iris is built from curved solid fills with blue-violet shade at the top, mint and honey reflections along the lower edge and separate glints. The plum upper lashes and warm lower waterline use a mix of tapered lines and closed silhouettes. The white of the eye is part of the drawing. The surrounding area is transparent in each export. The comparison uses a warm white background.

| Study | Native drawing | Transparent PNG | SVG |
| --- | --- | --- | --- |
| A · relaxed wing, left | [Edit A](../art/eye-001/Lagoon-A.genart) | [PNG A](../art/eye-001/Lagoon-A.png) | [SVG A](../art/eye-001/Lagoon-A.svg) |
| B · lifted wing, right | [Edit B](../art/eye-001/Lagoon-B.genart) | [PNG B](../art/eye-001/Lagoon-B.png) | [SVG B](../art/eye-001/Lagoon-B.svg) |

## Edit the same contour

Open either native file with Ctrl+O. Save a working copy outside the repository with Ctrl+Shift+S. Choose Edit and click the dark tip at the upper right. Use Page Up or Page Down to cycle through overlapping objects. The name appears beside the Live button in a wide window. F2 renames the selection.

The two versions contain 137 independently named objects in the same stacking order. The only change is the fourth anchor of **Upper lid / wing** (ID 100). A places it at (1468, 324). B raises it to (1468, 234). Its incoming and outgoing controls also move up 90 px. Undo can reverse the move when it is made in the editor.

| IDs | Drawing details |
| --- | --- |
| 1–5 | Brow and individual strands |
| 6–10 | Upper fold and warm shadows |
| 11–19 | Sclera, tear duct, waterline and cast shadows |
| 20–29 | Outer iris rim, indigo base and turquoise crescents |
| 30–33, 60–62 | Pupil, rim light and reflections |
| 34–59, 63–65, 137 | Iris facets and lower reflected light |
| 66–89, 136 | Large reflection, small glints and stars |
| 90–119, 135 | Lid outlines, upper lashes, wing and sheen |
| 120–134 | Lower lashes, crease and warm accent strokes |

For a live session, enable **Live** on a working copy. See the [assistant guide](LIVE.md) for precise changes by name and ID, instant saves and handling conflicts.

## Verification

- The [eye test](../tests/eye_tests.d) reads each native source, saves and reopens it, compares every record and checks that names are unique. It applies B as an edit to A while the pupil is selected, then verifies Undo and Redo object by object.
- The [build check](../check.ps1) compares the regenerated native drawings, SVG paths, transparent PNGs and side-by-side proof against the tracked files. A raster mismatch on another Windows build calls for a review of the rendering environment.
- In the running app, ten live commands raised the wing, refined controls, changed highlights and added two curves. A direct save of A restored its lower wing with the pupil still selected and zoom still at 54.1%. A live change back to B matched B's SHA-256. A local Undo paused the link and a further command was rejected. Redo restored the saved view.
- One local wing change took about 6 ms from writing to the connected pipe to reading the reply after the repaint request. This observation excludes model generation and connection setup. It is not a performance guarantee.

## Origin

These studies began on a blank document. The original points, handles, stroke widths, palette, names, edits and tests were authored by Codex under the direction of the project owner. The study used no image generator, imported image, third-party palette, character reference or tracing. Genesis Art Studio's native D code produced the exports.

The [CC0 dedication](../LICENSE) covers original project contributions to the extent of the rights held. The [file register](../PROVENANCE.json) stores each drawing and export's origin and license, and [checksums](../SHA256SUMS) identify the exact revisions. All files remain local.
