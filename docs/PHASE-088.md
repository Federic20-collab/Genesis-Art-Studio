<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 088 · Set a measured reference height

Press **Ctrl+P**. In **3D reference height**, enter the distance from the ground line to the crown in whole millimeters. The four lines below show the corresponding heights above ground. Choose **Next** and save a new ZIP.

The height starts at 1,000 mm, preserving the original one-unit export. The dialog accepts 1 through 999,999 mm. This Studio window remembers your last successful export height until it closes. Canceling or choosing a filename already in use leaves that value alone.

## Example

With a height of 1,725 mm and the shoulder guide 15% down from the crown, the shoulders sit 1,466.25 mm above the ground. Importing the [reference planes](PHASE-087.md) at unit scale places the crown at 1.725 and the shoulder line at 1.46625 in meters. The top and bottom page margins remain outside that measured span.

## Placement data

In a 3D ZIP, `Views.json` includes a `model` section. It records the unit `m`, OBJ up axis `Y`, `heightMM`, `metersPerPixel`, ground, crown and the four landmark heights. Measure upward from the ground for these model values. The original pixel positions still run down from the top of the page.

Use **Shift+F8** to change the guide percentages before exporting. The height field leaves your guide layout, drawing coordinates, source PNG resolution and the [2D view export](PHASE-086.md) intact.

## Windows verification

On 16 December 2026 a hidden Windows dialog with a 1,725 mm figure and custom shoulder guide displayed 1466.25, 1069.50, 845.25 and 431.25 mm. Blank, signed, fractional and overlong entries disabled Next. Offline Blender 5.3.1 imported the four planes from a 1603 × 1001 sheet at the chosen height and verified all four landmark values, shared ground, axes, texture coordinates and opacity links. The 1,000 mm default also passed on both a single view and four equal views. The final save picker was not opened.

## Next check

The landmark values are available as data, but placing them by hand in a modeling scene can introduce small discrepancies. Test separate optional 3D guide lines for the ground, knees, hips, waist, shoulders and crown. Verify imported heights with the same coordinate system as the image planes. [Phase 089](PHASE-089.md) adds separate wire guides and verifies all six levels in Blender.

[Verification](TOOLCHAIN.md) · [Back to the guide](../README.md)
