<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 066 · Reverse selected gradients

Swap the light and dark ends of several shapes in one step. Select one or more gradient shapes and press **Shift+X**, or choose **File → Reverse gradients**. One **Ctrl+Z** restores the whole selection.

## How shading changes

A stop at 17% moves to 83% with the same color and opacity. The two endpoint colors and their opacities trade places. In a radial gradient the center takes the old rim color. The center, radius, linear handles, overall fill opacity and path stay fixed.

With one shape open in the [gradient editor](PHASE-018.md), **Swap** still works and **X** still selects the next stop. For a test, open a working copy of [Lagoon Prism](../art/eye-001/Lagoon-Prism.genart), find `#22` with **Ctrl+F**, press **J** and compare the five stops before and after **Shift+X**.

Every selected item must be an editable shape with a gradient fill enabled. If one item is locked, hidden, solid or an open stroke, no shading changes. A symmetric gradient that already matches its reversal adds no Undo step.

## Assistants

Inspect the shapes with `studio_get` and supply the current revision and unique IDs to **studio_reverse_gradients**. For example, for shapes 22 and 67 at revision 42, send the following arguments.

```json
{"revision":42,"ids":[22,67]}
```

The [Live equivalent](LIVE.md) is `42 reverse-gradients 2 22 67`. Use the actual IDs and current revision. A single saved response covers the set. An unchanged response keeps the original revision. If a reply is lost, inspect the drawing before acting because a second reversal would restore the original colors.

## Windows verification

On 16 December 2026 the Windows candidate opened a separate 137-object copy of Lagoon Prism. The compiled assistant rejected a mixed request for IDs 22 and 69. It reversed the linear fill on 22 and the radial fill on 67 in one saved update. Inspection confirmed all ten mirrored stop positions, colors and opacity values, both original axes and the original overall fill strengths. One Undo and Save restored the original SHA-256 digest. **Shift+X** on Light / large reflection then changed the starting color from white to `#78C8FF`. One Undo brought it back to white.

## Next check

Several parts of a shaded drawing may need the same sequence of colors while keeping different handles. Test copying the active shape’s gradient stops directly to other selected gradients. Preserve their axes, kind and overall strength, keep the source untouched and expose the same operation through Live. [Phase 067](PHASE-067.md) adds matching stops with independently positioned gradients.

[Assistant guide](PHASE-009.md) · [Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
