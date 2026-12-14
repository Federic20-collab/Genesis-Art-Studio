// SPDX-License-Identifier: 0BSD
module pencil_tests;

import studio.curves;
import studio.document;
import studio.editor;
import studio.pencil;
import studio.mirror : MirrorAxis;
import studio.selection : CoatState, freshCoat;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Document doc;
private __gshared Stroke[maxCurves] drawing;
private __gshared char[65536] bytes;

private int gesture()
{
    View view;
    view.resize(1600,1000,0,1);
    view.actualSize();
    e.load(null);
    e.use(Tool.pencil);
    e.pen.width = 9;
    e.pen.paint.stroke = 0x1675ae;
    e.pen.paint.strokeOpacity = 84;
    if (e.press(view,Point(-2,40),false,false) || e.busy()) return 1;
    if (!e.press(view,Point(10,20),false,false)) return 2;
    e.finish();
    if (e.count || e.canUndo() || e.dirty()) return 3;
    if (!e.press(view,Point(10,20),false,false)) return 4;
    e.move(view,Point(140,20));
    e.move(view,Point(140,100));
    e.move(view,Point(310,100));
    if (e.count || e.dirty() || e.canUndo() || e.pencilPreview().length != 3 ||
        e.pencilPreview()[2].b != Point(310,100)) return 5;
    e.cancel();
    if (e.count || e.busy() || e.canUndo() || e.dirty() || e.copySeed() != 1) return 6;

    e.press(view,Point(10,20),true,false);
    e.move(view,Point(140,20));
    e.move(view,Point(140,100));
    e.move(view,Point(310,100));
    e.finish();
    if (!e.dirty() || e.count != 3 || !e.canUndo() || e.selected >= 0 ||
        e.tool != Tool.pencil || e.copySeed() != 4) return 7;
    foreach (i; 0 .. e.count)
    {
        const s = &e.strokes[i];
        if (s.id != i+1 || s.closed() || !s.editable() || !validName(s.label()) ||
            !validName(s.groupName()) || s.group != e.strokes[0].group ||
            s.style.width != 9 || s.style.paint.stroke != 0x1675ae || s.style.paint.strokeOpacity != 84 ||
            (i && e.strokes[i-1].b != s.a)) return 8;
    }
    if (e.strokes[0].style.profile != Profile.start || e.strokes[1].style.profile != Profile.even ||
        e.strokes[2].style.profile != Profile.end || e.pen.profile != Profile.both) return 9;
    auto writer = Writer(bytes[]);
    if (!serialize(writer,e.strokes[0..e.count]) || !parse(bytes[0..writer.used],doc) ||
        doc.count != e.count) return 10;
    foreach (i; 0 .. e.count) if (!doc.items[i].equivalent(e.strokes[i])) return 11;
    e.undo();
    if (e.count || e.dirty() || e.canUndo() || !e.canRedo()) return 12;
    e.press(view,Point(60,40),false,false);
    e.move(view,Point(180,120));
    e.cancel();
    if (e.count || !e.canRedo()) return 13;
    e.redo();
    if (e.count != 3 || e.canRedo() || e.strokes[2] != doc.items[2]) return 14;
    e.markSaved();
    // Drawing over ink always starts a fresh stroke. Clamp to page edges.
    e.press(view,Point(80,20),false,false);
    e.move(view,Point(1750,-50));
    e.finish();
    if (e.count != 4 || e.strokes[3].a != Point(80,20) || e.strokes[3].b != Point(1600,0) ||
        e.strokes[3].group[0] || e.strokes[3].style.profile != Profile.both) return 15;
    e.undo();
    if (e.dirty() || e.count != 3) return 16;
    view.resize(950,700,110,1.5);
    view.zoomAt(view.midpoint(),3);
    view.pan(44,-35);
    const start = Point(680,455), end = Point(900,510);
    if (!e.press(view,view.screen(start),false,false)) return 17;
    e.move(view,view.screen(end));
    e.finish();
    if (e.count != 4 || length(minus(e.strokes[3].a,start)) > 1e-8 ||
        length(minus(e.strokes[3].b,end)) > 1e-8) return 18;
    // At very high DPI the minimum zoom can span over 100 page pixels
    // inside the normal smoothing radius. A line must still be accepted.
    view.resize(900,600,110,3.0);
    view.zoomAt(view.midpoint(),View.minZoom);
    if (!e.press(view,view.screen(Point(200,350)),false,false)) return 19;
    e.move(view,view.screen(Point(1300,650)));
    e.finish();
    if (e.count != 5 || length(minus(e.strokes[4].b,Point(1300,650))) > 1e-7) return 20;
    return 0;
}

