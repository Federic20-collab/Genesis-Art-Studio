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

// Integrate vertical travel along the fitted cubics, counting overshoot
// as well as the distance between anchors.
private double wobble(const(Stroke)[] items)
{
    double total = 0;
    foreach (ref s; items)
    {
        double y = s.a.y;
        foreach (j; 1 .. 33)
        {
            const next = s.at(j/32.0).y;
            total += next > y ? next-y : y-next;
            y = next;
        }
    }
    return total;
}

private Point shaky(int i)
{
    return Point(400+4*i,300+(i == 0 || i == 40 ? 0 : (i%2 ? 3 : -3)));
}

private int stabilization()
{
    Style pen;
    PencilTrace t;
    uint next;
    double raw = 0;
    foreach (setting; [Stabilizer.off, Stabilizer.low, Stabilizer.high])
    {
        t.start(shaky(0),0,setting);
        foreach (i; 1 .. 41) t.append(shaky(i));
        const count = t.fit(drawing,0,pen,0.65,1,next);
        if (count < 1 || drawing[0].a != shaky(0) || drawing[count-1].b != shaky(40)) return 61;
        const motion = wobble(drawing[0..count]);
        if (setting == Stabilizer.off)
        {
            raw = motion;
            if (raw < 200) return 62;
        }
        else if (!(motion < raw*0.4)) return 63;
        // Repeated previews are deterministic and never compound the filter.
        if (t.fit(doc.items,0,pen,0.65,1,next) != count) return 64;
        foreach (k; 0 .. count) if (drawing[k] != doc.items[k]) return 65;
    }
    t.start(Point(110,110),0,Stabilizer.high);
    t.append(Point(240,110));
    t.append(Point(240,300));
    if (t.fit(drawing,0,pen,2,1,next) != 2 || drawing[0].b != Point(240,110)) return 66;
    t.start(Point(0,0),0,Stabilizer.high);
    foreach (i; 1 .. 5001) t.append(Point(i/4.0,0));
    if (t.fit(drawing,0,pen,1,1,next) != 1 || drawing[0].b != Point(1250,0)) return 67;

    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    e.load(null);
    if (e.cycleStabilizer() || e.stabilizer() != Stabilizer.off) return 68;
    e.use(Tool.pencil);
    if (!e.cycleStabilizer() || e.stabilizer() != Stabilizer.low ||
        !e.cycleStabilizer() || e.stabilizer() != Stabilizer.high || e.dirty() || e.canUndo()) return 69;
    if (!e.press(v,shaky(0),true,false) || e.cycleStabilizer()) return 70;
    foreach (i; 1 .. 41)
    {
        e.move(v,shaky(i));
        const preview = e.pencilPreview();
        if (!preview.length || preview[0].a != shaky(0) || preview[$-1].b != shaky(i)) return 71;
    }
    const n = cast(int)e.pencilPreview().length;
    foreach (i; 0 .. n) drawing[i] = e.pencilPreview()[i];
    e.finish();
    if (e.count != n || !e.dirty() || wobble(e.strokes[0..n]) >= raw*0.4) return 72;
    foreach (i; 0 .. n) if (drawing[i] != e.strokes[i]) return 73;
    e.undo();
    if (e.count || e.dirty() || !e.canRedo() || e.stabilizer() != Stabilizer.high) return 74;

    // The same screen-space drag on a 2x display at 100% covers twice
    // the document distance. Both the tolerance and filter must follow.
    v.resize(1600,1000,0,2);
    v.actualSize();
    const offset = Point(160,0);
    if (!e.press(v,plus(shaky(0),offset),true,false)) return 75;
    foreach (i; 1 .. 41) e.move(v,plus(shaky(i),offset));
    const scaled = e.pencilPreview();
    if (scaled.length != n) return 76;
    foreach (k; 0 .. n) foreach (i; 0 .. 11)
    {
        const expected = plus(drawing[k].at(i/10.0),offset);
        if (length(minus(expected,v.screen(scaled[k].at(i/10.0)))) > 1e-6) return 77;
    }
    e.cancel();
    if (e.count || !e.canRedo() || !e.cycleStabilizer() || e.stabilizer() != Stabilizer.off) return 78;
    e.redo();
    if (e.count != n || e.stabilizer() != Stabilizer.off) return 79;
    foreach (i; 0 .. n) if (drawing[i] != e.strokes[i]) return 80;
    return 0;
}

