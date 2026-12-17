<!-- SPDX-License-Identifier: CC0-1.0 -->

# Live painting with a local assistant

Use **Assistant** in [Paint or Materials](PAINT.md). The Windows download contains the editor. [Build the separate D bridge](D-BUILD.md) for a compatible client. Supply your own client and model. Studio can work offline. A client may upload your prompts, artwork and previews to its provider. Check its settings before sharing private work.

For named checkpoints, client changes, text-only tools and the local JSON Lines interface, see [Resume a painting task](HANDOFF.md).

## Set a boundary first

1. Open a working copy or start a draft. Select one visible paint layer or material channel. Turn off the flat Light preview, repeat and normal views. For 3D, see [surface coordinates](#surface-coordinates). Leave the layer unlocked for edits.
2. On a flat page, for a smaller grant, press **R** and drag the rectangle to share. Without a selection the client can see the entire page. The visible composite inside the area can include other visible layers and the embedded vector base. Locks protect from writing. Hide private content or open a separate document before sharing.
3. Choose **Assistant**. Check the area shown at the top of the menu. Start with **Allow inspection only**. **Review each proposed stroke** allows a single temporary change. Switch between **Original** and **Proposal**. Return to Proposal to **Apply**, or **Discard**. **Allow live painting** commits each accepted stroke immediately to the journal. These two write modes stay within the chosen plane and rectangle. Additional options for linked grants appear only when configured below.
4. Choose **Take over** or **Esc** to end access, discard any pending preview and resume manual work. Undo accepted strokes with **Ctrl+Z**. End sharing before changing the grant. Closing a client leaves the grant open for reconnection until stopped in Studio. The local pipe accepts one client at a time under your Windows account. Other processes under your account can request access while it is open. The session number helps detect stale work. It is not a password.

## Connect a compatible MCP client

Build the [source](../README.md#build-and-check) and run one of these commands to print a local configuration. Register the resulting entry with the client. The commands only print settings.

```text
.\build\studio-mcp.exe --paint --read-only --config
.\build\studio-mcp.exe --paint --config
```

The first entry offers three inspection tools. The second adds a stroke tool. Studio enforces the permission selected in the window independently. The [vector bridge](LIVE.md) uses the same local pipe in Vector with its own tools. Stop that session to use Paint.

| Tool | Meaning |
| --- | --- |
| `paint_info` | Read the current session, task, last edit ID, committed revision, target plane, permission, dimensions, allowed rectangle and pending proposal ID. |
| `paint_view` | Request x, y, width and height in the granted area. Mode 0 gives the visible composite or active scalar map, 1 grayscale, 2 the chosen plane, 3 the view before a pending proposal. Returns a PNG and mapping. |
| `paint_sample` | Read a pixel in the current and original views and the target plane. Color is unsigned ARGB with 8 bits per component. Numerical plane values are 0 to 65535. |
| `paint_stroke` | Submit one stroke with an increasing positive ID, the current plane and brush settings plus up to 1,024 ordered samples. One accepted stroke is one undo step. |

Use the returned session and revision on each request. Positions start at the upper left. Right and bottom edges of rectangles are exclusive. For preview column i, the source column is floor(x + (i + 0.5) × width / pixelWidth). Use the same rule with y, height and pixelHeight. The longest output edge is at most 1,024. Request a smaller crop for one-to-one inspection. Full-page previews use nearest pixel sampling and can omit small marks.

### Surface coordinates

On materials, read `mapping` from `paint_info` before editing. In `flat` and `uv`, coordinates are texture pixels. In `block` and `sphere`, use the projected image returned by `paint_view`. Its coordinates use document resolution, independent of desktop zoom. The camera and light are zero-based, one less than the numbers in Studio. The `cutout` flag controls opacity in the lit view.

- In `block`, send `projected: true` for every `paint_stroke`. Use tip 0, 1, 3 or 5. The owner chooses the camera. A linked stroke also needs the linked grant and `linked: true`. A mapping mismatch is refused. The `sphere` view allows inspection only.
- On a model, `paint_sample` returns `hit: false` off the surface or outside a granted face. On a hit, `uv` identifies the texture pixel and `planeValue` reads that location. A block hit also gives `face`. Use mode 0 to see lighting and mode 2 to inspect the active plane.
- `writeBounds` and the edit result's `changed` rectangle use texture coordinates. Permission still determines whether the client may write. When present, `faceOnly` indexes Front, Right, Back, Left, Top or Bottom from zero. The [3D panel](PROJECTION.md) sets this limit. Other faces are excluded from the client's projected view and brush. A hidden isolated face cannot start a block session.
- Request a new view after an edit. A projected stroke can touch nonadjacent parts of the texture. A texture damage rectangle cannot be used directly as a projected crop.

### Terrain channels

Choose a single [terrain](TERRAIN.md) target in **Surface → Land**. Share the Channel view. The `terrain` field identifies terrain targets. Planes 40 through 47 are rock, earth, grass, wear, slope override, scatter, erosion and wetness. Use `value` from 0 to 65535. Inspection and painting act on the raw target mask. The combined terrain view and pack export remain local. Ordinary height uses plane 16. The owner selects the next plane after takeover.

### Linked material strokes

In [Materials](MATERIALS.md), choose **Single** and **Channel** in Surface before sharing. A normal grant always permits one target. For a multi-map session, the owner selects Base color, sets up the links and chooses one of the two additional linked options in Assistant. During the session the owner can cycle the upper-left channel button to compare each map and the original. Applying or discarding a proposal affects the complete stroke.

For materials, `paint_info` returns `wrap`, `widthMm`, `reliefUm`, `zeroLevel`, `greenDown` and an array of authorized `linkedMaps` with plane and value. Omit `linked` or send false to edit only the granted target. A base-color stroke can set `linked` to true only with a nonempty grant. Each linked map receives the configured numerical value at the same coverage. Locked targets reject the group.

Use mode 4 of `paint_view` for height-derived normals on a full-page height grant or a linked grant including height. It excludes manual normal overrides and is disabled for a restricted rectangle because slopes require neighbors. Modes 5 through 10 inspect individual authorized linked maps in order from height through emission. These views show the proposed or current data. The crop and revision checks still apply.

### Masks and layer state

The plane index in `paint_info` is zero-based. Color planes run from 0 to 15. Material planes occupy 16 through 23. Masks use 24 plus the color layer number. Check `plane`, `layer` and `onMask` before sending paint. Use `value` from 0 to 65535 on a mask. Zero reveals and 65535 hides, reversed by `inverted`. The selection still bounds the operation. Mode 2 of `paint_view` shows raw mask values in grayscale, or an isolated color layer with local opacity, grade and mask applied before clipping. Use mode 0 to see the result against the other layers.

The artist chooses the target, [layer effects](FINISH.md) and protection before granting a session. The response includes `alphaLocked`, `masked`, `protectMask`, `clipped`, `adjustment`, `graded`, `layerOpacity` in percent and `blend` in the order listed in the layer guide, starting at zero. Erasing alpha-locked paint is refused. Fully protected strokes can return an empty edit. An adjustment layer can be inspected and its mask can be painted. Choose an ordinary color layer to paint pigment.

### Use the same brush as the artist

The `brush` object from `paint_info` contains the current color and brush settings. Copy its fields to the top level of `paint_stroke` and add the target plane, session, revision, ID and points. The active preset stays under human control. The client can set individual stroke parameters without opening files. Inspection shares preset values including the foreground color. The tilt switch on a physical pen is local to the artist.

Tip numbers 0 through 9 are Studio ink, Soft round, Dry grain, Fine liner, Flat bristle, Airbrush, Smudge, Wet paint, Split nib and Pencil. To hold the airbrush in place, repeat a point with a later elapsed time in milliseconds. Use `pickup` between 0 and 1 on Smudge and Wet paint. Set `sampleVisible` to true for pickup from visible raster layers within the selection. Otherwise only the target layer supplies pigment. The vector base is excluded. Stabilization uses `smooth` up to 0.95. Split nib and Pencil use an integer `angle` from 0 to 7, a nonzero 16-bit `teeth` pattern and a texture seed. Use `scatter` for displacement.

### One stroke example

Replace the numbers with the values from `paint_info`. This example uses a color plane. Use `value` in place of `rgb` on a numerical map. The client should request a new view and inspect the result before the next change.

```json
{
  "session": 713, "revision": 0, "id": 1, "plane": 0,
  "rgb": "#BA3300", "tip": 1, "size": 28, "flow": 0.34, "opacity": 0.6,
  "points": [
    {"x": 85, "y": 95, "pressure": 0.3, "ms": 0},
    {"x": 110, "y": 102, "pressure": 0.8, "ms": 32}
  ]
}
```

Each request must fit the 64 KiB input line. Use short, deliberate strokes and send them as they are ready. Studio presents one whole assistant stroke per accepted request. There is no staged playback or automatic queue of future strokes. A pending proposal blocks further edits until the owner decides. In live mode the app flushes the journal and asks Windows to repaint before replying. Display timing also depends on the system, client and model.

After a lost response, inspect the current state. Within the same grant an identical retry of the latest accepted command returns a duplicate acknowledgment. Reusing the ID with different data, requesting a stale revision or trying to access another target is refused. A new session requires fresh inspection. Never assume a timed-out stroke failed. Interrupting a client does not reverse a committed change.

Native tests exercise a private client, all four tools, a multi-part PNG, mapped crops and interrupted sessions. These tests establish the interface. They do not measure artistic quality or certify a provider.