private int fitting()
{
    PencilTrace t;
    uint next;
    Style pen;
    pen.profile = Profile.even;
    t.start(Point(10,100),0);
    if (t.append(Point(10,100)) || t.append(Point(-1,20))) return 21;
    foreach (i; 1 .. 5000) t.append(Point(10+i*0.25,100));
    if (t.count > PencilTrace.capacity || t.fit(drawing,0,pen,1,1,next) != 1 ||
        drawing[0].a != Point(10,100) || drawing[0].b != Point(1259.75,100) ||
        drawing[0].style.profile != Profile.even || next != 2) return 22;
    t.start(Point(60,200),0);
    foreach (i; 1 .. 101)
    {
        const x = i/100.0;
        t.append(Point(60+400*x,200-400*x*(1-x)));
    }
    const n = t.fit(drawing,0,pen,1.25,5,next);
    if (n < 1 || n > 6 || drawing[0].a != Point(60,200) || drawing[n-1].b != Point(460,200)) return 23;
    // The fitted arch follows the recorded path between samples.
    foreach (i; 0 .. n) foreach (k; 0 .. 101)
    {
        const p = drawing[i].at(k/100.0);
        const x = (p.x-60)/400;
        const dy = p.y-(200-400*x*(1-x));
        if (!(dy >= -2 && dy <= 2)) return 24;
    }
    t.start(Point(100,100),0);
    t.append(Point(200,100));
    t.append(Point(200,200));
    t.append(Point(100,200));
    t.append(Point(100,100));
    if (t.fit(drawing,0,pen,2,1,next) != 4 || drawing[0].a != drawing[3].b) return 25;
    drawing[0].id = uint.max-1;
    drawing[0].setGroup("Pencil #1"w);
    if (t.fit(drawing,1,pen,2,uint.max-1,next) != 4 || drawing[1].id != 2 ||
        drawing[1].group == drawing[0].group || drawing[4].id != 5) return 26;
    t.start(Point(0,0),0);
    foreach (i; 1 .. 170) t.append(Point(i*5,i%2 ? 80 : 0));
    if (t.fit(drawing,0,pen,1,21,next) >= 0 || next != 21) return 27;
    return 0;
}

private int coats()
{
    PencilTrace t;
    uint next;
    Style pen;
    pen.paint.strokeOpacity = 50;
    t.start(Point(10,100),0);
    t.append(Point(150,100));
    t.append(Point(150,300));
    t.append(Point(300,300));
    if (t.fit(drawing,0,pen,1,1,next) != 3 || !drawing[0].coat ||
        drawing[0].coat != drawing[1].coat || drawing[0].coat != drawing[2].coat) return 41;
    e.load(drawing[0..3]);
    if (!e.selectAll() || e.selectedCoat() != CoatState.combined || !e.setCoat(true) ||
        e.canUndo() || !e.setGroup(null) || e.selectedCoat() != CoatState.combined) return 42;
    e.markSaved();
    if (!e.setCoat(false) || e.selectedCoat() != CoatState.separate || !e.dirty()) return 43;
    e.undo();
    if (e.dirty() || e.selectionCount() != 3 || e.selectedCoat() != CoatState.combined) return 44;
    e.redo();
    if (!e.toggleMember(1) || e.setCoat(true) || e.strokes[0].coat || e.strokes[2].coat) return 45;
    if (!e.selectAll() || !e.setCoat(true) || !e.duplicate() || e.count != 6 ||
        e.selectedCoat() != CoatState.combined || e.strokes[0].coat == e.strokes[3].coat) return 46;
    e.undo();
    if (e.count != 3 || !e.mirrorCopy(MirrorAxis.init) || e.count != 6 ||
        e.selectedCoat() != CoatState.combined || e.strokes[0].coat == e.strokes[3].coat) return 47;
    e.undo();
    if (!e.selectId(1) || !e.duplicate() || e.strokes[1].coat) return 48;
    e.undo();
    e.selectId(1);
    e.closePath();
    if (!e.strokes[0].closed() || e.strokes[0].coat) return 49;
    e.undo();
    if (e.strokes[0].closed() || !e.strokes[0].coat) return 50;

    drawing[1].style.paint.strokeOpacity = 80;
    e.load(drawing[0..3]);
    if (!e.selectAll() || e.setCoat(true) || e.canUndo()) return 51;
    drawing[1].style.paint.strokeOpacity = 50;
    drawing[1].style.paint.stroke ^= 1;
    e.load(drawing[0..3]);
    if (!e.selectAll() || e.setCoat(true) || e.canUndo()) return 52;
    drawing[1].style.paint.stroke ^= 1;
    drawing[1].locked = true;
    e.load(drawing[0..3]);
    if (!e.selectId(2) || e.setCoat(false) || e.canUndo()) return 53;
    foreach (i; 0 .. maxCurves) drawing[i].coat = i+1;
    if (freshCoat(drawing[0..maxCurves-1]) != maxCurves || freshCoat(drawing[]) != 0) return 54;
    return 0;
}

private int capacity()
{
    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    foreach (i; 0 .. maxCurves)
    {
        drawing[i] = Stroke.init;
        drawing[i].id = i+1;
        drawing[i].span(Point(0,0),Point(60,40));
        drawing[i].defaultName();
    }
    e.load(drawing[0..maxCurves-1]);
    e.use(Tool.pencil);
    e.press(v,Point(10,20),false,false);
    e.move(v,Point(150,20));
    e.move(v,Point(150,200));
    if (!e.pencilRejected() || e.pencilPreview().length != maxCurves-1) return 31;
    e.finish();
    if (e.dirty() || e.canUndo() || e.count != maxCurves-1 || e.copySeed() != maxCurves) return 32;
    e.press(v,Point(10,20),false,false);
    e.move(v,Point(160,20));
    e.finish();
    if (e.count != maxCurves || e.press(v,Point(11,10),false,false) || !e.full) return 33;
    e.undo();
    if (e.dirty() || e.count != maxCurves-1) return 34;
    foreach (i; 0 .. e.count) if (e.strokes[i] != drawing[i]) return 35;
    return 0;
}

extern(C) void pencilTestEntry()
{
    auto code = gesture();
    if (!code) code = fitting();
    if (!code) code = coats();
    if (!code) code = capacity();
    ExitProcess(code);
}