private int symmetry()
{
    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    e.load(null);
    MirrorAxis axis;
    if (e.symmetryOn() || e.setSymmetry(true,axis)) return 81;
    if (!e.chooseBrush(2) || !e.setSymmetry(true,axis) ||
        e.setSymmetry(true,MirrorAxis(true,1001)) || e.symmetryAxis() != axis) return 82;
    e.pen.profile = Profile.both;
    e.pen.paint.strokeOpacity = 37;
    if (!e.begin(v,Point(100,300),true,false,40) || e.setSymmetry(false,axis)) return 83;
    e.move(v,Point(260,300),false,false,80);
    if (e.scene().length != 2 || e.scene()[1].b != Point(1340,300) || e.count || e.dirty()) return 84;
    e.move(v,Point(260,500),false,false,60);
    if (e.scene().length != 4 || e.scene()[3].b != Point(1340,500) || e.canUndo()) return 85;
    foreach (i; 0 .. 4) drawing[i] = e.scene()[i];
    e.cancel();
    if (e.count || e.dirty() || e.canUndo() || e.copySeed() != 1) return 86;
    if (!e.begin(v,Point(100,300),true,false,40)) return 87;
    e.move(v,Point(260,300),false,false,80);
    e.move(v,Point(260,500),false,false,60);
    e.finish();
    if (e.count != 4 || !e.dirty() || e.copySeed() != 5 || !e.strokes[0].coat ||
        !e.strokes[0].group[0]) return 88;
    foreach (i; 0 .. 4)
    {
        const s = &e.strokes[i];
        if (*s != drawing[i] || s.id != i+1 || s.coat != e.strokes[0].coat ||
            s.group != e.strokes[0].group || s.style.paint.strokeOpacity != 37 ||
            s.style.profile != (i%2 ? Profile.end : Profile.start)) return 89;
        if (i < 2)
        {
            const copy = &e.strokes[i+2];
            if (s.pressure != copy.pressure || s.style != copy.style) return 90;
            foreach (j; 0 .. 11)
                if (length(minus(axis.reflection().map(s.at(j/10.0)),copy.at(j/10.0))) > 1e-7) return 91;
        }
    }
    auto w = Writer(bytes[]);
    if (!serialize(w,e.scene()) || !parse(bytes[0..w.used],doc) || doc.count != 4) return 92;
    foreach (i; 0 .. 4) if (!doc.items[i].equivalent(drawing[i])) return 93;
    e.undo();
    if (e.count || e.canUndo() || !e.canRedo() || e.dirty() || !e.symmetryOn()) return 94;
    e.redo();
    if (e.count != 4 || e.canRedo()) return 95;
    foreach (i; 0 .. 4) if (e.strokes[i] != drawing[i]) return 96;
    // The guide uses page coordinates at every zoom, including after panning.
    axis = MirrorAxis(true,370);
    v.zoomAt(v.midpoint(),2);
    v.pan(19,-38);
    if (!e.setSymmetry(true,axis) || !e.begin(v,v.screen(Point(610,340)))) return 97;
    e.move(v,v.screen(Point(835,490)));
    if (e.scene().length != 6 || e.scene()[5].a != Point(610,400) ||
        e.scene()[5].b != Point(835,250)) return 98;
    e.finish();
    if (e.count != 6 || e.strokes[4].coat == e.strokes[0].coat) return 99;
    e.undo();
    const seed = e.copySeed();
    if (!e.begin(v,v.screen(Point(710,410)))) return 100;
    e.move(v,v.screen(Point(610,765)));
    if (!e.pencilRejected() || !e.pencilFailure().length || e.scene().length != 4) return 101;
    e.finish();
    if (!e.canRedo() || e.count != 4 || e.copySeed() != seed) return 102;
    e.load(null);
    if (e.symmetryOn() || e.symmetryAxis() != MirrorAxis.init) return 103;
    return 0;
}

