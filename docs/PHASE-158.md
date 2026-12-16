<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 158 · Contour and gradient capacity

Studio 0.158.0 reports how close gradients are to the eight-stop limit. The editor still allows 1,024 objects, 16 anchors per closed path and eight stops per gradient. The larger configurations below run only in test programs.

## Find the path

Choose **File → Drawing capacity…** and look under **Gradients at the limit**. If the count is positive, use **Ctrl+F** with the first ID shown there. The separate anchor count can point to a different path. Hidden and locked paths count. Solid fills do not. Linear and radial gradients count both endpoints.

An assistant can request `studio_capacity` with `{"gradients":true}`. For one full gradient on path 41 the extra object is `"gradients":{"mostStops":8,"stopLimit":8,"atLimit":1,"firstAtLimit":41}`. If no gradient is full, the ID is null. The default reply stays unchanged. Request `historyMemory` in the same call to include the [Undo budget](PHASE-157.md).

## Can the sleeve take another anchor?

The test opens a disposable copy of [Mira](../art/mira-001/Mira.genart). **Coat / far sleeve** (#178) starts with 16 anchors. The test targets its first cubic. The normal editor rejects a split there without changing the drawing or its history. A wider test editor splits it at the midpoint. Both halves agree with the original within 0.000000001 document units at 101 samples per half. The other 558 objects and the layer records stay intact.

The split affected 226 of 387,600 pixels in a native transparent crop of the isolated sleeve on the test machine. All changes were near that cubic, within the control points’ bounding box plus two pixels. The largest alpha change was 32 on a 0–255 scale. Curve agreement does not guarantee identical antialiasing. Redo and reopening the split file reproduced the edited tile byte for byte.

## Can a gradient take another stop?

A separate rectangle starts with eight stops. The wider test inserts a ninth at 86%, sets its color to `#FF4020` and opacity to 60%, then reverses and reapplies all three edits through Undo and Redo. The edited crop differed at 11,300 pixels. Redo and reopen matched the edited result. The test also counts SVG stops and compares radial PNGs before and after reversing the ramp twice. Attempts beyond each profile’s limit leave the revision unchanged.

## Cost of filling every slot

The stress drawing repeats one closed shape with fractional coordinates, maximum anchors and a full gradient. Ten alternating edits touch every object. The last column counts whole-drawing edits retained inside 6 MiB, with each retained step checked in both directions. Small edits have different costs.

| Objects | Anchors | Stops | Bytes per object in memory | Serialized bytes | Retained edits |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1,024 | 16 | 8 | 1,288 | 2,469,859 | 4 |
| 1,024 | 32 | 16 | 2,152 | 4,735,971 | 2 |
| 2,048 | 32 | 16 | 2,152 | 9,472,995 | 1 |

The first two drawings saved and reopened. Combining the [2,048-object experiment](PHASE-156.md) with wider paths exceeded the 8,388,608-byte file limit. Saving failed and the existing one-object file remained readable and byte-identical. Other drawings may use more or fewer bytes.

The standard reader and Live reload rejected the 17-anchor and nine-stop files independently. The current drawing and Live revision survived. The standard reader reopened the restored 16-anchor drawing. Raising the installed limits needs a compatibility plan, a way to handle oversized drawings before save and better history depth for dense edits.

## Next check

Check fractional stroke widths and scaled outlines on independent drawings. Verify that Live explains a page-size mismatch clearly. [Phase 159](PHASE-159.md) preserves half pixels when scaling and distinguishes canvas conflicts from incomplete files.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
