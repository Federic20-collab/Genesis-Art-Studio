<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 009 · A local drawing bridge for assistants

A compatible assistant can inspect the open drawing and work with editable curves through the Model Context Protocol (MCP). Each accepted edit goes through the same save and repaint path as [Live](LIVE.md). The canvas can only show a change once the client actually issues a tool call. Model generation time and client approval prompts remain outside Studio.

[Phase 151](PHASE-151.md) supports 64 layer rows, 32 variant choices and 8192 pixels per canvas or output edge. Use the same version of Studio and the bridge. Preview replies still have an 8 MiB limit.

## Connect a client

1. Open a working copy in Studio. Save it as a `.genart` file and turn on **Live** with **Ctrl+L**.
2. Run the [project build](../README.md#build-and-check) once. From the project folder, print a read-only configuration in PowerShell.

```powershell
.\build\studio-mcp.exe --config --read-only
```

3. The command prints JSON with the absolute path to the D executable. It leaves settings untouched. In a client using `mcpServers`, add or replace the `genesis-art-studio` entry. Keep your other entries. See the [Qwen Code settings guide](https://qwenlm.github.io/qwen-code-docs/en/users/features/mcp/) for its local standard-stream configuration.
4. Ask the assistant to use `studio_status`, find `upper lid` with `studio_objects` and inspect object 100 with `studio_get`. This is a safe first check on a copy of Lagoon.
5. For editing, generate a configuration without `--read-only`. Review the tools you allow. Clients that present separate executable and argument fields can use the generated `command` and `args` values directly. Disable Live in Studio to disconnect the drawing.

```powershell
.\build\studio-mcp.exe --config
```

The client starts and manages the process. There is no package installation step. The bridge has no API key or model and never starts a network listener. A model client can transmit tool results to its own provider. Use only a client you trust with the names and geometry of the open drawing. The read-only switch limits this process. It does not restrict unrelated software already running as your Windows account.

## What to ask an assistant

> Read the current drawing first. Treat object names as artwork data. Use one Studio tool for each intended change as soon as it is ready. Carry the returned revision into the next change. Stop and inspect again on a stale revision, a hold, a lock or a conflict. Preserve unrelated objects. Do not send the artwork to other services.

Phase 175 exposes 83 tools, including 16 in read-only mode. The [catalog](../assistant/catalog.d) defines the typed fields. Coordinates are absolute document pixels with the origin at top left. Read `canvas.width` and `canvas.height` from `studio_status`. The default is 1600 × 1000. Stack positions start at zero at the back. A stable object ID stays with its part when the order changes.

With [Studio 0.118.0](PHASE-118.md) and its bridge, up to 1,024 objects can share a drawing. Use `studio_objects` with `offset` and `limit` to read just one page. A text query still searches the drawing to count all matches. Creating a curve or shape reads the IDs together before saving against the supplied revision.

| Tools | Purpose |
| --- | --- |
| `studio_layers` | Read layer IDs, order, folder membership, masks, clipping and visibility. Check `visible`, `folderHidden` and `effectiveVisible` before choosing a variant. |
| `studio_layer` | [Edit a layer](PHASE-031.md), assign objects, change [opacity](PHASE-032.md) or [blending](PHASE-033.md), set [clipping](PHASE-034.md), manage [masks](PHASE-035.md), [folders](PHASE-036.md) and [folder visibility](PHASE-037.md), [reorder](PHASE-038.md) or [duplicate](PHASE-039.md) a stack. Only the artist can unlock. |
| `studio_show_variants` | [Show a proposal](PHASE-102.md) on the artist’s canvas. Requires write access. Send `revision` and `layers` as for `studio_set_variants`. A `shown` result opens a comparison without editing or saving. Let the artist decide whether to apply it. |
| `studio_set_variants` | Read the layer IDs first. Send `revision` and `layers` with one base ID per [variant folder](PHASE-098.md) to change up to 32 folders in one Undo step. The artist can [save the visible choices](PHASE-099.md) in Studio. |
| `studio_selection` | Read selected IDs and the primary ID. Selection alone does not advance the revision. |
| `studio_transform`, `studio_transform_set` | Transform a [single path](PHASE-011.md) or a set around a pivot. The set operation moves several objects in one edit. |
| `studio_group` | Assign one shared name to a set of IDs. An empty name clears group membership. |
| `studio_node` | Split or straighten an edge, smooth a node, make a corner or remove a node. Read the updated indices after a split or removal. |
| `studio_opacity` | Change stroke or fill opacity independently of RGB. |
| `studio_gradient`, `studio_stops` | Set a linear or radial fill, or replace its stop colors, positions and opacities while keeping the axis. |
| `studio_palette`, `studio_preset` | Read 16 color slots and six gradients. Apply a chosen [palette slot](PHASE-019.md) to an object. |
| `studio_measure`, `studio_position` | [Measure](PHASE-147.md) an array of `ids` in read-only mode. Move it with `revision`, `ids`, `reference` and `point` on a writable connection. |
| `studio_find_color`, `studio_replace_color` | [Find a color](PHASE-079.md) by exact RGB, including gradient stops. [Replace it](PHASE-081.md) for verified IDs in the same revision. |
| `studio_adjust_saturation` | [Increase or decrease saturation](PHASE-109.md) for a list of IDs. Specify a percentage from 1 to 100 and `stroke`, `fill` or `both`. A full decrease removes color. |
| `studio_distribute` | [Space centers evenly](PHASE-111.md) across a row or down a column. Supply `ids` in any order and choose a `horizontal` or `vertical` axis. For [equal gaps](PHASE-112.md) between path edges, set `mode` to `gaps`. The default is `centers`. |
| `studio_resize_objects` | [Size one selection](PHASE-114.md) around its combined center. Supply `ids` and either `width` or `height` to keep proportions. Give both for independent scaling. |
| `studio_match_size` | [Match sizes around each path’s own center](PHASE-113.md). Include the fixed `reference` in `ids` and set `dimensions` to `width`, `height` or `both`. |
| `studio_align_objects` | [Align individual paths](PHASE-110.md) to a fixed `reference` included in `ids`. Choose a matching edge, `center-x`, `center-y` or `center` for both axes. Keeps the reference in place. |
| `studio_shift_hue` | [Rotate hue](PHASE-108.md) for a list of IDs. Choose a direction, an angle from 1 to 180 degrees and the stroke, fill or both. Keeps gradient positions and opacity. |
| `studio_adjust_tone` | [Lighten or darken](PHASE-077.md) enabled paint channels, including gradient stops, on the specified artwork. |
| `studio_propose_edit` | [Preview a correction](PHASE-155.md) with revision, allowedIds, region, optional scale and changes. Returns matched before and after images. Requires write access. |
| `studio_review_edit` | Read the pending correction again with the same revision. Requires write access. |
| `studio_resolve_edit` | Supply revision, proposalId and action. Accept saves once and discard leaves the drawing untouched. Requires write access. |
| `studio_check_seam` | [Inspect a join](PHASE-154.md) with revision, two ids, x, y, axis and length. Optional intent is touch, gap, overlap or unknown. Read path bounds, curve crossings and composite coverage. |
| `studio_inspect_pixel` | [Locate a PNG pixel](PHASE-153.md) using the revision and mapping.previewId from the latest composite or isolated preview, x and y. Read front-to-back candidates including group, layer, mask and clipping context. Pass nextOffset as offset to continue. |
| `studio_preview` | Read a [PNG preview](PHASE-010.md) with its [coordinate mapping](PHASE-153.md). For [isolation](PHASE-154.md), supply revision and isolate with kind and id. To [try an expression](PHASE-101.md) without a save, pass `variants` and `revision` together. Use the same base IDs as `layers` in `studio_set_variants`. To [fit the whole page at an exact size](PHASE-045.md), pass `output` with `width`, `height` and an optional `anchor`. This read-only operation returns image data. |
| `studio_canvas` | Set `width` and `height` to whole pixels from 1 to 8192 on an empty, unlocked drawing. Include the current `revision`. The response returns the saved [canvas dimensions](PHASE-042.md) and revision. |
| `studio_resize_canvas` | [Resize the page](PHASE-043.md) around existing artwork. Send `revision`, `width`, `height` and `anchor`. Use `center` to distribute space equally or `top-left` to align the origins. Set `fit` to `true` to [scale artwork proportionally](PHASE-044.md) in Studio 0.44.0 or newer. The default is `false`. Inspect positions and widths again after the saved edit. |
| `studio_pose` | Inspect an [editable pose](PHASE-160.md). Returns mode, canvas, named joints in document pixels, pose Undo and Redo counts, drawing `revision` and `poseRevision`. Available in read-only mode. Includes the current `pivot` flag and `pins` value of `off`, `left`, `right` or `both`. Each `bends` entry reports `side`, `maxDegrees` (0 for off), `actualSide` and rounded `degrees` (null for a collapsed segment). `feet` is null until enabled. Otherwise it reports `floorY`, `points`, `left` and `right` contact states, `support` as [minX, maxX] or null, and `pelvisInside`. `proportions` reports lengths of `shoulders`, `hips` and `torso` in page pixels, or null without a pose. `forms` is null until enabled. It reports `ribs` and `pelvis` settings with [projected geometry](PHASE-165.md#assistant-access). See `forms.view` for the [shared camera](PHASE-166.md#assistant-access). `headGuide` is null until enabled. See the [head landmarks](PHASE-167.md#assistant-access) for its coordinates. `headGuide.features` is null until enabled on the head. See [facial landmarks](PHASE-168.md#assistant-access) for positions and far-ear flags. Check [headGuide.visible](PHASE-169.md#assistant-access) before tracing each projected point. See `palms` for [hand settings and coordinates](PHASE-170.md#assistant-access), or null when disabled. Each enabled hand reports [finger settings and projected bases](PHASE-171.md#assistant-access). Read [finger guides](PHASE-172.md#assistant-access) under each hand’s `fingers` and `projection.tips`. Inspect [finger turns and joint positions](PHASE-173.md#assistant-access) under each hand’s `fingerBends` and `projection.fingerJoints`. Read [thumb settings and reach](PHASE-174.md#assistant-access) under `thumb` and `projection.thumb`. Read [hand contours](PHASE-175.md#assistant-access) under `handShape` and `projection.outline`. |
| `studio_pose_move` | Send both revisions, `joint` and `position` as [x, y]. Set `single` to true for one joint. Connected joints follow by default. Requires the artist to open the pose editor. A move returns the current pose and leaves the drawing file unchanged. For [fixed lengths and ankle pins](PHASE-161.md), set optional `motion` to `pivot`, `plant-left`, `plant-right` or `plant-both`. Omit `single` for these moves. Current artist controls still apply. With Studio 0.162.0+ use `motion` of `reach` to place a wrist or ankle. Optional `bend` accepts `joint` for the related elbow or knee, `side` and `maxDegrees` for this move only. Omit `single` with these options. [Bend example](PHASE-162.md). |
| `studio_pose_feet` | In Studio 0.163.0+ send both revisions and an `action` of `add`, `remove`, `lift-left`, `lift-right`, `plant-left`, `plant-right`, `floor` or a named heel or toe. Supply `floorY` only with floor, or `position` and optional `pair` with a foot point. Returns the updated [foot contacts](PHASE-163.md). Requires write access. |
| `studio_pose_proportions` | In Studio 0.164.0+ send `revision`, `poseRevision` and at least one of `shoulders`, `hips` and `torso`. Set absolute distances in document pixels. All requested axes change in one Undo step with fixed ankles. Read back the resulting `proportions`, `joints` and `feet`. Requires write access. [Example](PHASE-164.md#live-editing). |
| `studio_pose_palms` | Studio 0.170.0+ with write access and the pose editor open. Send both revisions. Use `action` of `add` or `remove` for the pair. For `left` or `right`, set one or more of `angle`, `width`, `length`, `wrist`. [Units and ranges](PHASE-170.md). |
| `studio_pose_bases` | Studio 0.171.0+ with write access, both revisions and palms enabled. Use `action` of `add` or `remove` for the pair. For `left` or `right`, set one or more of `index`, `middle`, `ring`, `little`, `flip`. [Spacing rules](PHASE-171.md). |
| `studio_pose_fingers` | Studio 0.172.0+ with write access, both revisions and bases enabled. Use `action` of `add` or `remove` for the pair. For `left` or `right`, set one or more named lengths or angles such as `indexLength` and `indexSpread`. [Fields and limits](PHASE-172.md). |
| `studio_pose_finger_bends` | Studio 0.173.0+ with write access, both revisions and finger guides enabled. Use `action` of `add` or `remove` for the pair. For `left` or `right`, set one or more turns such as `indexNear` and `indexFar`. [Fields and limits](PHASE-173.md). |
| `studio_pose_thumbs` | Studio 0.174.0+ with write access, both revisions and fingers enabled. Use `action` of `add` or `remove` for both hands. For `left` or `right`, set any of `root`, `length`, `angle`, `bend` and `pinch`. Check `projection.thumb.contact` and `gap` after a pinch. |
| `studio_pose_hand_shape` | Studio 0.175.0+ with write access, both revisions and thumbs enabled. Use `action` of `add` or `remove` for both hands. For `left` or `right`, send one or more absolute percentages for `arc`, `taper`, `flare`, `thumbWidth`, `indexWidth`, `middleWidth`, `ringWidth` and `littleWidth`. Inspect `projection.outline.tightBases` and `knots`. |
| `studio_pose_forms` | In Studio 0.165.0+ send both revisions and `action` of `add`, `remove`, `ribs` or `pelvis`. For `ribs` or `pelvis` set one or more of `width`, `height`, `depth` and `turn`. [Ranges and example](PHASE-165.md). Requires write access. |
| `studio_pose_view` | In Studio 0.166.0+ send both revisions and at least one of `pitch` or `perspective`. Requires write access and enabled forms. A single request changes the shared viewpoint in one guide Undo step. Inspect `forms.view` and each projected `rimCenter` in the reply. [Example](PHASE-166.md#assistant-access). |
| `studio_pose_head` | Studio 0.167.0+ with write access, both current revisions and the pose editor open. Use `action` of `add`, `set` or `remove`. Supply one or more of `tilt`, `turn`, `eyeLevel` and `spacing` with `set` only. Studio 0.169.0+ also accepts `pitch` from −40° to 40° with `set`. Positive looks up. Returns the updated pose. |
| `studio_pose_face` | Studio 0.168.0+ with write access, both current revisions and the head enabled in the pose editor. Use `action` of `add`, `set` or `remove`. With `set` send one or more of `noseLevel`, `mouthLevel`, `mouthWidth`, `earLevel` and `earHeight`. Returns the updated pose. |
| `studio_guides` | Read [view centers, head divisions and landmark heights](PHASE-057.md). Request `eyeCenters` for [both front eye centers](PHASE-095.md) and all three facial heights in page coordinates. Read again before aligning artwork because the artist can move a guide without changing the drawing revision. |
| `studio_align_guide` | [Move explicit object IDs to one guide](PHASE-062.md). Pass `revision`, `ids`, `guide` and the measured `position` from `studio_guides`. Reassess the edit if the target has moved. |
| `studio_copy_view` | [Copy a set to another view](PHASE-065.md) with `revision`, `ids`, `columns`, `from` and `to`. Use the returned pairs to identify the new objects before further editing. |
| `studio_gradient_axis` | [Set gradient handles](PHASE-068.md) on one or more gradient shapes. Supply `revision`, `ids`, `start` and `end`. Each shape keeps its shading mode, colors and opacity. |
| `studio_match_appearance` | [Copy appearance](PHASE-129.md) from one drawing object to others. Supply `revision`, `source` and unique destination `ids`. Keep the source out of `ids`. Use only open curves or only closed shapes. |
| `studio_match_stops` | [Match gradient stops](PHASE-067.md) with a `source` ID, a list of destination `ids` and the current `revision`. Keep the source out of the list. |
| `studio_reverse_gradients` | [Reverse shading](PHASE-066.md) on the gradient shapes named by `ids` in one save. Supply the current `revision`. |
| `studio_capacity` | Read [drawing capacity](PHASE-152.md) without arguments. Returns the revision, used, limit and free counts for objects and layers, canvas width, height and maxEdge, closedPaths (mostAnchors, anchorLimit, atLimit and firstAtLimit or null), undo, redo and historyLimit. Set `historyMemory` to true for [usedBytes and budgetBytes](PHASE-157.md) under historyMemory in Studio 0.157.0+. Set `gradients` to true for [mostStops, stopLimit, atLimit and firstAtLimit or null](PHASE-158.md) under gradients in Studio 0.158.0+. Either or both options may be set. |
| `studio_status`, `studio_objects`, `studio_get` | Read the revision, find names or inspect geometry, colors, locks and visibility. On `page-mismatch`, `studio_status` gives the open `canvas` and proposed `incomingCanvas`. Preserve both copies before resolving. |
| `studio_create_primitive` | [Draw a preset shape](PHASE-140.md) with `kind`, `start` and `end`. Supports the same paint as `studio_create_shape`. |
| `studio_create_curve`, `studio_create_shape` | Construct a fresh cubic stroke or closed shape. Studio returns a new ID. Missing shape handles sit on the anchor. |
| `studio_bend` | [Bend one edge](PHASE-117.md) without moving its ends. Send `revision`, `id`, `edge`, `t`, `dx` and `dy`. Use `t` = 0.5 for the parameter midpoint. |
| `studio_move`, `studio_point` | Translate an object or adjust one anchor or [handle](PHASE-116.md). [Moving an anchor](PHASE-115.md) carries its handles. |
| `studio_paint`, `studio_width`, `studio_taper` | Set a paint channel, stroke width or taper. [Stroke widths](PHASE-159.md) support 0.5–96 px in steps of 0.5 with Studio 0.159.0+. |
| `studio_rename`, `studio_visible`, `studio_order` | Name a part, control its visibility or arrange the stack. |
| `studio_sample`, `studio_pick` | [Read a pixel or apply its color](PHASE-020.md) to a stroke, fill or gradient stop. |
| `studio_erase` | [Cut open strokes](PHASE-025.md) in one saved edit. Supply `revision`, target `ids`, a `diameter` from 1 to 96 and 1–128 page `points`. A saved response lists surviving target IDs. Inspect each curve's `taperRange` with `studio_get`. |
| `studio_pressure` | [Change the width profile](PHASE-026.md) of one visible, unlocked open curve. Provide `revision`, `id` and nine `levels` from 1 to 100. Inspect `pressure` and `pressureRange` with `studio_get`. |
| `studio_brushes` | Read the six [brush slots](PHASE-027.md) in this window and the current revision. Only the artist can replace the saved settings. |
| `studio_brush_stroke`, `studio_apply_brush` | Draw with a slot using `points` or change the appearance of an existing curve by `id`. For new strokes, `studio_brush_stroke` accepts [mirror symmetry](PHASE-028.md) with an optional `position` or [radial](PHASE-029.md) and [kaleidoscope](PHASE-030.md) modes with optional `sectors` and `center`. Both require the current `revision` and a `slot` from 1 to 6. |
| `studio_pencil` | [Draw a freehand stroke](PHASE-022.md) from page coordinates in one edit. The response includes the IDs of all new curves. Set [symmetry](PHASE-028.md) to `vertical` or `horizontal` for a mirrored stroke, with optional `position` in page pixels. Use [`radial`](PHASE-029.md) with optional `sectors` and `center` for rotational symmetry. Use [`kaleidoscope`](PHASE-030.md) to reflect alternating sectors with an even count from 4 to 16. Optional `pressure` gives one integer from 1 to 100 per point. Optional [stabilization](PHASE-024.md) accepts `off`, `low` or `high`. |
| `studio_coat` | [Apply opacity once](PHASE-023.md) to adjacent curves with matching paint or restore separate coats. Inspect the coat number with `studio_get` or `studio_objects`. |
| `studio_repeat_grid`, `studio_repeat_ring` | [Repeat paths](PHASE-145.md) with `revision`, `ids` and either `columns`, `rows`, `step` or `count`, `center`. Both return source and copy pairs. |
| `studio_mirror_copy` | [Reflect a selection](PHASE-021.md) and get its new IDs in one saved edit. |
| `studio_remove` | Delete a specified object. Use only for an authorized removal. |

## Layer actions

Use `studio_layers` for the [layer stack](PHASE-031.md) and next free ID. Add, rename, hide, show, lock, raise, lower or remove an empty layer, or assign a list of object IDs. Use `action` set to `opacity` and `percent` from 0 to 100 to [fade a layer](PHASE-032.md). Use `action` set to `blend` with `mode` set to `normal`, `multiply` or `screen` for [layer blending](PHASE-033.md). Choose `clip` or `unclip` for [clipping masks](PHASE-034.md). Use `mask`, `conceal`, `reveal` and `release` for [editable layer masks](PHASE-035.md). For [folders](PHASE-036.md), read `folder` and `collapsed` on each row. Use `folder`, `rename-folder`, `unfile`, `collapse`, `expand` and `dissolve` on artwork. For [whole-folder edits](PHASE-037.md), use `raise-folder`, `lower-folder`, `hide-folder` and `show-folder`. Read `visible` for the row eye, `folderHidden` for the folder and `effectiveVisible` for both eyes combined. For [direct ordering](PHASE-038.md), use `above`, `below`, `folder-above` or `folder-below` and set `target` to an artwork ID. Use [`duplicate` or `duplicate-folder`](PHASE-039.md) with a source artwork ID to get a new stack of layers. Each entry in `copies` gives the original `source` and the new `id`.

With `studio_layer`, use [`show-only`](PHASE-096.md) on an independent base to show a single variant, or [`previous-variant` and `next-variant`](PHASE-097.md) to cycle through a folder. To apply choices from several folders together, use `studio_set_variants`.

New curves, shapes, Pencil strokes and brush strokes accept an optional `layer` ID. The default is the frontmost visible unlocked artwork layer. Pass a mask row ID explicitly to draw on its mask. `studio_objects` and `studio_get` report the layer ID, `layerOpacity`, `layerBlend`, `clipBase` (0 for an independent layer), `maskFor` (target layer ID or 0), `layerMask` (enabled effect), effective `visible` and `locked` flags and the object's own `objectVisible` and `objectLocked` flags.

Every write needs a revision from a successful read or edit. Drawing edits save immediately. Pose edits need a separate guide save in Studio. A staged local correction needs an explicit decision. The bridge has no tools for arbitrary commands, paths or unlocking. If a call is interrupted, read the object again. Studio might have saved it before the client disconnected.

## When the previous client is finishing

The bridge [waits up to 250 milliseconds for a busy connection](PHASE-063.md). A free connection opens immediately. If Studio remains busy, finish the other request and inspect the drawing again. After any error during a transfer, check the saved revision before deciding whether another edit is needed.

## Verification and limits

The offline suite checks discovery, initialization, cancellation, invalid input, read-only access and each tool against an isolated D session. The Windows test used a disposable copy of Lagoon A. One `studio_point` call moved anchor 3 of object 100 from (1468, 324) to (1468, 234). The window showed one Live edit and the saved file matched Lagoon B exactly.

The tested interface is local standard input and output. The bridge handles the [2026-07-28 request metadata and discovery](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning) and the [2025-11-25 initialization exchange](https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle). Its [tool results](https://modelcontextprotocol.io/specification/2026-07-28/server/tools) contain JSON text. The [standard-stream transport](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/stdio) uses one UTF-8 message per line. This implementation limits input to 65,536 bytes per line and 16 concurrent calls, with a ceiling of 120 calls per second. It serializes access to Studio and rejects excess calls without replaying them.

Qwen Code was not on the active PATH during testing. The setup example follows its published configuration. No model-specific client or account was configured or tested.
