<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 001 · Windows canvas

14 December 2026 · Local prototype

Open `build/Genesis Art Studio.exe`. The blank page has a fixed size of 1600 × 1000 document pixels. The initial view fits it into the available space. The window title is Untitled. Closing the window discards the view settings.

## Controls

| Gesture | Result |
| --- | --- |
| Mouse wheel over the workspace | Zoom around the pointer from 5% to 3200%. One upward notch multiplies the scale by 1.2. |
| Left or middle mouse drag | Move the page. Press Escape during the drag to restore the previous view. |
| Arrow keys | Move the view in steps of 48 device-independent pixels. |
| Plus or minus key or toolbar button | Zoom around the center of the view. |
| 0, F, Home or Fit | Center the page and keep it fitted as the window changes size. |
| 1 or the zoom percentage | Center at actual size, with one display pixel per document pixel. |
| G or Grid | Toggle an adaptive guide grid. The grid belongs to the view. |
| Tab or Shift+Tab, then Enter or Space | Focus and activate a toolbar control. Escape clears toolbar focus. |

Try pressing **G**, pointing at a grid intersection away from the center and scrolling once. The spacing changes and the intersection stays under the pointer. Drag to move the sheet. Press **0** to recover the full page at any time.

The status bar shows integer coordinates relative to the upper left of the page, with X increasing rightward and Y downward. It shows dashes outside the page. Narrow windows hide the size label and secondary shortcut hints.

## Implementation and checks

The navigation code uses double precision. It calculates screen positions from the view center and scale. On wheel input it computes the point under the pointer before and after the scale change and shifts the center by the difference. The document dimensions never change. The window requests per-monitor DPI awareness and uses the suggested bounds when the monitor scale changes.

| Check | Observation |
| --- | --- |
| [Navigation tests](../tests/view_tests.d) | Passed at simulated display scales of 100%, 125%, 150%, 175% and 200%. Coverage includes fractional wheel input, both zoom limits, coordinate round trips, grid spacing, panning, fit, resize and zero-size input. |
| Live Windows navigation | An off-center grid intersection stayed fixed as zoom changed from 64.9% to 77.9%. After a drag, the same intersection followed the pointer and the coordinate readout stayed at 399, 399. |
| Live resizing | Narrowing the window changed the fitted zoom to 36.8%. After switching to 100% and clicking plus, maximizing and restoring preserved 120%. |
| Live controls | Grid, G, 1, 0, Tab and Enter worked. Closing and reopening produced a blank fitted page. |
| Origin and dependencies | The build checks the registered sources and imports, verifies SPDX markers and hashes, and writes the local executable record. |

The five display scales were tested in code. Physical monitor transitions, forced device loss and long-running performance have not been tested. There are no stroke, file or export tools yet.

## Sources and rights

Current code and tests use [0BSD](../LICENSE). Original artwork and documentation use [CC0-1.0](../LICENSE-CC0). The toolbar mark, title bar icon and grid are constructed by the program. No artwork, font package or external source package was imported.

The local Windows SDK supplied interface IDs and calling conventions. The implementation uses the documented [Direct2D factory](https://learn.microsoft.com/en-us/windows/win32/api/d2d1/nf-d2d1-d2d1createfactory), [DirectWrite factory](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-dwritecreatefactory), [wheel input](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-mousewheel) and [DPI change messages](https://learn.microsoft.com/en-us/windows/win32/hidpi/wm-dpichanged). Installed tools and system components keep their own terms. See the [file register](../PROVENANCE.json), [license](../LICENSE) and [toolchain notes](TOOLCHAIN.md).
