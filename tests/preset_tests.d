// SPDX-License-Identifier: CC0-1.0
module preset_tests;

import studio.curves;
import studio.editor;
import studio.view;
import studio.presets;
import studio.platform.files;
import studio.platform.swatchfile;
import core.sys.windows.winbase : ExitProcess, GetFileAttributesW;

private __gshared Editor e;
private __gshared Stroke sample;
private __gshared SwatchFile db, stale;
private __gshared PalettePage slots, other;
private enum file = "personal.gaspalette"w;

private int transfer()
{
    foreach (i; 0 .. 4) if (!e.palette(i).valid()) return 1;
    if (e.palette(-1) || e.palette(4) || e.personal != builtins[0]) return 2;
    sample.id = 1;
    sample.defaultName();
    sample.loop.box(Point(100,100),Point(500,300),false);
    sample.style.paint.fillOpacity = 37;
    sample.style.paint.strokeOpacity = 63;
    e.load((&sample)[0..1]);
    const p = &builtins[1].ramps[3];
    if (e.applyPreset(*p)) return 3;
    e.selectId(1);
    if (!e.applyPreset(*p)) return 4;
    auto s = &e.strokes[0];
    if (s.gradient.count() != 6 || s.gradient.start != Point(300,100) || s.gradient.end != Point(300,300) ||
        s.style.paint.fillOpacity != 37 || s.style.paint.strokeOpacity != 63 ||
        s.gradient.at(2,0) != ColorStop(44,0xffda88,92)) return 5;
    const painted = *s;
    if (!e.personal.ramps[0].capture(*s) || e.personal.ramps[0] != *p) return 6;
    if (!e.applyPreset(*p)) return 7;
    e.undo();
    if (*s != sample || e.dirty() || e.canUndo()) return 8;
    e.redo();
    if (*s != painted) return 9;
    e.toggleGradient();
    e.selectStop(4);
    if (!e.applyPreset(builtins[1].ramps[5]) || e.stopIndex() != 0 ||
        s.gradient.start != Point(300,200) || s.gradient.end != Point(300,400)) return 10;
    s.gradient.start = Point(240,130);
    if (!e.applyPreset(builtins[2].ramps[3]) || s.gradient.start != Point(240,130)) return 11;
    s.locked = true;
    if (e.applyPreset(*p) || p.apply(*s)) return 12;
    s.locked = false;
    s.style.paint.solid = false;
    if (e.applyPreset(*p) || p.apply(*s)) return 13;
    e.load(null);
    if (e.personal.ramps[0] != *p) return 14;
    return 0;
}

private int storage()
{
    if (GetFileAttributesW(file.ptr) != uint.max) return 20;
    scope(exit) { db.close(); stale.close(); }
    if (!db.open(file,slots) || !stale.open(file,other) || slots != initialPalette) return 21;
    slots.colors[15] = 0x012345;
    slots.ramps[1] = builtins[1].ramps[3];
    foreach (pos; [5,99]) if (slots.ramps[1].gradient.insert(pos,slots.ramps[1].first) < 0) return 22;
    slots.ramps[1].gradient.startOpacity = 0;
    foreach (ref p; slots.ramps) p = slots.ramps[1];
    if (!db.save(slots) || stale.save(other)) return 23;
    if (!stale.open(file,other) || slots != other) return 24;
    slots.colors[1] = 0xfedcba;
    if (!db.save(slots) || stale.save(other)) return 25;
    if (!db.open(file,other) || slots != other) return 26;
    other.ramps[0].gradient.middle[0].position = 0;
    if (db.save(other)) return 27;
    Block bytes;
    if (!readProject(file.ptr,bytes)) return 28;
    scope(exit) bytes.free();
    if (parsePalette(bytes.bytes[0..$-6],other) || parsePalette("GenesisArtStudioPalette 9",other)) return 29;
    bytes.bytes[$-1] = '!';
    if (!writeFile(file.ptr,bytes.bytes) || db.save(slots) || stale.open(file,other) ||
        stale.save(slots) || !unchanged(file.ptr,bytes)) return 30;
    return 0;
}

extern(C) void presetTestEntry()
{
    const code = transfer();
    ExitProcess(code ? code : storage());
}
