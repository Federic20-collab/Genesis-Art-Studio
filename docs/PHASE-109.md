<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 109 · Adjust the saturation of selected artwork

Mute or intensify a color scheme across strokes, solid fills and gradients together.

## Preview a change

Select visible, unlocked artwork outside masks. Press **Ctrl+U** or choose **File → Adjust saturation…**. Choose **Stroke**, **Fill and stops** or both, then enter a whole percentage from 1 to 100.

- **Decrease** moves the colors toward gray. At 100% it removes their hue. For a softer effect try 25%.
- **Increase** moves colors toward full saturation. It cannot recover a hue from a neutral gray. Use **Ctrl+Z** to restore a color you just removed.

**Apply** commits the preview in one edit. **Cancel** returns to the original colors. Each preview starts from the committed drawing, so trying several percentages does not stack changes. Opacity, pressure, gradient handles and stop positions stay intact.

The percentage describes how far to move toward the chosen limit. For example, increasing `#204060` by 100% gives `#004080`. Decreasing the original by 50% gives `#304050`. HSL lightness is preserved within 8-bit rounding. The [grayscale view](PHASE-074.md) uses perceived brightness and can show a different shade of gray.

## Live and the assistant bridge

A writable assistant can use `studio_adjust_saturation`. Replace the revision and IDs with values from the current drawing.

```json
{"revision":42,"ids":[12,18],"mode":"decrease","percent":25,"channel":"fill"}
```

The [Live command](LIVE.md) is `42 adjust-saturation 2 12 18 decrease 25 fill`. Choose 1 to 512 unique IDs, `increase` or `decrease`, a percentage and `stroke`, `fill` or `both`. Use the latest inspected revision. An ineligible object blocks the edit. A changed request saves once. If every affected color stays the same, the revision stays the same too.

## Verification

The native tests checked the preview on open paths, solid fills and both gradient kinds. They covered every neutral gray, invalid percentages, cancellation, Undo and a mixed locked selection. The hidden dialog checked the 100% limit and both directions. The bridge increased the saturation of a test stroke to its maximum and returned it to the original RGB value with a 40% decrease.

## Next check

The palette controls now cover tone, hue and saturation. Test positioning selected shapes against one fixed object, starting with a pupil and iris. Preserve the reference, relative handle positions, gradient placement and one-step Undo. [Phase 110](PHASE-110.md) adds alignment to a fixed object in Studio and Live.

[User guide](GUIDE.md) · [Verification](TOOLCHAIN.md) · [Project page](../README.md)
