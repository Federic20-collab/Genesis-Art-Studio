// SPDX-License-Identifier: 0BSD
module pressure_tests;

import studio.curves;
import studio.document;
import studio.editor;
import studio.pencil;
import studio.platform.pen;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared View v;
private __gshared Editor e;
private __gshared Document doc;
private __gshared char[65536] bytes;

private int packets()
{
    PenPacket p;
    if (p.level() != 100 || p.contact() || p.cancelled()) return 1;
    p.pointer.flags = 4;
    if (p.level() != 100 || p.level(36) != 36) return 2;
    p.mask = 1;
    if (p.level() != 1) return 3;
    p.pressure = 512;
    if (p.level() != 50) return 4;
    p.pressure = 1024;
    if (p.level() != 100) return 5;
    p.pointer.flags = 0x8000;
    p.pressure = 0;
    if (!p.cancelled() || p.level(65) != 65) return 6;
    // No physical tablet or message queue is needed. An absent pointer
    // must not masquerade as an in-contact pen.
    if (readPen(0,p)) return 7;
    return 0;
}

private int liftBatch()
{
    import core.sys.windows.windef : POINT;
    static __gshared PenPacket[7] history;
    foreach (ref p; history)
    {
        p.pointer.id = 42;
        p.pointer.kind = 3;
        p.pointer.flags = 4;
        p.mask = 1;
        p.pointer.pixel = POINT(999,999);
    }
    history[0].pointer.flags = 0;
    history[1].pointer.pixel = POINT(650,500);
    history[1].pressure = 256;
    history[2].pointer.id = 43;
    history[3].pointer.flags = 0x8004;
    history[4].pointer.flags = 0;
    history[5].pointer.kind = 2;
    history[6].pointer.pixel = POINT(500,500);
    history[6].pressure = 1024;
    v.resize(1600,1000,0,1.5);
    v.zoom = 1.5;
    e.load(null);
    e.use(Tool.pencil);
    e.pen.profile = Profile.even;
    if (!e.press(v,Point(100,300),false,false,10)) return 35;
    ubyte level = 10;
    queueContacts(e,v,42,history[0..1],POINT(-50,-50),level);
    if (level != 10) return 36;
    queueContacts(e,v,42,history[],POINT(-50,-50),level);
    if (level != 25 || history[0].level(level) != 25) return 37;
    e.move(v,Point(500,300),false,false,level);
    e.finish();
    if (e.count != 1 || e.strokes[0].a != Point(100,300) || e.strokes[0].b != Point(500,300) ||
        e.strokes[0].pressure.levels[4] != 100 || e.strokes[0].pressure.levels[8] != 25) return 38;
    e.undo();
    if (e.count || e.dirty()) return 39;
    return 0;
}

private int displayTransitions()
{
    import core.sys.windows.windef : POINT;
    static __gshared PenPacket[3] samples;
    e.use(Tool.pencil);
    foreach (int dpi; [96,120,144,168,192,240,96])
    {
        const ratio = dpi/96.0;
        v.resize(1600,1000,0,ratio);
        v.zoom = ratio;
        e.load(null);
        e.use(Tool.pencil);
        if (!e.press(v,Point(100,300),false,false,10)) return 40;
        foreach (i; 1 .. 3)
        {
            auto p = &samples[i];
            p.pointer.id = 48;
            p.pointer.kind = 3;
            p.pointer.flags = 4;
            p.pointer.pixel = POINT(v.clientPixel(i == 2 ? 300 : 400)-1920,v.clientPixel(300)+72);
            p.mask = 1;
            p.pressure = i == 2 ? 1024 : 256;
        }
        ubyte level = 10;
        queueContacts(e,v,48,samples[],POINT(1920,-72),level);
        e.move(v,Point(500,300),false,false,level);
        e.finish();
        if (level != 25 || e.count != 1 || e.strokes[0].a != Point(100,300) ||
            e.strokes[0].b != Point(500,300) || e.strokes[0].pressure.levels[4] != 100) return 41;
        e.undo();
        if (e.count || e.dirty()) return 42;
    }
    return 0;
}