private int radial()
{
    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    e.load(null);
    if (!e.chooseBrush(2)) return 110;
    auto guide = PencilGuide(MirrorAxis.init,4,Point(650,450));
    if (e.setSymmetry(true,PencilGuide(MirrorAxis.init,1)) ||
        e.setSymmetry(true,PencilGuide(MirrorAxis.init,17)) ||
        e.setSymmetry(true,PencilGuide(MirrorAxis.init,6,Point(-1,500))) ||
        !e.setSymmetry(true,guide)) return 111;
    e.pen.profile = Profile.both;
    e.pen.paint.strokeOpacity = 45;
    if (!e.begin(v,Point(650,350),true,false,25) || e.setSymmetry(false,guide)) return 112;
    e.move(v,Point(650,200),false,false,80);
    if (e.scene().length != 4 || e.scene()[1].b != Point(900,450) ||
        e.scene()[2].b != Point(650,700) || e.scene()[3].b != Point(400,450)) return 113;
    e.cancel();
    if (e.count || e.canUndo() || e.dirty() || e.copySeed() != 1) return 114;
    if (!e.begin(v,Point(650,350),true,false,25)) return 115;
    e.move(v,Point(650,200),false,false,80);
    e.move(v,Point(825,200),false,false,30);
    if (e.scene().length != 8 || e.count || e.dirty()) return 116;
    foreach (i; 0 .. 8) drawing[i] = e.scene()[i];
    e.finish();
    if (e.count != 8 || e.copySeed() != 9 || !e.strokes[0].coat || !e.strokes[0].group[0]) return 117;
    foreach (i; 0 .. 8)
    {
        const s = &e.strokes[i];
        if (*s != drawing[i] || s.id != i+1 || s.coat != drawing[0].coat || s.group != drawing[0].group ||
            s.style.profile != (i%2 ? Profile.end : Profile.start) ||
            s.pressure != drawing[i%2].pressure || s.style.paint.strokeOpacity != 45) return 118;
        foreach (j; 0 .. 11)
        {
            const expected = guide.mapping(i/2).map(drawing[i%2].at(j/10.0));
            if (length(minus(expected,s.at(j/10.0))) > 1e-7) return 119;
        }
    }
    auto w = Writer(bytes[]);
    if (!serialize(w,e.scene()) || !parse(bytes[0..w.used],doc) || doc.count != 8) return 120;
    foreach (i; 0 .. 8) if (!doc.items[i].equivalent(drawing[i])) return 121;
    e.undo();
    if (e.count || e.dirty() || e.canUndo() || !e.canRedo()) return 122;
    const seed = e.copySeed();
    if (!e.begin(v,Point(650,450))) return 123;
    e.move(v,Point(1300,450));
    if (!e.pencilRejected() || !e.pencilFailure().length || e.scene().length) return 124;
    e.finish();
    if (e.count || e.copySeed() != seed || e.dirty() || !e.canRedo()) return 125;
    e.redo();
    if (e.count != 8 || e.symmetryGuide() != guide) return 126;
    foreach (i; 0 .. 8) if (e.strokes[i] != drawing[i]) return 127;

    // At a non-integer angle the last endpoint must stay on the same circle.
    e.load(null);
    e.use(Tool.pencil);
    guide = PencilGuide(MirrorAxis.init,7);
    v.zoomAt(v.midpoint(),2);
    v.pan(18,-35);
    if (!e.setSymmetry(true,guide) || !e.begin(v,v.screen(Point(800,500)))) return 128;
    e.move(v,v.screen(Point(800,325)));
    if (e.scene().length != 7 || e.scene()[1].b.x < 800 || e.scene()[6].b.x > 800) return 129;
    foreach (ref s; e.scene())
    {
        const distance = length(minus(s.b,Sheet.middle));
        if (s.a != Sheet.middle || distance < 174.999999 || distance > 175.000001) return 130;
    }
    e.cancel();
    // Exactly 128 pieces per sector fill the page. A 129th rejects all 16 sectors.
    v.actualSize();
    guide.sectors = 16;
    if (!e.setSymmetry(true,guide) || !e.begin(v,Point(650,450),true)) return 131;
    foreach (i; 1 .. maxCurves/16+1) e.move(v,Point(650+4*i,i%2 ? 550 : 450));
    if (e.scene().length != maxCurves) return 132;
    e.move(v,Point(650+4*(maxCurves/16+1),550));
    if (!e.pencilRejected() || e.scene().length) return 133;
    e.finish();
    if (e.count || e.dirty() || e.copySeed() != 1 || e.canUndo()) return 134;
    return 0;
}

