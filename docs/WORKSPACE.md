<!-- SPDX-License-Identifier: CC0-1.0 -->

# Working in Paint and Materials

Use **Layout** at the top or **File → Layout and keyboard** on smaller screens. **F11** toggles the full-screen window. **Tab** hides the panels, preserving the top row and status line. Press it again or choose **Restore** to bring them back.

The lower right names the active layer, mask or material channel and shows **Hidden** or **Locked** when applicable. Check it before drawing. Change the target with the labeled rows. Paint and Materials keep their own documents, selections, zoom and pan. The brush is shared. The Vector and Figure tools have their own keyboard commands in the [user guide](GUIDE.md).

## Find a control

Press **F6** or choose **Find**. A white outline shows the selected control. The lower left displays the text you type and the matching control name. Search uses the enabled controls visible in the current panels. Names starting with your query take priority over other matches.

- Type a few letters, such as **soft**, **larger**, **layer 2**, **lock layer 2** or **assistant**. Backspace removes a character.
- Use the arrows, Tab or Shift+Tab to cycle through results. Check the name, then press Enter once. Press F6 again to leave search without choosing.
- When the shelf is hidden or shows a different set of brushes, find **brush menu**. The Windows menu lists all ten tips. On a block, choose a [supported tip](PROJECTION.md).
- During a grant, only available inspection, review and takeover controls participate. **Esc** immediately ends sharing, including while searching. Take over before making a manual edit.

## Use the keyboard on the canvas

1. Choose a tool. **B** paints, **E** erases, **I** picks a color or value, **R** selects a rectangle and **H** pans. The bracket keys change brush size.
2. Press **F2** or choose **Keyboard cursor**. The crosshair starts near the center of the visible area. Move with arrows. Each press moves one document pixel, or 16 with Shift. Panning moves in screen units. The cursor stays in the visible area.
3. Press Enter to start, move with arrows, then press Enter again to finish. A single pick takes one press. The airbrush continues while held. Esc cancels an active stroke or selection. The keyboard uses full pressure. A pen provides variable pressure on supported devices.
4. Press F2 to leave cursor mode after finishing. Use **Ctrl+D** to clear a selection, **Ctrl+Z** for Undo and **Ctrl+Y** for Redo. Unlock a protected layer before undoing changes to it. Use [Assistant](PAINT-LIVE.md) to grant a client access to a selected area.

## Arrange the panels

The Layout menu can exchange sides, hide the brush shelf and select one of three dock widths. At widths below 980 logical pixels the shelf hides automatically. Below 800 the dock uses a compact width. The preferred setting returns when space permits.

**Save layout for startup** writes the dock side, preferred width and shelf preference to `%LOCALAPPDATA%\Genesis Art Studio\Painting.layout`. **Reload saved layout** reads that file again. **Restore default layout** resets the panels for the current session. Save afterward to make the reset permanent. Layout files contain no painting, file path, target, grant or lock. A malformed file cannot set a layout. Only use Save when you want to replace the saved preference.

## Independent usability trial

Use fresh profiles, a blank document, a harmless local test client and the same display and input setup. Do not provide the instructions above to the participants during the timed trial. Give each person the same task.

> Make a soft mark in a different size on a new layer. Protect it. Then undo the mark. Allow a helper to change a small rectangle and stop the helper. Put the workspace back in its original arrangement.

Record build, display scale, input device, elapsed time, actions, wrong turns, first unclear label, successful stop and any unintended change. Use anonymous participant codes. The proposed threshold is four of five unfamiliar people finishing in three minutes, every participant able to stop sharing independently and zero destructive errors. Keep simulated input and observed trials separate.

The automated [D checks](D-BUILD.md) cover navigation, rendering, saved settings and Windows messages. Real pen hardware, accessibility software and independent novice performance still need direct testing.
