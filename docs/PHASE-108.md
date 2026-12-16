<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 108 · Shift hue through Live

Ask a trusted assistant to recolor several objects together without reconstructing the gradients.

## Example

Enable Live with **Ctrl+L** on a working copy. A writable assistant can call `studio_shift_hue` with the revision from its latest inspection and IDs from `studio_selection` or `studio_objects`. Replace the example revision and IDs with values from the drawing.

```json
{"revision":42,"ids":[12,18],"direction":"positive","degrees":120,"channel":"fill"}
```

The equivalent [Live request](LIVE.md) is `42 shift-hue 2 12 18 positive 120 fill`.

- Pick **positive** or **negative** and a whole angle from 1 to 180 degrees. A positive 120° turn changes red to green. A negative 120° turn changes red to blue.
- Use `stroke`, `fill` or `both`. Fill includes the active color and all gradient stops. Neutral grays, stop positions, opacity and path geometry stay unchanged.
- Choose 1 to 512 unique, visible, unlocked object IDs outside masks. At least one target must have the requested paint enabled. An ineligible target blocks the entire edit.

## Saving and reversal

A changed request is one saved edit. Studio redraws before acknowledging it. If no colors change, Studio returns `unchanged` and keeps the revision. A stale revision requires another inspection.

Use **Ctrl+Z** to reverse the edit exactly. Each request starts from the current colors, so repeated rotations can accumulate rounding. For a manual preview before applying, use [Shift+U](PHASE-107.md). The assistant tool is unavailable in read-only mode.

## Verification

The native tests checked stale, paused, locked, masked, malformed and all-neutral requests. They reopened the saved drawing and reversed the full edit in one step. The bridge rotated two gradients with a single request, including an interior stop at 25% opacity. Opposite 120° rotations reproduced the exact original file.

## Next check

Hue rotation preserves the strength of the colors. Test a separate saturation control for muting a palette or restoring color intensity while preserving neutral grays, opacity and gradient geometry. [Phase 109](PHASE-109.md) adds saturation to Studio and Live.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
