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
    auto tuned = &slots.slots[2];
    tuned.steady = Stabilizer.adaptive;
    tuned.title[0..9] = "Fine seam"w;
    tuned.dynamics.stops = [12,35,90];
    tuned.dynamics.levels = [30,60,95,85,12];
    tuned.dynamics.variation = 22;
    tuned.dynamics.seed = 20;
    tuned.dynamics.floor = 12;
    tuned.dynamics.entry = 14;
    tuned.dynamics.exit = 20;
    if (!db.save(slots) || !db.open(file,other) || slots != other || !other.extended()) return 31;
    other.slots[2].dynamics.stops[2] = 35;
    if (db.save(other)) return 32;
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

private int inkChecks()
{
    import studio.pencil : PencilTrace;
    import studio.document : Writer, Document, parse, serialize;
    Dynamics d;
    d.levels = [30,80,100,65,20];
    d.stops = [20,40,90];
    if (d.width(10) != 0.55 || d.width(40) != 1 || d.width(90) != 0.65) return 33;
    d.response = 100;
    d.floor = 20;
    if (d.factor(0.4,0.5) != 0.4) return 34;
    d.entry = 20;
    d.exit = 10;
    if (d.factor(0,1) || d.factor(1,1) || d.factor(0.1,1)!=0.275 || d.factor(0.5,1)!=d.width(50)) return 35;
    d.variation = 40;
    const before = d.factor(0.38,1);
    d.seed = 14;
    if (d.factor(0.38,1)==before || d.factor(0.38,1)!=d.factor(0.38,1)) return 36;
    static __gshared Stroke[PencilTrace.maxPieces] lines, slow;
    int previous;
    foreach (ms; [80u,2u])
    {
        PencilTrace trace;
        trace.start(Point(100,300),0,Stabilizer.adaptive,1,80,Page.init,100);
        foreach (i; 1 .. 61) trace.append(Point(100+i*3,300+(i%2 ? 4 : -4)),60,100+i*ms);
        Style pen;
        pen.profile = Profile.even;
        uint seed;
        const n = trace.fit(lines[],0,pen,0.35,1,seed,Pressure.init,null,d);
        if (n <= 0 || lines[0].a != Point(100,300) || lines[n-1].b!=Point(280,296) ||
            lines[0].dynamics.start || lines[n-1].dynamics.end!=1) return 37;
        foreach (i; 1 .. n)
            if (lines[i-1].dynamics.end!=lines[i].dynamics.start ||
                lines[i-1].radius(1)!=lines[i].radius(0)) return 38;
        if (previous && previous==n && slow[0..n]==lines[0..n]) return 39;
        slow[0..n]=lines[0..n];
        previous=n;
    }
    Stroke s;
    s.span(Point(100,300),Point(500,300));
    s.id=1;
    s.defaultName();
    s.style.profile=Profile.even;
    s.style.width=8.5f;
    s.pressure.levels[3]=30;
    s.dynamics=d;
    e.load((&s)[0..1]);
    View view;
    view.resize(1600,1000,0,1);
    view.actualSize();
    e.use(Tool.eraser);
    if (!e.press(view,Point(300,300),false,false)) return 40;
    e.finish();
    if (e.count!=2 || e.strokes[0].dynamics.end>=0.5 || e.strokes[1].dynamics.start<=0.5) return 41;
    foreach (ref part; e.scene()) foreach (i; 0 .. 21)
    {
        const u = i/20.0;
        const delta = part.radius(u)-s.radius(part.dynamics.position(u));
        if (delta < -1e-8 || delta > 1e-8) return 42;
    }
    static __gshared Document doc;
    char[8192] data = void;
    auto w = Writer(data[]);
    if (!serialize(w,e.scene(),e.layers) || data[0..19]!="GenesisArtStudio 20" ||
        !parse(data[0..w.used],doc) || doc.count!=2) return 43;
    foreach (i; 0..2) if (!doc.items[i].equivalent(e.strokes[i])) return 44;
    data[18]='1';
    if (parse(data[0..w.used],doc)) return 45;
    e.undo();
    if (e.count!=1 || !s.equivalent(e.strokes[0])) return 46;
    return 0;
}

extern(C) void brushTestEntry()
{
    const code = transfer();
    const second = code ? code : inkChecks();
    ExitProcess(second ? second : storage());
}
