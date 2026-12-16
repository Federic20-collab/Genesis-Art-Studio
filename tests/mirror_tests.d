// SPDX-License-Identifier: 0BSD
module mirror_tests;

import studio.curves;
import studio.document;
import studio.editor;
import studio.mirror;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke[maxCurves] items;
private __gshared Document doc;
private __gshared char[32768] scratch;

private int runTests()
{
    MirrorAxis axis;
    if (axis.horizontal || axis.position != 800 || e.mirrorCopy(axis)) return 1;
    axis.center(true);
    if (axis.position != 500 || axis.extent() != 1000) return 2;
    axis.place(Point(20,501.6));
    if (axis.position != 502) return 3;
    axis.place(Point(800,-10));
    if (axis.position != 0) return 4;
    axis.center(false);
    axis.place(Point(3000,10));
    if (axis.position != 1600) return 5;
    axis.center(false);

    foreach (i; 0 .. maxCurves)
    {
        auto s = &items[i];
        s.id = i+1;
        s.span(Point(180,120),Point(390,40));
        s.h1 = Point(-50,90);
        s.h2 = Point(350,70);
        s.style.profile = Profile.start;
        s.defaultName();
    }
    auto shape = &items[2];
    shape.loop.box(Point(20,60),Point(200,190),true);
    shape.style.paint.solid = true;
    shape.style.paint.fillOpacity = 72;
    shape.gradient = Gradient(FillKind.radial,0x345678,Point(42,53),Point(180,120));
    shape.gradient.interior = 1;
    shape.gradient.middle[0] = ColorStop(39,0x1199cc,41);
    items[0].setGroup("Eye"w);
    shape.setGroup("Eye"w);
    items[1].setGroup("Eye #5"w);
    items[1].locked = true;
    items[3].hidden = true;
    e.load(items[0..4]);
    if (!e.selectAll() || e.selectionCount() != 2 || !e.selectedAt(2)) return 6;
    if (!e.mirrorCopy(axis,true) || e.dirty() || e.canUndo() || e.count != 4 ||
        e.copySeed() != 5 || e.mirrorPreview().length != 6) return 7;
    const trial = e.mirrorPreview()[3];
    if (trial.id != 6 || trial.a != Point(1420,120) || trial.h1 != Point(1650,90) ||
        trial.h2 != Point(1250,70) || trial.b != Point(1210,40) || trial.style != items[0].style) return 8;
    axis.position = 100;
    if (e.mirrorCopy(axis,true) || e.mirrorCopy(axis) || e.count != 4 ||
        e.canUndo() || e.dirty() || e.copySeed() != 5) return 9;
    axis.center(false);
    if (!e.mirrorCopy(axis) || e.count != 6 || e.selected != 4 ||
        !e.selectedAt(3) || e.selectionCount() != 2 || e.strokes[3] != trial ||
        e.strokes[5] != items[3] || e.strokes[4].id != 7) return 10;
    foreach (i; 0 .. 3) if (items[i] != e.strokes[i]) return 11;
    const copy = e.strokes[4];
    if (copy.group != trial.group || copy.group == shape.group || copy.group == items[1].group ||
        !validName(copy.groupName()) || copy.gradient.start != Point(1558,53) ||
        copy.gradient.end != Point(1420,120) || copy.gradient.middle != shape.gradient.middle ||
        copy.style != shape.style || copy.gradient.interior != 1) return 12;
    foreach (i; 0 .. shape.loop.count)
    {
        const a = shape.loop.nodes[i], b = copy.loop.nodes[i];
        if (b.anchor != Point(1600-a.anchor.x,a.anchor.y) ||
            b.incoming != Point(1600-a.incoming.x,a.incoming.y) ||
            b.outgoing != Point(1600-a.outgoing.x,a.outgoing.y)) return 13;
    }
    auto w = Writer(scratch[]);
    if (!serialize(w,e.strokes[0..e.count]) || !parse(scratch[0..w.used],doc) || doc.count != 6 ||
        !doc.items[4].equivalent(copy) || !doc.items[3].equivalent(trial)) return 14;
    e.undo();
    if (e.count != 4 || e.dirty() || e.selected != 2 || !e.selectedAt(0) || e.canUndo()) return 15;
    if (!e.mirrorCopy(axis,true) || !e.canRedo()) return 16;
    e.redo();
    if (e.count != 6 || e.strokes[4] != copy || e.selected != 4 || !e.selectedAt(3)) return 17;
    e.undo();
    e.selected = 1;
    if (e.mirrorCopy(axis)) return 18;
    e.selected = 3;
    if (e.mirrorCopy(axis)) return 19;
    e.selected = 0;
    axis = MirrorAxis(true,320);
    if (!e.mirrorCopy(axis) || e.strokes[1].a != Point(180,520) || e.strokes[1].h2 != Point(350,570)) return 20;
    e.undo();
    if (e.selected != 0 || e.dirty()) return 21;

    // The first handle extends left of the sheet, but the path fits in Front.
    FigureGuides g = FigureGuides(4);
    e.load(items[0..4]);
    if (!e.selectAll() || e.copyToColumn(g,0) || e.copyToColumn(g,4) ||
        e.canUndo() || e.copySeed() != 5 || !e.copyToColumn(g,2)) return 25;
    if (e.count != 6 || e.selected != 4 || !e.selectedAt(3) || e.selectionCount() != 2 ||
        e.strokes[0..3] != items[0..3] || e.strokes[5] != items[3] ||
        e.strokes[3].id != 6 || e.strokes[4].id != 7 || e.strokes[3].a != Point(980,120) ||
        e.strokes[3].h1 != Point(750,90) || e.strokes[3].b != Point(1190,40) ||
        e.strokes[3].group != e.strokes[4].group || e.strokes[3].group == items[0].group ||
        e.strokes[4].gradient.start != Point(842,53) || e.strokes[4].gradient.end != Point(980,120) ||
        e.strokes[4].gradient.middle != shape.gradient.middle || e.strokes[3].style != items[0].style) return 26;
    auto saved = Writer(scratch[]);
    if (!serialize(saved,e.strokes[0..e.count]) || !parse(scratch[0..saved.used],doc) ||
        doc.count != 6 || !doc.items[4].equivalent(e.strokes[4])) return 27;
    e.undo();
    if (e.count != 4 || e.dirty() || e.canUndo() || e.strokes[0..4] != items[0..4] ||
        !e.selectedAt(0) || e.selected != 2) return 28;
    e.redo();
    if (!e.selectedAt(3) || e.selected != 4 || !e.copyToColumn(g,0) || e.count != 8 ||
        e.strokes[5].a != items[0].a || e.strokes[6].gradient != items[2].gradient) return 29;

    import studio.layers : LayerOp;
    e.load(items[0..3]);
    if (!e.changeLayer(LayerOp.add,2,"Upper"w) || !e.selectId(3) ||
        !e.changeLayer(LayerOp.assign,2) || !e.selectAll() || !e.copyToColumn(g,1)) return 30;
    if (e.count != 5 || !e.layers.ordered(e.strokes[0..5]) || e.strokes[2].layer != 1 ||
        e.strokes[4].layer != 2 || !e.selectedAt(2) || !e.selectedAt(4) || e.selected != 4) return 31;
    e.undo();
    if (e.count != 3 || !e.selectedAt(0) || e.selected != 2 || e.strokes[2].layer != 2) return 32;

    items[1].locked = items[3].hidden = false;
    items[0].id = uint.max-1;
    items[1].id = 1;
    items[0].name[0..44] = 'a';
    items[0].name[44] = 0xd83c;
    items[0].name[45] = 0xdf19;
    items[0].name[46..$] = 0;
    axis.center(false);
    e.load(items[0..maxCurves/2]);
    e.selectAll();
    if (!e.mirrorCopy(axis) || e.count != maxCurves || e.selectionCount() != maxCurves/2 ||
        !validName(e.strokes[maxCurves/2].label()) || e.mirrorCopy(axis)) return 22;
    foreach (i; 0 .. e.count)
        if (!e.strokes[i].id || e.strokes[i].id == uint.max || e.find(e.strokes[i].id) != i) return 23;
    e.undo();
    e.load(items[0..maxCurves/2+1]);
    e.selectAll();
    if (e.mirrorCopy(axis) || e.copyToColumn(g,1) || e.dirty() || e.count != maxCurves/2+1 || e.canUndo()) return 24;
    return 0;
}

