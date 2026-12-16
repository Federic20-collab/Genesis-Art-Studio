// SPDX-License-Identifier: 0BSD
module brush_tests;

import studio.brushes;
import studio.curves;
import studio.editor;
import studio.pencil : Stabilizer;
import studio.view;
import studio.platform.files;
import studio.platform.swatchfile;
import core.sys.windows.winbase : ExitProcess, GetFileAttributesW;

private __gshared Editor e;
private __gshared BrushFile db, stale;
private enum file = "test.gasbrushes"w;

private int transfer()
{
    e.load(null);
    if (!e.brushes.valid() || e.brushes != starterBrushes || e.chooseBrush(-1) ||
        e.chooseBrush(brushCount) || e.applyBrush(0)) return 1;
    Brush item;
    foreach (i; 0 .. brushCount)
    {
        if (!e.chooseBrush(i) || e.tool != Tool.pencil || !e.captureBrush(item) ||
            item != e.brushes.slots[i] || e.dirty() || e.canUndo()) return 2;
    }
    e.chooseBrush(2);
    e.stepWidth(12);
    e.pen.paint.stroke = 0xffaf12;
    e.pen.paint.strokeOpacity = 72;
    if (!e.captureBrush(e.brushes.slots[0])) return 3;
    e.chooseBrush(5);
    e.load(null);
    if (!e.chooseBrush(0) || e.pen.width != 48 || e.pen.paint.stroke != 0xffaf12 ||
        e.pen.paint.strokeOpacity != 72 || e.stabilizer() != Stabilizer.high ||
        e.profilePoints().levels[4] != 100 || e.profilePoints().levels[0] != 12) return 4;
    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    if (!e.begin(v,Point(100,300)) || e.chooseBrush(5) || e.captureBrush(item)) return 5;
    e.move(v,Point(500,300));
    e.finish();
    if (e.count != 1 || e.strokes[0].radius(0.5) != 24 ||
        e.strokes[0].pressure != e.brushes.slots[0].pressure || e.strokes[0].style.paint.stroke != 0xffaf12)
        return 6;
    e.strokes[0].setGroup("Sample"w);
    e.strokes[0].coat = 4;
    e.use(Tool.edit);
    e.selected = 0;
    e.markSaved();
    const before = e.strokes[0];
    if (!e.captureBrush(item) || item != e.brushes.slots[0] || !e.applyBrush(4)) return 7;
    const after = e.strokes[0];
    if (!e.dirty() || after.style.width != 28 || after.style.profile != Profile.end ||
        after.style.paint.strokeOpacity != 92 || after.pressure != e.brushes.slots[4].pressure ||
        after.id != before.id || after.a != before.a || after.h2 != before.h2 ||
        after.coat != before.coat || after.group != before.group || after.name != before.name ||
        after.style.paint.fill != before.style.paint.fill) return 8;
    if (!e.applyBrush(4)) return 9;
    e.undo();
    if (e.dirty() || e.strokes[0] != before) return 10;
    e.redo();
    if (e.strokes[0] != after) return 11;
    e.strokes[0].locked = true;
    if (e.applyBrush(3) || e.captureBrush(item)) return 12;
    e.strokes[0].locked = false;
    e.strokes[0].hidden = true;
    if (e.applyBrush(3)) return 13;
    e.strokes[0].hidden = false;
    e.closePath();
    if (e.applyBrush(3) || e.captureBrush(item)) return 14;
    const shape = e.strokes[0];
    if (!e.chooseBrush(2) || e.selected >= 0 || e.strokes[0] != shape) return 15;
    // History can restore a selected curve while Pencil is active.
    e.undo();
    if (e.selected != 0 || e.tool != Tool.edit || e.strokes[0].closed()) return 16;
    return 0;
}

private int storage()
{
    if (GetFileAttributesW(file.ptr) != uint.max) return 20;
    scope(exit) { db.close(); stale.close(); }
    BrushBook slots, other;
    if (!db.open(file,slots) || !stale.open(file,other) || slots != starterBrushes) return 21;
    slots.slots[0] = e.brushes.slots[0];
    slots.slots[5].width = 96;
    slots.slots[5].opacity = 0;
    slots.slots[5].pressure.levels[8] = 1;
    if (!db.save(slots) || stale.save(other)) return 22;
    if (!stale.open(file,other) || slots != other) return 23;
    slots.slots[1] = slots.slots[3];
    slots.slots[1].width = 0.5f;
    if (!db.save(slots) || stale.save(other) || !db.open(file,other) || slots != other) return 24;
    other.slots[4].width = 1.25f;
    if (db.save(other)) return 30;
    other.slots[4].width = 97;
    if (db.save(other)) return 25;
    other = slots;
    other.slots[3].pressure.levels[3] = 0;
    if (db.save(other)) return 26;
    Block bytes;
    if (!readProject(file.ptr,bytes)) return 27;
    scope(exit) bytes.free();
    other = starterBrushes;
    if (parseBrushes(bytes.bytes[0..$-8],other) || parseBrushes("GenesisArtStudioBrushes 2",other) ||
        other != starterBrushes) return 28;
    bytes.bytes[$-1] = '!';
    if (!writeFile(file.ptr,bytes.bytes) || db.save(slots) || stale.open(file,other) ||
        stale.save(slots) || !unchanged(file.ptr,bytes) || other != starterBrushes) return 29;
    return 0;
}

extern(C) void brushTestEntry()
{
    const code = transfer();
    ExitProcess(code ? code : storage());
}
