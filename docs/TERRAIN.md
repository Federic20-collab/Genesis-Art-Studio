<!-- SPDX-License-Identifier: CC0-1.0 -->

# Paint connected terrain

Use **Materials → Surface → Land**. The four tiles occupy four different parts of one continuous canvas. Every brush stroke can cross the center and still be undone in one step. The thin cross in **2 × 2** marks the tile boundaries. The cross is excluded from exported data.

1. Choose **Tile → Single**. Set the physical width of the whole terrain and the relief range. Leave **Wrap brush** off for an open landscape. Enable it when the two outer edges should also meet. See [Material authoring](MATERIALS.md) for units and axis conventions.
2. Open **Land**. Choose **Wear**, then **2 × 2**. Click **Back to tools** for value and brush controls. Paint a path through the intersection. Use **Surface → Land → Channel** to inspect the raw mask. The combined view uses diagnostic colors and deterministic flecks to show relative values.
3. Choose **Height** to sculpt the elevation field. The slope follows changes automatically unless overridden locally. Switch to **Wetness** or **Scatter** to vary the surface. Each target has its own lock. The ordinary rectangle and area tools work on one target. A [Live](PAINT-LIVE.md) session shares one selected mask in Channel view.
4. Save the editable project with **Ctrl+S** and an unused name. **Tile pack** writes a separate `.gastiles` file from the saved revision selected at export time. You can continue painting while it runs. The pack excludes subsequent changes. **Verify** compares a pack with the current saved revision, including its number. Choose the exact matching project state.
5. The status bar reports completion or an error. Only one terrain job runs at a time. If you close Studio during a job it waits for the result. A failed operation leaves the application open. Keep the editable `.gaspaint` and its backups.

## Map meanings

- **Rock**, **Earth**, **Grass** and **Wear** are 16-bit influence masks. Unallocated weight goes to earth. If the total exceeds 65535, all four influences are scaled proportionally. Cumulative rounding ensures the exported weights sum to 65535 exactly. A locked raw mask stays unchanged. Its relative contribution can change when another weight changes.
- **Height** is the shared elevation map. **Slope override** uses zero for automatic slope derived from current height gradients. Positive codes 1 through 65535 set a local slope ranging from flat to vertical. Erase the override to restore derivation.
- **Scatter**, **Erosion** and **Wetness** are independent data masks. They influence the diagnostic preview. They carry authoring intent for a downstream renderer. They do not simulate fluid erosion, place mesh instances or alter stored elevation.
- Select an individual channel before PNG export for an 8-bit view of that raw plane. The combined view exports a diagnostic image only. Full precision is retained in the journal and tile data.

## Tile pack

This native intermediate format requires both pixel dimensions to be divisible by eight. It stores a 2 × 2 grid with three resolutions, full, half and quarter. Tile order is upper left, upper right, lower left and lower right. Coordinates increase right and down. All four tiles share the physical size and reference height of the canvas. A tile spans half the canvas width and height.

Each tile includes the vertices at both ends of each axis. A 2048 × 2048 canvas produces four 1025 × 1025 vertex grids at the finest level. Shared vertices use the same source coordinates. Reduced levels average a centered footprint across the adjoining tile, then normalize the weights. At the outer border, the sample clamps or repeats according to the wrap setting.

The little-endian 40-byte header contains the eight-byte signature `GSTILES1`, canvas dimensions, width in millimeters, relief in micrometers, reference level, wrap flag, revision and header checksum. Each level contains all four tiles. Each row contains nine unsigned 16-bit codes per vertex in order of elevation, slope, rock, earth, grass, wear, scatter, erosion and wetness. A four-byte FNV-1a checksum includes the header sum, level, tile, row and data. Checksums detect accidental corruption and do not authenticate the author.

Export writes an unused staging path and reads every sample back in reverse tile order before moving the file to its destination. Reading needs only a row of tile scratch space in addition to the independent source journal replay. The pack carries derived terrain data. It omits color, editable brush history, UV geometry and engine-specific packaging. There is no direct Blender or Godot importer in this checkpoint.