private int repeats()
{
    foreach (i; 0 .. 2)
    {
        auto s = &items[i];
        *s = Stroke.init;
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.span(Point(100,50+i*10),Point(200,50+i*10));
        s.coat = 1;
        s.group[0] = 'A';
    }
    e.load(items[0..2]);
    if (!e.selectAll()) return 33;
    const seed = e.copySeed();
    if (e.repeatSelection(RepeatPlan(5,Point(400,0))) || e.count != 2 || e.dirty() ||
        seed != e.copySeed() || e.canUndo()) return 34;
    if (!e.repeatSelection(RepeatPlan(3,Point(120,0))) || e.count != 6 || e.selectionCount() != 4 ||
        e.strokes[5].a != Point(340,60) || e.strokes[2].group == e.strokes[0].group ||
        e.strokes[2].group != e.strokes[3].group || e.strokes[2].group == e.strokes[4].group ||
        e.strokes[2].coat == 1 || e.strokes[2].coat != e.strokes[3].coat ||
        e.strokes[2].coat == e.strokes[4].coat) return 35;
    foreach (i; 0 .. e.count) if (e.find(e.strokes[i].id) != i) return 36;
    e.undo();
    if (e.count != 2 || e.dirty() || e.scene() != items[0..2]) return 37;
    e.redo();
    if (e.count != 6 || e.selectionCount() != 4) return 38;
    e.load(items[0..1]);
    if (!e.selectAll() || e.repeatSelection(RepeatPlan(5,Point(10,10),2)) ||
        e.repeatSelection(RepeatPlan(6,Point(10,0),2)) || e.dirty()) return 39;
    if (!e.repeatSelection(RepeatPlan(1024,Point(40,25),32)) ||
        e.count != 1024 || e.selectionCount() != 1023) return 40;
    foreach (i; 0 .. e.count)
        if (e.strokes[i].a != Point(100+40*(i%32),50+25*(i/32)) ||
            e.find(e.strokes[i].id) != i) return 41;
    e.undo();
    if (e.count != 1 || e.dirty() || e.canUndo()) return 42;
    items[0] = Stroke.init;
    items[0].id = 41;
    items[0].defaultName();
    items[0].loop.box(Point(190,90),Point(210,110),false);
    items[0].gradient = Gradient(FillKind.linear,0xaabbcc,Point(190,100),Point(210,100));
    e.load(items[0..1]);
    if (!e.selectId(41) || e.repeatSelection(RepeatPlan(4,Point.init,0,true,Point(20,20))) ||
        e.count != 1 || e.dirty()) return 43;
    if (!e.repeatSelection(RepeatPlan(4,Point.init,0,true,Point(200,200))) || e.count != 4 ||
        e.strokes[1].gradient.start != Point(300,190) || e.strokes[1].gradient.end != Point(300,210) ||
        e.strokes[2].loop.nodes[0].anchor != Point(210,310) ||
        e.strokes[3].gradient.start != Point(100,210)) return 44;
    e.undo();
    if (e.scene() != items[0..1] || e.dirty() || e.canUndo()) return 45;
    return 0;
}

extern(C) void mirrorTestEntry()
{
    const code = runTests();
    ExitProcess(code ? code : repeats());
}