private int kaleidoscope()
{
    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    e.load(null);
    if (!e.chooseBrush(2)) return 140;
    const center = Point(600,400);
    foreach (n; [0,2,3,5,15,17,18])
        if (e.setSymmetry(true,PencilGuide(MirrorAxis.init,n,center,true))) return 141;
    auto guide = PencilGuide(MirrorAxis.init,8,center,true);
    if (!e.setSymmetry(true,guide)) return 142;
    e.pen.profile = Profile.both;
    e.pen.paint.strokeOpacity = 50;
    if (!e.begin(v,Point(600,400),true,false,25)) return 143;
    e.move(v,Point(640,230),false,false,80);
    // Off-axis point and its reflection in the first diagonal, then quarter turns.
    static immutable Point[8] tips = [Point(640,230),Point(770,360),Point(770,440),Point(640,570),
                                     Point(560,570),Point(430,440),Point(430,360),Point(560,230)];
    if (e.scene().length != 8 || e.count || e.dirty()) return 144;
    foreach (i; 0 .. 8)
        if (e.scene()[i].a != center || e.scene()[i].b != tips[i]) return 145;
    // The turn exceeds 90 degrees so fitting preserves the corner as two pieces.
    e.move(v,Point(720,270),false,false,40);
    if (e.scene().length != 16) return 146;
    foreach (i; 0 .. 16) drawing[i] = e.scene()[i];
    e.finish();
    if (e.count != 16 || !e.strokes[0].coat || !e.strokes[0].group[0]) return 147;
    foreach (i; 0 .. 16)
    {
        const s = &e.strokes[i];
        if (*s != drawing[i] || s.id != i+1 || s.coat != drawing[0].coat || s.group != drawing[0].group ||
            s.style != drawing[i%2].style || s.pressure != drawing[i%2].pressure) return 148;
        // Test the handedness along both pieces independently of the mapping code.
        if (i%4 < 2) continue;
        foreach (j; 0 .. 11)
        {
            const t = j/10.0;
            const source = minus(drawing[i%2].at(t),center);
            Point expected = Point(-source.y,-source.x);
            foreach (k; 0 .. i/4) expected = Point(-expected.y,expected.x);
            if (length(minus(s.at(t),plus(center,expected))) > 1e-7) return 149;
        }
    }
    auto w = Writer(bytes[]);
    if (!serialize(w,e.scene()) || !parse(bytes[0..w.used],doc) || doc.count != 16) return 150;
    foreach (i; 0 .. 16) if (!doc.items[i].equivalent(drawing[i])) return 151;
    e.undo();
    if (e.count || e.canUndo() || !e.canRedo() || e.dirty()) return 152;
    e.redo();
    if (e.count != 16 || e.symmetryGuide() != guide) return 153;
    e.undo();
    // Two different mirror lines, each with no duplicate copies.
    foreach (tip; [Point(600,220),Point(730,270)])
    {
        if (!e.begin(v,center)) return 154;
        e.move(v,tip);
        if (e.scene().length != 4 || e.scene()[0].b != tip) return 155;
        foreach (i; 0 .. 4)
            foreach (j; 0 .. i)
                if (e.scene()[i].b == e.scene()[j].b) return 156;
        e.cancel();
    }
    // A stroke that leaves the mirror line recovers all reflected copies immediately.
    if (!e.begin(v,center,true)) return 157;
    e.move(v,Point(600,200));
    if (e.scene().length != 4) return 158;
    e.move(v,Point(680,200));
    if (e.scene().length != 16) return 159;
    e.cancel();
    // Some copies would leave this page, though the original fits.
    guide = PencilGuide(MirrorAxis.init,4,Point(80,400),true);
    if (!e.setSymmetry(true,guide) || !e.begin(v,guide.pivot)) return 160;
    const seed = e.copySeed();
    e.move(v,Point(200,350));
    if (!e.pencilRejected() || e.scene().length) return 161;
    e.finish();
    if (e.dirty() || e.count || !e.canRedo() || e.copySeed() != seed) return 162;
    // Test non-quarter turns and the page budget at every supported count.
    e.load(null);
    e.use(Tool.pencil);
    guide.pivot = Sheet.middle;
    for (int n = 4; n <= 16; n += 2)
    {
        guide.sectors = n;
        if (!e.setSymmetry(true,guide) || !e.begin(v,guide.pivot)) return 163;
        e.move(v,Point(814,300));
        if (e.scene().length != n) return 164;
        foreach (i; 0 .. n)
        {
            const p = minus(e.scene()[i].b,guide.pivot);
            const q = minus(e.scene()[(i+1)%n].b,guide.pivot);
            if (p.x*q.y <= p.y*q.x || dot(p,p) < 40195.999999 || dot(p,p) > 40196.000001) return 165;
        }
        e.cancel();
    }
    if (!e.begin(v,Point(650,450),true)) return 166;
    foreach (i; 1 .. maxCurves/16+1) e.move(v,Point(650+4*i,i%2 ? 550 : 450));
    if (e.scene().length != maxCurves) return 167;
    e.move(v,Point(650+4*(maxCurves/16+1),550));
    if (!e.pencilRejected() || e.scene().length) return 168;
    e.finish();
    if (e.count || e.dirty() || e.canUndo() || e.copySeed() != 1) return 169;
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
    if (!e.setSymmetry(true,MirrorAxis.init) || !e.begin(v,Point(100,80))) return 104;
    e.move(v,Point(250,80));
    if (!e.pencilRejected() || e.scene().length != maxCurves-1) return 105;
    e.finish();
    if (e.dirty() || e.count != maxCurves-1 || !e.canRedo()) return 106;
    // The very last slot is sufficient for a stroke on the guide.
    if (!e.begin(v,Point(800,100))) return 107;
    e.move(v,Point(800,600));
    e.finish();
    if (e.count != maxCurves || e.strokes[maxCurves-1].coat) return 108;
    return 0;
}

extern(C) void pencilTestEntry()
{
    auto code = gesture();
    if (!code) code = fitting();
    if (!code) code = coats();
    if (!code) code = stabilization();
    if (!code) code = symmetry();
    if (!code) code = radial();
    if (!code) code = kaleidoscope();
    if (!code) code = capacity();
    ExitProcess(code);
}
