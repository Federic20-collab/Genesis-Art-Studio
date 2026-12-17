<!-- SPDX-License-Identifier: CC0-1.0 -->
# Live editing with a local assistant

Open a working copy in Genesis Art Studio. Click **Live** beside File, choose **File → Live edits**, or press **Ctrl+L**. Studio needs a saved drawing. It saves any pending edits when starting Live and asks for a filename for a new page.

The green indicator means Live is enabled. The count shows committed drawing edits in this session when no object is selected. Press Ctrl+L again to disconnect. Opening another drawing, starting a new page or changing the file through Save as also disconnects.

A **Draft saved** message during manual editing refers to a private [recovery copy](PHASE-007.md). Live stays on hold until the drawing itself is saved or the edit is resolved. Recovering a draft disconnects Live and leaves the original project alone. Choose where to save the recovered copy before reconnecting.

## How it feels

- In [the pose editor](PHASE-160.md), Live pauses normal drawing operations. The artist can adjust joints locally and a client can inspect or move the guide. Studio redraws an accepted move before replying. Only the pose revision advances. **Ctrl+F8** saves the visible guide separately.
- A client changes an object or transforms several together. Studio checks the revision, validates the candidate, saves the whole editable drawing, updates the canvas and replies. Each changed command is one undo step. There is no separate Send or Save step in Studio.
- A writable client can [preview a local correction](PHASE-155.md) without saving. The artist or the client can apply or discard the reviewed geometry. Other editing commands stay immediate.
- A client with write access can [show a proposed expression](PHASE-102.md) beside the drawing. This opens a comparison without saving or changing the Live count. Apply it in Studio or close the comparison.
- An editor saves a complete `.genart` file. A Windows directory notification triggers a read of the open file. If it is valid, Studio applies it and keeps the view, tool and selected object by ID where possible. The complete replacement supports one Undo step, including changes to multiple objects and their order. [Phase 013](PHASE-013.md) explains history limits.
- Studio uses events, with no scheduled poll or artificial playback. Each complete command or complete file save is visible as it arrives. Model generation time, an assistant that batches a whole response, disk writes, open modal dialogs and screen refresh can all affect what you see.
- **Hold** indicates that an edit or a file problem needs attention. Dragging, previewing a mirror copy, renaming, plotting, unsaved edits and pending redo history pause assistant writes. Use Ctrl+S to keep a manual change and resume. To keep an Undo, also save it. A rejected request is never queued for application later.
- If someone changed the drawing on disk during a local edit, use **Save as** to preserve your version, then open the other file to compare. Live does not automatically merge two drawings. An invalid or partial file leaves the last good drawing visible until a valid save arrives.

Use a separate copy for live work. The sample originals under `art/eye-001` have recorded checksums. The live working copy used in the demonstration is in the sibling folder `Genesis Art Studio Drawings`.

Use **Ctrl+Shift+F** to [frame the last Live edit](PHASE-069.md) in this session. The editor keeps the artist’s selection and Undo history intact. An inspection or a rejected edit leaves the previous location available.

To watch changes as they arrive, turn on **File → [Follow Live edits](PHASE-070.md)** with **Ctrl+F6**. The first visible edit sets the view. Later changes move the camera only near or beyond the edge. Toggle it off to keep your current view while Live continues saving. Each Live session starts with Follow off.

## Connecting another assistant

For [Studio 0.249.0](PHASE-242.md) and later, use up to 128 layer rows including masks, 64 variant folders and 8192 pixels per side. With older builds stay within their reported capabilities. Through Phase 150 the respective maximums were 16, 8 and 3200. Use a matching bridge and editor.