private int draw()
{
    v.resize(1600,1000,0,1);
    v.actualSize();
    e.load(null);
    e.use(Tool.pencil);
    e.pen.width = 40;
    e.pen.profile = Profile.even;
    if (!e.canPressure() || !e.press(v,Point(100,300),false,false,10)) return 8;
    e.queuePen(v,Point(300,300),100);
    e.move(v,Point(500,300),false,false,30);
    if (e.scene().length != 1 || e.count || e.dirty() || e.scene()[0].radius(0) != 2 ||
        e.scene()[0].radius(0.5) != 20 || e.scene()[0].radius(1) != 6) return 9;
    const preview = e.scene()[0];
    e.finish();
    if (e.count != 1 || e.strokes[0] != preview || !e.dirty()) return 10;
    Samples samples;
    if (!samples.hit(preview,Point(300,316),0,1) || samples.hit(preview,Point(110,316),0,1)) return 11;
    auto w = Writer(bytes[]);
    if (!serialize(w,e.strokes[0..1]) || bytes[signature.length-1] != '9' ||
        !parse(bytes[0..w.used],doc) || !doc.items[0].equivalent(preview)) return 12;
    e.undo();
    if (e.count || e.dirty()) return 13;
    e.redo();
    if (e.count != 1 || e.strokes[0] != preview) return 14;
    e.use(Tool.eraser);
    e.begin(v,Point(300,300));
    e.finish();
    if (e.count != 2 || e.strokes[0].pressure.end >= 0.5 || e.strokes[1].pressure.start <= 0.5 ||
        e.strokes[0].radius(1) < 16 || e.strokes[1].radius(0) < 16) return 15;
    w = Writer(bytes[]);
    if (!serialize(w,e.strokes[0..2]) || !parse(bytes[0..w.used],doc) ||
        !doc.items[0].equivalent(e.strokes[0]) || !doc.items[1].equivalent(e.strokes[1])) return 16;
    e.undo();
    if (e.strokes[0] != preview) return 17;
    return 0;
}

private int graph()
{
    e.use(Tool.edit);
    e.selected = 0;
    e.markSaved();
    const before = e.strokes[0];
    if (!e.beginPressure()) return 18;
    e.adjustPressure(0,20);
    e.adjustPressure(8,100);
    if (e.profilePoints().levels[4] != 60 || e.dirty()) return 19;
    e.cancel();
    if (e.dirty() || e.strokes[0] != before) return 20;
    e.beginPressure();
    e.adjustPressure(8,10);
    e.adjustPressure(0,90);
    e.finish();
    if (e.strokes[0].pressure.levels[4] != 50 || !e.dirty()) return 21;
    e.undo();
    if (e.strokes[0] != before || e.dirty()) return 22;
    e.redo();
    e.resetPressure();
    if (!e.strokes[0].pressure.flat()) return 23;
    auto w = Writer(bytes[]);
    if (!serialize(w,e.strokes[0..1]) || bytes[signature.length-1] != '1') return 24;
    e.undo();
    e.closePath();
    if (!e.strokes[0].closed() || !e.strokes[0].pressure.flat() || e.beginPressure()) return 25;
    e.undo();
    e.strokes[0].locked = true;
    if (e.beginPressure()) return 26;
    e.strokes[0].locked = false;
    e.strokes[0].hidden = true;
    if (e.beginPressure()) return 27;
    return 0;
}

private int brush()
{
    e.load(null);
    e.use(Tool.pencil);
    e.pen.profile = Profile.even;
    e.beginPressure();
    e.adjustPressure(0,10);
    e.adjustPressure(8,90);
    e.finish();
    if (e.dirty() || e.canUndo()) return 28;
    e.begin(v,Point(100,100));
    e.move(v,Point(200,100));
    e.move(v,Point(200,200));
    e.finish();
    if (e.count != 2 || e.strokes[0].pressure.levels[0] != 10 ||
        e.strokes[0].pressure.levels[8] != 50 || e.strokes[1].pressure.levels[0] != 50 ||
        e.strokes[1].pressure.levels[8] != 90) return 29;
    e.undo();
    if (e.count) return 30;
    e.begin(v,Point(100,100),false,false,50);
    e.move(v,Point(500,100),false,false,50);
    e.finish();
    if (e.count != 1 || e.strokes[0].pressure.levels[0] != 5 || e.strokes[0].pressure.levels[8] != 45) return 31;
    e.resetPressure();
    if (!e.profilePoints().flat() || e.strokes[0].pressure.flat()) return 32;
    e.begin(v,Point(100,400));
    e.move(v,Point(500,400));
    e.finish();
    if (e.count != 2 || !e.strokes[1].pressure.flat()) return 33;
    PencilTrace t;
    t.start(Point(0,200),0,Stabilizer.low,1,13);
    foreach (i; 1 .. 1400) t.append(Point(i,200),55);
    t.append(Point(1400,200),87);
    uint seed;
    if (t.fit(doc.items,0,e.pen,2,1,seed) != 1 || doc.items[0].pressure.levels[0] != 13 ||
        doc.items[0].pressure.levels[8] != 87) return 34;
    return 0;
}

extern(C) void pressureTestEntry()
{
    auto code = packets();
    if (!code) code = liftBatch();
    if (!code) code = draw();
    if (!code) code = graph();
    if (!code) code = brush();
    if (!code) code = displayTransitions();
    ExitProcess(code);
}