Studio 0.260.0 provides [89 MCP tools](PHASE-009.md#what-to-ask-an-assistant), 17 of which are available with `--read-only`. The download contains the editor. [Build the bridge](TOOLCHAIN.md) separately for MCP clients. For expressions, inspect `studio_layers` and try [a preview](PHASE-101.md) with `studio_preview` before using `studio_set_variants` to change the drawing. The [preset file picker](PHASE-099.md) stays in the editor.

In Studio 0.181.0 an artist can [bind selected artwork](PHASE-181.md) before a local or assistant pose move. A pose update can move the on-screen preview. The temporary paths stay outside the saved drawing, Live drawing reads and mapped previews. The artist must apply or cancel in the editor. Applying returns to the drawing with unsaved edits. Save normally before resuming Live drawing changes. Bind and Apply have no assistant command in this version.

For a tool-aware client, the optional [Studio MCP bridge](PHASE-009.md) exposes named tools with argument descriptions. The standard build includes the D bridge. Run `.\build\studio-mcp.exe --config --read-only` to print its inspection-only configuration. The PowerShell client and pipe below work independently.

Studio does not run a model or require a cloud account. A local assistant such as a tool-enabled Qwen session can use the PowerShell client or the pipe directly. A chat interface without access to files or tools cannot control the canvas. No API credentials are stored. No model-specific integration or third-party service was used in the tests.

A short instruction for a trusted local assistant follows.

> Work on the open Genesis Art Studio drawing with live.ps1. Read status first, inspect objects by ID and apply each authorized change as soon as it is ready. Carry the returned revision into the next edit. Stop on a conflict, pause or stale revision and check the new state. Do not send the drawing anywhere.

### PowerShell client

Run [live.ps1](../live.ps1) from the project directory. The first call below is read-only. The response includes a revision number immediately after `ok`.

```powershell
.\live.ps1 status
.\live.ps1 'get 100'
```

This example moves the wing of a **copy of Lagoon A** to its position in B. It changes the saved file. Inspect the result of the read before changing a drawing.

```powershell
$object = .\live.ps1 'get 100'
$object
$revision = [uint32]($object.Split(' ')[1])
.\live.ps1 -Revision $revision -Command 'anchor 100 3 1468 234'
```

A PowerShell pipeline can pass several commands on one connection. The client flushes one request at a time and advances the supplied revision after each successful save. Earlier accepted commands stay saved even if the next one fails.

```powershell
$state = .\live.ps1 status
$revision = [uint32]($state.Split(' ')[1])
'fill 66 #75E8FC on', 'move 77 -1 11' | .\live.ps1 -Revision $revision
```

If local scripts are disabled in Windows PowerShell, use a process-scoped invocation such as `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\live.ps1 status`.

The optional D bridge can [wait briefly for the previous client](PHASE-063.md) if the local pipe is busy. This happens only before it has sent anything. A timeout after sending still requires inspecting the saved drawing.

### Pipe protocol v1

The Windows pipe is `\\.\pipe\GenesisArtStudio.Live.v1`. Connect locally in duplex mode. Use UTF-8 without a BOM, newline-delimited requests up to 65,536 bytes including LF and one reply line per request. Wait for the reply before sending another. Only one Live window and one connected client are supported at a time. Close the connection when done.

[Phase 118](PHASE-118.md) raises the line limit in both directions. Use a matching bridge for full-size edits. Studio 0.117.0 and earlier accept up to 8,192 bytes per line and at most 512 objects. Keep the revision from the read with the edit. If Studio reports a stale revision, read the drawing again.

| Request | Meaning |
| --- | --- |
| `pose` | Read `ok REV pose TOKEN MODE canvas W H undo N redo N joints COUNT` followed by ordered `NAME X Y` triples. MODE is `hidden`, `tracing` or `editing`. COUNT is 0 before creation, otherwise 16. Coordinates use document pixels. See the [joint names](PHASE-160.md). When a control is active Studio 0.161.0+ appends `locks P F`. P is 1 for Pivot or 0 for free motion. F is the ankle mask, 1 for left, 2 for right, 3 for both and 0 for neither. Without that suffix both controls are off. When a bend rule is active, a locks record is always present, followed by `bends` and four `SIDE MAX` pairs for left elbow, right elbow, left knee, right knee. The default is `auto 0`. With feet enabled, Studio includes locks and bends, then `feet floor Y` and four `NAME X Y` triples in left heel, left toe, right heel, right toe order. Coordinates are in document pixels. |
| `REV pose-move TOKEN NAME X Y branch` or `single` | While the pose editor is open, apply one [joint move](PHASE-160.md) and return a fresh pose snapshot. Use `branch` for connected motion and `single` for the named joint alone. A stale token returns `pose-changed`. Closed editing and out-of-page moves return `pose-closed` and `pose-range`. A no-op keeps the token. Check both revisions before each change. |
| `REV pose-move TOKEN NAME X Y pivot` | [Pivot](PHASE-161.md) an elbow, wrist, knee or ankle toward the requested position. Read the actual projected points in the reply. |
| `REV pose-move TOKEN pelvis X Y plant-both` | Also accepts `plant-left` and `plant-right`. Add these pins for one move. All moves honor the artist's controls. Changing a control advances TOKEN. A blocked constrained move returns `pose-constraint` with no partial change. |
| `REV pose-move TOKEN NAME X Y reach` | [Reach](PHASE-162.md) with a wrist or unpinned ankle. Use the existing tip position with a different side to change only the elbow or knee. A pinned ankle must keep its exact stored position. |
| Optional suffix `bend JOINT SIDE MAX` | Append to a pose move except `single`. Choose the related elbow or knee, or one pinned knee during a pelvis move. Use `auto`, `left` or `right` and 0 or a multiple of 15 through 165. An explicit side or nonzero maximum is required. The stricter cap wins. Conflicting sides, unreachable points or a disallowed bend return `pose-constraint`. |
| `REV pose-feet TOKEN add` or `remove` | Add or remove [foot landmarks](PHASE-163.md) while posing. A repeated add preserves existing marks. As with pose moves, use the current drawing revision and pose token. |
| `REV pose-feet TOKEN floor Y` | Set the floor height in document pixels without moving any marks. |
| `REV pose-feet TOKEN left-toe X Y` | Set `left-heel`, `left-toe`, `right-heel` or `right-toe`. Append `pair` to translate the other mark of the same foot by the same amount. |
| `REV pose-feet TOKEN lift-left` | Also accepts `lift-right`, `plant-left` or `plant-right`. Lift places both marks 1.5% of page height above the floor. Plant sets them on the floor. Inactive guides return `feet-off` for placement commands. |
| `REV pose-proportions TOKEN shoulders 440 hips 200 torso 610` | Set [pose proportions](PHASE-164.md) in one guide step. Give one to three distinct name and value pairs in any order. Distances are absolute document pixels along each tilted axis, from 1 to 11586, subject to page bounds. Requires the open pose editor and both current revisions. A collapsed axis, a conflicting knee rule or an off-page result returns `pose-size` without changing the guide. Success returns the regular pose reply. |
| `REV pose-palms TOKEN add` or `remove` | Show or remove both [palm guides](PHASE-170.md). Repeating `add` keeps existing values. Use the open pose editor and both current revisions. |
| `REV pose-palms TOKEN left angle 25 width 38 length 46 wrist 60` | Choose `left` or `right` and one to four distinct integer settings. Angle −90 to 90° clockwise from forearm, width 15–65 and length 20–75 in percent of reference head height, wrist 30–100 in percent of width. Enable palms first (`palms-off` otherwise). |
| `REV pose-bases TOKEN add` or `remove` | Enable or clear [four finger bases per hand](PHASE-171.md). Open the pose editor, enable palms first and use both current revisions. Repeating `add` preserves spacing. |
| `REV pose-bases TOKEN left index 9 middle 31 ring 57 little 90 flip 1` | Choose `left` or `right`. Positions are integer percentages from 5 to 95. Keep at least 10 between neighbors in the listed order. Set `flip` to 0 or 1. Send one or more distinct fields in any order. A conflicting row returns `base-order` without changing the guide. |
| `REV pose-fingers TOKEN add` or `remove` | Enable or clear [straight finger guides](PHASE-172.md). Open the pose editor, enable palms and bases first and supply both revisions. Repeating `add` keeps existing values. |
| `REV pose-fingers TOKEN left indexLength 91 indexSpread -18` | Choose `left` or `right`. Use a finger name (`index`, `middle`, `ring`, `little`) followed by `Length` (25–150% of palm length) or `Spread` (−40° to 40°). Send one to eight distinct integer fields. A crossing or tip reversal returns `finger-order` and preserves the pose. This check also applies to palm and base edits. |
| `REV pose-finger-bends TOKEN add` or `remove` | Enable or clear [finger bends](PHASE-173.md) on both hands. Enable palms, bases and fingers first. Use the open pose editor and both current revisions. A repeated `add` keeps existing angles. |
| `REV pose-finger-bends TOKEN left indexNear -25 indexFar -15` | Choose `left` or `right`. Follow each finger name with `Near` (−90° to 90°) or `Far` (−65° to 65°). Send one to eight distinct integer fields. `finger-order` means the arrangement would violate the palm boundary, tip order or separation rules. |
| `REV pose-thumbs TOKEN add` or `remove` | Toggle both [thumbs](PHASE-174.md). Enable palms, bases and fingers in the open pose editor first. Bends are optional. |
| `REV pose-thumbs TOKEN left root 60 length 145 pinch 1` | Choose `left` or `right`. Supply one to five distinct integers. Use `root` 10–85, `length` 40–175, `angle` −100–60, `bend` −90–110 and `pinch` 0 or 1. Free angles remain stored during a pinch. |
| `REV pose-hand-shape TOKEN add` or `remove` | Toggle both [outlines](PHASE-175.md). Enable thumbs first. Removing thumbs also clears attached outlines. |
| `REV pose-hand-shape TOKEN left arc 20 taper 67 flare 30 thumbWidth 24` | Choose `left` or `right`. Send one to eight distinct percentage integers. Use `arc` 0–30, `taper` 40–100, `flare` 0–60, `thumbWidth` 8–38, and `indexWidth`, `middleWidth`, `ringWidth` or `littleWidth` 8–32. A crossing returns `finger-order` and leaves the pose unchanged. |
| `REV pose-contact TOKEN left order 1 tilt 8 gap 20 slide 14` | Set [card contact](PHASE-176.md) on either side with Shape active. Set one or more distinct integers. Order is 0 off, 1 thumb behind or 2 index behind. Tilt −80 to 80 degrees, gap 2–40%, slide −60 to 60% of palm length. |
| `REV pose-contact TOKEN right height 53 toe 14 sole 6 depth -10` | With Feet active set [shoe](PHASE-177.md) height 0 or 20–85%, toe 8–32%, sole 2–12% and [depth](PHASE-178.md) −200 to 200 thousandths of page height. Omit unchanged settings. |
| `REV pose-contact TOKEN left roll 21` | Set [roll](PHASE-179.md) from −60° to 60°. Positive raises the heel. Flatten at 0 before changing pivot. All settings for one side may share an edit. Check `hand-shape-off`, `feet-off` or `contact-blocked` before retrying. |
| `REV pose-forms TOKEN add` or `remove` | Enable or clear both [torso forms](PHASE-165.md). Repeating `add` preserves current values. Requires pose editing and both current revisions. A pose with forms includes `forms ribs W H D T pelvis W H D T` after any foot data. |
| `REV pose-forms TOKEN ribs width 90 height 55 depth 60 turn 30` | Choose `ribs` or `pelvis`. Supply one to four distinct integer settings in any order. Width is 40–160% of the local span, height 10–80% of torso length, depth 10–100% of form width and turn −60° to 60°. With forms disabled this returns `forms-off`. Each successful change takes one pose Undo step. |
| `REV pose-view TOKEN pitch 30 perspective 60` | Adjust the shared [form viewpoint](PHASE-166.md). Enable forms first. Set one or both integer fields in either order. Pitch accepts −60 to 60 degrees, perspective 0 to 100 percent. A custom view appends `view PITCH PERSPECTIVE` after the two forms in the pose reply. To restore the original view use `pitch 15 perspective 0`. Requires both current revisions and the open pose editor. |
| `REV pose-head TOKEN add` | Enable the [head guide](PHASE-167.md) in the open pose editor. Use `remove` to return to a plain oval. Send both current revisions. The pose reply appends `head-guide TILT TURN LEVEL SPACING` only while enabled, after any feet, forms and view. |
| `REV pose-head TOKEN set tilt 30 turn 25 pitch 20 eyeLevel 48 spacing 50` | Supply one to five distinct integer fields. Tilt is −60 to 60° clockwise, turn −45 to 45° toward local right, [head pitch](PHASE-169.md) −40 to 40° with positive looking up, eyeLevel 35–65% down from the crown and spacing 25–65% of the frontal chord. For nonzero pitch, `head-pitch DEGREES HAS_MARKS` follows `head-guide` in the reply. The flag is 1 if a face record follows and 0 otherwise. A change takes one pose Undo step. A disabled guide returns `head-off`. |
| `REV pose-face TOKEN add` | With the head guide enabled in the open pose editor, add the [facial landmarks](PHASE-168.md). Use `remove` to keep just the head and eyes. Requires both current revisions. A missing head returns `head-off`. With marks enabled the pose reply appends `face-marks NOSE MOUTH WIDTH EARS HEIGHT` after the head and any pitch record. |
| `REV pose-face TOKEN set noseLevel 66 mouthLevel 81 mouthWidth 44 earLevel 57 earHeight 26` | Supply one to five distinct integer fields. The ranges in this order are 50–80, 60–94, 10–60, 40–75 and 8–36%. Omitted values persist. Disabled marks return `face-off`. Both `pose-head` and `pose-face` return `face-order` if either gap from eyes to nose to mouth falls below four percentage points. A combined change takes one pose Undo step. |
| `guides` | Read [figure coordinates](PHASE-057.md), visibility, proportions and landmark heights in one response. Guide changes leave the drawing revision alone. |
| `guides face` | Include [face levels](PHASE-094.md) in the same read. Appends `face V eyes P Y nose P Y mouth P Y`. Visibility is 0 or 1. Percentages run from crown to chin. Each Y is a page coordinate and can be passed to `align-guide` with its corresponding name. |
| `guides eyes` | Include face levels and [front eye centers](PHASE-095.md). Appends `spacing P left-eye X right-eye X` after the face data. Use the reported X value with `align-guide` to move along the horizontal axis only. |
| `capacity gradients` or `capacity history gradients` | Read `capacity` or `capacity history` with `gradients PEAK LIMIT FULL_COUNT FIRST_ID` appended. Both endpoints count. PEAK is zero without gradients. FIRST_ID is zero if no gradient is full. [Studio 0.158.0+](PHASE-158.md). |
| `capacity history` | Read the same counts as `capacity` with `history-bytes USED BUDGET` appended. Both numbers are bytes for [retained Undo and Redo](PHASE-157.md). Requires 0.157.0+. |
| `capacity` | Read [drawing capacity](PHASE-152.md). Returns `ok REV capacity objects USED MAX layers USED MAX canvas WIDTH HEIGHT MAX_EDGE nodes PEAK LIMIT FULL_COUNT FIRST_ID undo COUNT redo COUNT steps MAX_STEPS`. Counts include hidden and locked artwork. Each mask uses a layer row. FIRST_ID is zero if no closed path has reached the anchor limit. |
| `status` | Read the revision, availability, object count, primary selected ID and accepted update count. ID 0 means no selection. On nonstandard pages the reply includes `canvas WIDTH HEIGHT`. Otherwise the size defaults to 1600 × 1000. The [page-mismatch state](PHASE-159.md) always ends in `canvas W H incoming W H`. The open drawing stays active. Keep both versions and resolve the conflict before retrying edits. |
| `REV resize WIDTH HEIGHT ANCHOR` | [Resize a drawing](PHASE-043.md) without scaling. Each side must be 1–8192 pixels. Choose `top-left`, `top`, `top-right`, `left`, `center`, `right`, `bottom-left`, `bottom` or `bottom-right`. For example, `REV resize 1801 1103 center`. Replies include `would-crop`, `locked` and `out-of-range` for rejected changes. |
| `REV resize WIDTH HEIGHT ANCHOR fit` | [Scale artwork to fit](PHASE-044.md) using the smaller page ratio. The same nine anchors position the scaled page. Example command `REV resize 800 800 center fit`. In Studio 0.159.0+ active outline widths round to the nearest half pixel with a minimum of 0.5. Ties round up. A rounded width above 96 returns `stroke-too-wide`. Locks and handle or gradient limits still apply. |
| `REV canvas WIDTH HEIGHT` | Set the size of an empty drawing without locked layers. Both dimensions are whole pixels from 1 to 8192. For example, `REV canvas 1537 911` saves a [custom page](PHASE-042.md) immediately. |
| `layers` | Read `ok REV layers N` followed by N entries of the form `layer ID visible editable "NAME"` in back-to-front order. States can also be `hidden` or `locked`. When any [folder eye](PHASE-037.md) is off, every row includes `folder-hidden on` or `folder-hidden off` before the folder field. Masks store `off` and inherit the folder eye from the artwork below. When any [folder](PHASE-036.md) is present, every row includes `folder none`, `folder open "NAME"` or `folder closed "NAME"` before the mask fields. Mask rows store `folder none` and inherit the folder of the previous artwork row. When a folder or [layer mask](PHASE-035.md) is present, all rows include `mask none`, `mask hide` or `mask reveal` before the clipping fields. When any folder, mask or clipping is present, every entry includes `clip on` or `clip off`, followed by `blend MODE opacity PERCENT` before the name. Otherwise, when any layer uses Multiply or Screen, every entry includes `blend MODE opacity PERCENT` before the name. Otherwise, when any layer is below 100%, all entries include `opacity PERCENT`. Defaults are `normal` and 100. See [Phase 031](PHASE-031.md). |
| `REV layer ID folder "NAME"` | Start a folder on an unlocked, unfiled artwork layer or join an adjacent folder with that name. Attached masks follow their artwork. |
| `REV layer ID collapse` / `REV layer ID expand` | Fold or unfold the folder of this artwork layer. This works even on locked members and leaves visibility unchanged. |
| `REV layer ID hide-folder` / `REV layer ID show-folder` | Toggle folder visibility using an artwork member ID. Preserve each layer eye and mask setting. All rows in the folder must be unlocked. |
| `REV layer ID show-only` | [Show one variant](PHASE-096.md) in a folder with at least two independent bases. Target a base ID. Hide the other bases and turn on the folder. Preserve masks and clipped row visibility. The folder must be unlocked and contain its entire clipping stacks. |
| `REV layer ID next-variant` / `REV layer ID previous-variant` | [Step through variants](PHASE-097.md) in panel order, with wraparound. Supply a folder member. Only independent bases count as stops. Read `layers` again after a switch. |
| `REV variants N IDS…` | [Combine variants](PHASE-098.md) by choosing one independent base ID from each of 1 to 32 distinct folders. Check every folder before changing visibility. Unlisted folders stay untouched. |
| `REV layer ID above TARGET` / `REV layer ID below TARGET` | [Move artwork](PHASE-038.md) directly above or below the target artwork ID. The source brings its mask and any attached clipped layers. A member must stay in its folder. |
| `REV layer ID duplicate` | [Copy one artwork layer](PHASE-039.md) with its mask. An independent base brings its clipped followers and their masks. A copied clipped layer remains on its original base. |
| `REV layer ID duplicate-folder` | Copy the complete folder containing the specified artwork ID. Include all clipping dependencies within that folder. |
| `REV layer ID folder-above TARGET` / `REV layer ID folder-below TARGET` | Move the source artwork's entire folder. A destination in a different folder refers to the whole destination folder. Direct moves preserve clipping bases and cannot move or cross locked rows. |
| `REV layer ID raise-folder` / `REV layer ID lower-folder` | Swap the member's whole folder with the adjacent folder or layer including masks. Both blocks must be unlocked and every clipping base must be preserved. |
| `REV layer ID rename-folder "NAME"` | Rename the entire folder. Choose a unique folder name. All artwork members must be unlocked. |
| `REV layer ID unfile` / `REV layer ID dissolve` | Remove an unlocked edge layer from its folder or dissolve the folder if all artwork members are unlocked. Both keep every layer and object. |
| `REV layer ID mask` | Add an empty Hide mask above the unlocked artwork layer. It takes the next free ID. Read `layers` again and target the new row explicitly for drawing. |
| `REV layer ID conceal` / `REV layer ID reveal` | On a mask row, subtract painted coverage or keep only painted coverage. The usual `hide` and `show` actions bypass and restore the effect. |
| `REV layer ID release` | Detach an unlocked mask from unlocked artwork and keep its paths as a hidden top layer. |
| `REV layer ID clip` / `REV layer ID unclip` | [Clip to the first independent layer below](PHASE-034.md) or release the mask. Clipping requires a layer below the target. Stacked clips share the same base. Edits cannot leave a clipped bottom layer or redirect a locked clip. |
| `REV layer ID blend MODE` | [Change the layer blend mode](PHASE-033.md) to `normal`, `multiply` or `screen`. The layer must be unlocked. Its opacity and object paints are preserved. |
| `REV layer ID opacity PERCENT` | [Fade an unlocked layer](PHASE-032.md) as a whole. Use an integer from 0 to 100. Object paint values and the layer's visibility are preserved. |
| `REV layer ID add "NAME"` / `REV layer ID rename "NAME"` | Add an empty top layer with an unused ID, or rename an existing layer. Names must be unique. |
| `REV layer ID ACTION` | Use `hide`, `show`, `raise`, `lower`, `lock` or `remove`. Removal requires an empty layer and at least one other layer. Only the artist can unlock. |
| `REV layer ID assign N IDS…` | Move N distinct, editable objects to a visible unlocked layer, retaining their relative order. |
| `REV on ID COMMAND` | Target a visible unlocked layer for a new `put`, `pencil` or `brush-stroke`. Omit the prefix to use the highest visible unlocked artwork layer. |
| `ids` | In 0.118.0 or later, read `ok REV ids COUNT IDS…` with every object ID in back-to-front order. The bridge uses this read before creating an object. |
| `selection` | Read `ok REV selection PRIMARY COUNT IDS…` with all selected IDs in back-to-front order. The read-only MCP tool is `studio_selection`. Selection alone leaves the drawing revision unchanged. See [Phase 014](PHASE-014.md). |
| `bounds N IDS…` | [Measure path bounds](PHASE-147.md). Returns `ok REV bounds LEFT TOP RIGHT BOTTOM`. |
| `find-color CHANNEL #RRGGBB` | Read `ok REV matches COUNT IDS…` in back-to-front order. Use `stroke` or `fill`. [Phase 079](PHASE-079.md) includes any enabled gradient stop, even at zero opacity. The read-only MCP tool `studio_find_color` leaves selection unchanged. |
| `get ID` / `at INDEX` | Return one object as a single-line native drawing. INDEX is zero-based in back-to-front order. |
| `sample X Y BACKGROUND` | Read `ok REV pixel #RRGGBB ALPHA` or `ok REV pixel none 0`. Use integer document pixels and `transparent` or `white`. Alpha is 0–255. |
| `REV pick ID TARGET [SLOT] X Y BACKGROUND` | Apply sampled RGB to `stroke`, `fill` or `stop`. Only `stop` takes a one-based slot. See [Phase 020](PHASE-020.md). |
| `show-variants REV N IDS…` | [Show an expression beside the drawing](PHASE-102.md). Use one independent base from each of 1 to 32 distinct folders. Replies `ok REV shown` or `ok REV unchanged`. On `review-busy REV`, leave the existing view alone. |
| `preview-isolate REV KIND ID OPTIONS…` | Render a [raw component](PHASE-154.md). Choose path or group by object ID, layer or mask by row ID. Uses mapped preview options and a separate preview ID. |
| `check-seam REV A B X Y AXIS LENGTH` | [Scan two paths](PHASE-154.md) from document pixel X,Y. Choose horizontal or vertical and 2–8192 pixels within the page. Read isolated runs and composite coverage. |
| `propose-edit REV X Y W H SCALE N IDS… M OP…` | [Preview a correction](PHASE-155.md#raw-live-protocol) on specified paths. Compare native pixels across the whole page. |
| `review-edit REV`, `edit-image REV TICKET SIDE OFFSET` | Read the pending proposal or its matched before and after PNG blocks. |
| `resolve-edit REV TICKET ACTION` | Use `accept` for one guarded save or `discard` for no write. |
| `preview-map OPTIONS…`, `preview-map-variants REV N IDS… OPTIONS…` | Request the same PNG with a [revision-bound mapping](PHASE-153.md). The first block adds source bounds, scale, padding and trim offsets. |
| `scene REV OFFSET` / `overview REV OFFSET` | Read [scene data](PHASE-220.md). The response contains the command, total byte count, starting offset and up to 21,000 bytes encoded as Base64 after the success and revision fields. Start at zero. Read a native file or the top-left fitted 128 × 128 straight BGRA overview. |
| `inspect-pixel REV ID X Y OFFSET` | Read [candidate paths and masks](PHASE-153.md) at a zero-based PNG pixel in one of the last two composite or last two isolated previews. Start at offset 0. Up to 96 records per response. |
| `preview-variants REV N IDS… OPTIONS…` | [Preview an expression](PHASE-101.md) at the inspected revision without applying it. Choose one base in each of 1 to 32 distinct folders. OPTIONS means everything after `preview` in a crop or fit request. Read further chunks with `preview-next` as usual. |
| `preview X Y WIDTH HEIGHT SCALE BACKGROUND` | Read a PNG of a document region. SCALE is 50, 100, 200 or 400 percent. The [crop](PHASE-052.md) must fit the page and the scaled output must fit 8192 pixels per side before trimming. BACKGROUND is `white` or `transparent`. The artist’s [F5 transparency grid](PHASE-047.md) stays out of previews and pixel samples. |
| `preview X Y WIDTH HEIGHT width N BACKGROUND` | [Exact region output](PHASE-053.md) in Studio 0.53.0 or newer. Use `width N` or `height N` to fix that output side, from 1 to 8192. The other side rounds to the nearest pixel and must fit the same limit. Example request `preview 37 13 91 61 width 137 transparent` returns 137 × 92. |
| `preview fit WIDTH HEIGHT ANCHOR BACKGROUND` | [Fit the whole page](PHASE-045.md) into a PNG with each side from 1 to 8192 pixels. Use a resize anchor and `transparent` or `white`. For example, `preview fit 800 800 center white` matches the [PNG on white](PHASE-046.md) export. Use `transparent` for clear margins. The usual 8 MiB preview limit applies. |
| `preview … transparent trim` | Append `trim` to either transparent preview command in Studio 0.48.0 or newer. [Trim margins](PHASE-048.md) after rendering. Every chunk reports the actual PNG dimensions. An empty image returns `empty-preview REV`. White with trim is invalid. |
| `preview 37 13 91 61 100 transparent` | Example matching a [PNG region](PHASE-049.md) with its top-left corner at (37, 13) and size 91 × 61. In [Phase 050](PHASE-050.md) the artist can enter the four values with Ctrl+R, then B. Close the dialog before a Live request. For a matching read-only preview use the same coordinates and scale 100 at 1×, 200 at 2× or 400 at 4×. A preview leaves the artist’s [last exported region](PHASE-051.md) unchanged. |
| `preview … BACKGROUND [trim] grayscale` | In [Phase 074](PHASE-074.md) or newer, add `grayscale` last for a value study. This keeps alpha and applies only to the requested image. The read-only MCP equivalent is `studio_preview` with `grayscale` set to `true`. |
| `preview-next REV OFFSET` | Read the next block on the same connection. See [Phase 010](PHASE-010.md) for limits and framing. |
| `REV put RECORD` with `preset X1 Y1 X2 Y2 KIND …` | [Construct a closed path](PHASE-140.md) with `box`, `oval`, `rounded RADIUS`, `polygon SIDES` or `star TIPS DEPTH` in place of `nodes …`. Saved drawings contain explicit nodes. |
| `REV put RECORD` | Insert a new ID at the front of its layer or replace an existing ID in place on its original layer. RECORD is one complete curve or shape record from the [format guide](PHASE-004.md), without a file header or end marker. |
| `REV transform ID SX SY DEGREES [PX PY]` | Scale, then rotate clockwise around the curve bounds center or an optional pivot. Negative scale flips an axis. See [Phase 011](PHASE-011.md). |
| `REV erase DIAMETER N IDS… M X1 Y1 … XM YM` | [Erase](PHASE-025.md) with a 1–96 px disk. List N distinct visible, unlocked open strokes with nonzero opacity, then M page points (1–128). A single point makes a tap. |
| `REV pressure ID P0 P1 P2 P3 P4 P5 P6 P7 P8` | Set [nine pressure levels](PHASE-026.md) on one visible, unlocked open curve. Each integer from 1 to 100 is a percentage of the stroke width before taper. Nine 100s reset the profile. |
| `brushes` | Read the six [Pencil brushes](PHASE-027.md) in this window. After `ok REV brushes`, each slot gives width, taper, RGB, opacity, stabilizer and nine pressure percentages, in order from 1 to 6. |
| `REV brush-stroke SLOT MODE N X1 Y1 … XN YN [pressure P1 … PN] [symmetry GUIDE]` | Draw using the indicated brush. Use `smooth` or `fine` and 2–128 page points. Optional pressure values multiply the stored profile. The saved reply has the same IDs as a Pencil reply. |
| `REV apply-brush ID SLOT` | Give one visible, unlocked open curve the brush's color, opacity, width, taper and pressure. Keeps geometry, name, group, coat and stacking order. |
| `REV pencil WIDTH TAPER COLOR OPACITY MODE N X1 Y1 … XN YN [steady LEVEL] [pressure P1 … PN] [symmetry GUIDE]` | Draw 2–128 ordered samples in one edit. Set width from 0.5 to 96 in steps of 0.5, taper to `even`, `start`, `end` or `both`, color to `#RRGGBB`, opacity from 0 to 100 and mode to `smooth` or `fine`. The optional [stabilizer](PHASE-024.md) accepts `off` (default), `low` or `high`. Supply one optional pressure percentage per point, after the stabilizer if present. See [Pencil](PHASE-022.md). |
| `REV position-set N IDS… REFERENCE X Y` | [Place the set](PHASE-147.md) by `center` or `upper-left` with a single translation. |
| `REV repeat-grid N IDS… COLS ROWS DX DY` | [Repeat a selection](PHASE-145.md) with signed step distances. Counts include the originals. |
| `REV repeat-ring N IDS… COUNT X Y` | [Rotate copies clockwise](PHASE-145.md) around a page point. The count includes the original. |
| `REV mirror-copy N IDS… AXIS [POSITION]` | Reflect N unique visible, unlocked objects across `vertical` (X) or `horizontal` (Y). The optional whole-pixel guide defaults to the page center. See [Mirror Copy](PHASE-021.md). |
| `REV copy-view N IDS… COLUMNS FROM TO` | [Copy a set to another view](PHASE-065.md) in one save. Requires the current column count and named source and destination. Returns `copies N SOURCE ID … saved` in drawing order. |
| `REV align-guide N IDS… GUIDE POSITION` | [Align one set of visible editable IDs](PHASE-062.md) using the reported guide coordinate. Returns `guide-changed` if that position or column is no longer available. |
| `REV transform-set N IDS… SX SY DEGREES DX DY [PX PY]` | Transform N unique object IDs about a common pivot, then translate. One revision covers the entire set. |
| `REV coat N IDS… MODE` | Use `shared` for two or more consecutive visible, unlocked open curves with matching stroke RGB and opacity. Use `separate` for one or more visible, unlocked open curves. Supply distinct IDs in any order. See [One coat](PHASE-023.md). |
| `REV group N IDS… "NAME"` | Assign a shared group name to N distinct IDs. Use a single unquoted `-` for the name to clear membership. [Phase 015](PHASE-015.md) covers the group format. |
| `REV move ID DX DY` | Translate the whole object. All anchors must remain on the page. |
| `REV bend ID EDGE T DX DY` | [Pull an edge](PHASE-117.md) in Studio 0.117.0+. Use edge 0 on an open curve or a closed edge’s starting node. Supply a cubic parameter strictly between 0 and 1 and a relative offset in pixels. Both ends stay fixed. |
| `REV anchor ID INDEX X Y` | Move an anchor to an absolute location and carry its handles with it. Indices start at zero. The [anchor dialog](PHASE-115.md) uses the same movement rules. |
| `REV in ID INDEX X Y` / `REV out ID INDEX X Y` | [Set a handle](PHASE-116.md). Open curves use out at 0 and in at 1. For a closed shape, append `link` to align its partner or `mirror` to match both direction and length. |
| `REV node ID INDEX ACTION [T]` | Refine a closed shape. Use `split` with a parameter strictly between 0 and 1, or `straighten`, `smooth`, `corner` or `remove` without a parameter. [Phase 012](PHASE-012.md) explains indexing. |
| `REV stroke ID #RRGGBB on` / `REV fill ID #RRGGBB off` | Set a paint and visibility. Both commands accept on or off. |
| `REV opacity ID CHANNEL PERCENT` | Set `stroke` or `fill` to a whole percentage from 0 to 100. Open curves take `stroke` only. The MCP tool is `studio_opacity`. [Phase 016](PHASE-016.md) covers drawing version 4 and opacity on creation. |
| `REV gradient ID linear END_RGB X0 Y0 X1 Y1 [START_RGB]` | Set the axis and endpoint colors, keeping any interior stops and their opacities. Substitute `radial` for a circular fill centered at the first point. Omit the last color to use the current fill. Use `REV gradient ID solid` to remove shading. See [Phase 017](PHASE-017.md) for `studio_gradient` and shape creation. |
| `palette PAGE` | Read 16 RGB swatches followed by six gradient modes and stop lists. PAGE is `studio`, `lagoon`, `ember` or `personal`. The read-only MCP tool is `studio_palette`. |
| `REV preset ID PAGE TARGET SLOT` | Use color slots 1–16 for `stroke` or `fill`, or slots 1–6 for `gradient` on a filled shape. See [Phase 019](PHASE-019.md) and `studio_preset`. |
| `REV adjust-saturation N IDS… MODE PERCENT CHANNEL` | [Change saturation](PHASE-109.md) toward gray or full color. MODE is `increase` or `decrease`, PERCENT is 1–100 and CHANNEL is `stroke`, `fill` or `both`. Includes active gradient stops and preserves opacity. |
| `REV distribute N IDS… AXIS [gaps]` | [Space centers evenly](PHASE-111.md) on the `horizontal` or `vertical` axis. In 0.112.0+ append `gaps` to [equalize the spaces between path edges](PHASE-112.md). Use 3 to 2,048 unique IDs. `crowded REV` means there is insufficient room. |
| `REV resize-objects N IDS… AXIS PIXELS [HEIGHT]` | [Resize one set](PHASE-114.md) about its combined center in Studio 0.114.0+. Choose `width` or `height` with one whole number, or `both` followed by width and height. Each input must be 1 to 8192. Use 1 to 2,048 unique IDs. |
| `REV match-size N IDS… REFERENCE DIMENSIONS` | [Match path sizes](PHASE-113.md) in Studio 0.113.0+. Include the fixed reference among 2 to 2,048 unique IDs. Choose `width`, `height` or `both`. A flat dimension returns `zero-size REV`. A failed resize returns `size-limit REV`. |
| `REV align-objects N IDS… REFERENCE TARGET` | [Align each path](PHASE-110.md) to a fixed object included in the IDs. Choose `left`, `center-x`, `right`, `top`, `center-y`, `bottom` or `center`. Requires at least two visible unlocked objects outside masks. A failed move cancels the set. |
| `REV shift-hue N IDS… DIRECTION DEGREES CHANNEL` | [Rotate hue](PHASE-108.md) on strokes, fills or both. DIRECTION is `positive` or `negative`, DEGREES is a whole number from 1 to 180 and CHANNEL is `stroke`, `fill` or `both`. Gradient fills include every stop. Neutral grays stay unchanged. |
| `REV adjust-tone N IDS… MODE PERCENT CHANNEL` | [Lighten or darken](PHASE-077.md) enabled colors in one save. MODE is `lighten` or `darken`, PERCENT is 1–100 and CHANNEL is `stroke`, `fill` or `both`. Gradient fills include every stop. `needs-paint` indicates an ineligible target or no enabled paint for that channel. |
| `REV replace-color N IDS… CHANNEL #SOURCE #TARGET` | [Replace one exact color](PHASE-081.md) in enabled `stroke` or `fill` paint, including all matching stops. Supply distinct six-digit RGB values. Each ID must match that channel and source. `color-mismatch` rejects the entire edit. |
| `REV reverse-gradients N IDS…` | [Reverse colors, stop positions and individual stop opacities](PHASE-066.md) without moving handles. A solid shape, disabled fill or open stroke returns `needs-gradients` and leaves the set untouched. |
| `REV match-appearance SOURCE N IDS…` | [Copy paint and stroke settings](PHASE-129.md) to a separate set of visible, unlocked destinations. Use only open paths or only closed shapes. A mixed set returns `appearance-kind`. Excludes masks. |
| `REV match-stops SOURCE N IDS…` | [Match the source gradient stops](PHASE-067.md) on the listed destination gradients in one saved change. Keep the source ID separate from destination IDs. |
| `REV gradient-axis N IDS… X0 Y0 X1 Y1` | [Set the same gradient axis](PHASE-068.md) across the listed gradient fills, retaining all stops, colors, opacity and fill kinds. |
| `REV stops ID N POS RGB ALPHA …` | Replace all stops on an existing gradient. Supply 2–8 ordered triples including positions 0 and 100. Use whole percentages and `#RRGGBB`. A `gradient` command may also end with `stops N …` to set geometry and colors together. See [Phase 018](PHASE-018.md) and `studio_stops`. |
| `REV width ID N` / `REV taper ID PROFILE` | Set width from 0.5 to 96 px in steps of 0.5 or set an open curve's taper. For widths in `put`, `width` and `pencil` use integers or a single `.5` suffix, for example `0.5` or `7.5`. Half pixels require Studio 0.159.0+. |
| `REV visible ID on` / `REV visible ID off` | Show or hide an unlocked object on the canvas and in exports. |
| `REV order ID INDEX` | Move an existing object to its final zero-based index. Zero is the back and the last index is the front. The panel displays the front first. |
| `REV rename ID "Name"` / `REV remove ID` | Rename or remove one object. |

The format 9 `pressure FROM TO P0 … P8` field follows `range` and precedes `width`. Preserve the field when replacing an object with `put`. The `pressure` command applies a new profile across the entire remaining piece. A Pencil command uses its own samples independently of the artist's controls.

A saved erase returns `ok REV erased COUNT ID… saved` with all surviving target IDs in drawing order, including any new fragments. COUNT can be zero. A miss returns `ok REV unchanged`. The client can read a cut taper's original interval from `range FROM TO` between `coat` and `width` in format 8. Include that interval when replacing the record with `put` to retain the taper. Setting a new taper restores the full interval.

For [kaleidoscope symmetry](PHASE-030.md), append `symmetry kaleidoscope SECTORS [X Y]` to `pencil` or `brush-stroke`. Use an even count of 4–16 sectors including the original. The pivot defaults to the current page center. For example, `REV brush-stroke 3 fine 2 510 350 540 150 symmetry kaleidoscope 8 510 350` draws four mirrored pairs. The saved reply lists the original IDs first, followed by its reflection and rotated pairs in path order. A line exactly on a mirror axis returns only the rotations. Off-page samples and results exceeding the 2,048-object limit reject the entire edit.

For [radial symmetry](PHASE-029.md), append `symmetry radial SECTORS [X Y]` to either drawing command. SECTORS is an integer from 2 to 16 including the original. The pivot defaults to the current page center. For example, `REV brush-stroke 3 smooth 2 640 410 670 170 symmetry radial 8 640 410` draws eight strokes. The saved reply lists IDs sector by sector in clockwise order, with up to 2,048 curves in total. Invalid centers, off-page copies or insufficient space reject the entire edit.

For [mirror symmetry](PHASE-028.md), append `symmetry vertical` or `symmetry horizontal` to a `pencil` or `brush-stroke` command. The optional last integer sets X from zero to the page width or Y from zero to the page height. Omit it for an exact center, including half pixels on odd dimensions. Omit the entire option for an ordinary line, regardless of the artist's switch. For example, `REV brush-stroke 3 smooth 2 320 410 540 190 symmetry vertical 750` adds a reflected stroke around X = 750. The reply contains the original IDs in path order, then their reflected IDs in the same order, up to 256 IDs total. A line along the guide has one set of IDs. If a reflected sample leaves the page or the combined result exceeds the object budget, the entire edit fails.

A successful Pencil request returns `ok REV pencil COUNT ID… saved` with the new curve IDs in path order. For example, `REV pencil 9 both #1675AE 100 fine 3 10 20 80 20 80 60` draws a right angle. Replace `REV` with the current revision. A single Undo removes the entire stroke. Multiple pieces now share a coat as well as a named group. The `coat` operation changes compositing independently of `group`.

A [layer or folder copy](PHASE-039.md) returns `ok REV layer-copies N SOURCE_ID COPY_ID … saved`. The pairs include masks and run from back to front. The whole copy must fit within 128 rows and 2,048 objects. A locked row or object blocks the copy. Read `layers` again to see the generated names.

A successful mirror request returns `ok REV copies N SOURCE_ID COPY_ID … saved`. Each source ID is followed by its copy ID in back-to-front drawing order, independent of the order in the request. The client can use the returned revision immediately.

Example reply lines are `ok 42 ready objects 137 selected 0 updates 0`, `ok 43 saved` and `ok 43 unchanged`. Errors include `paused`, `stale`, `guide-changed`, `wrong-view`, `invalid`, `locked`, `conflict`, `empty`, `render-failed` and `write-failed`, followed by the current revision. On a timeout, inspect the object again because a save might have completed. The revision is scoped to the current Live session.

A lock protects the object's record against Live mutations, including `put`, `order` and `visible`. Ask the artist to unlock a protected part in Studio before editing it. The pipe has no lock or unlock command. A hidden but unlocked object can be edited. A replacement keeps the current visibility and group. Replacing an open curve with another open curve keeps its coat. A new `put` record must omit `coat` or supply `coat 0`. Use `group` to change membership and `visible` to change visibility. Include both opacity values when replacing a translucent object with `put`. Omitting them sets both to 100. Include the gradient record when replacing a shaded shape. Omitting it makes the fill solid. A complete multi-stop replacement also includes the stops list.

The pipe protocol stays at v1. The drawing returned by `get` or `at` uses the earliest version that preserves the requested object. Hidden or locked objects need [version 2](PHASE-008.md), groups need [version 3](PHASE-015.md), reduced opacity needs [version 4](PHASE-016.md), gradients need [version 5](PHASE-017.md) and interior stops or individual stop transparency need [version 6](PHASE-018.md). A positive coat number requires [version 7](PHASE-023.md), a cropped taper needs [version 8](PHASE-025.md) and a variable pressure profile needs [version 9](PHASE-026.md). An external file change that removes, changes or reorders locked records relative to each other leaves the in-memory artwork intact. The status reply then includes `locked`. The external program may already have changed the disk file. Resolve the difference by restoring the original file, saving a separate copy or explicitly reopening after review.

## File-only editors

Read the latest file before editing. Preserve IDs and unrelated records. For each visible step, write a complete version to a sibling file, then replace the target in one move. Avoid Studio's reserved `.writing` suffix. Saving once after an entire batch shows only the final result. An external program writing files directly is responsible for preventing overwrites. The pipe checks the saved baseline again immediately before replacement.

## Access and boundaries

Enable Live only when working with local tools you trust. The pipe requests owner-only access and rejects remote clients. Any process running as the same Windows account with pipe access can read and modify the open drawing while Live is on. Live clients can also inspect this window's brushes and its color and gradient slots, including Personal. Only a manual action in Studio can replace a brush or personal palette slot. This advances the revision and leaves the drawing's update counter alone. The protocol cannot name arbitrary file destinations or run shell commands. Turning off Live stops the pipe and the file watcher. It does not change ordinary filesystem permissions.

The [Windows integration](../source/studio/platform/link.d) uses [named pipes](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-createnamedpipew), [directory change notifications](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-findfirstchangenotificationw) and the [Windows message wait API](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex). See [protocol tests](../tests/live_tests.d) and the [study verification](PHASE-005.md).

## Propose a limb edit

In 0.189.0+, use `propose-limb REV x y width height scale count ids... mode band sx sy tx ty dx dy ex ey` on a saved drawing outside Pose. Supply the original root and tip followed by the new root and tip. Use `rigid`, `fit` or `bend`, an integer band of 10–100 and scale 100, 200 or 400. [Review the proposal](PHASE-189.md) using the existing review and resolution commands. The bridge supplies a default band of 50. The tool does not read local binding files.

## Edit line controls

Use `REV dynamics ID levels 30 80 100 65 20 stops 20 40 90 entry 10 exit 35`. Optional fields also include `response`, `floor`, `variation` and `seed`. Supply each at most once or send `REV dynamics ID reset`. [Inspect the curve](PHASE-198.md) after each write. The `brushes` reply can append an `extended` block containing six names and width profiles.

## Light filled shapes

Send `REV lighting count ids... shade material angle split feather shadow shine rim bounce texture seed link grade [#RRGGBB]`. Use `linked` in place of `shade` with the full set and a color to update a link. Use `REV lighting count ids... bake` or `flat` to remove settings. [Check color changes](PHASE-208.md) with `studio_get` and a matched preview. The assistant tool supplies defaults when shading. Inspect existing values first.

## Attached paths

Use `REV parts count ids... create kind width spacing density gravity dx dy` on one source. The raw reply uses the same ID list as Pencil. Other actions use `REV parts count ids... refresh`, `local`, `inherit` or `detach` on attached IDs. [Read the component](PHASE-216.md) with `studio_get` and check its source before a refresh. Layered file insertion stays in the editor.
