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

    items[1].locked = items[3].hidden = false;
    items[0].id = uint.max-1;
    items[1].id = 1;
    items[0].name[0..44] = 'a';
    items[0].name[44] = 0xd83c;
    items[0].name[45] = 0xdf19;
    items[0].name[46..$] = 0;
    axis.center(false);
    e.load(items[0..256]);
    e.selectAll();
    if (!e.mirrorCopy(axis) || e.count != 512 || e.selectionCount() != 256 ||
        !validName(e.strokes[256].label()) || e.mirrorCopy(axis)) return 22;
    foreach (i; 0 .. e.count)
        if (!e.strokes[i].id || e.strokes[i].id == uint.max || e.find(e.strokes[i].id) != i) return 23;
    e.undo();
    e.load(items[0..257]);
    e.selectAll();
    if (e.mirrorCopy(axis) || e.dirty() || e.count != 257 || e.canUndo()) return 24;
    return 0;
}

extern(C) void mirrorTestEntry()
{
    ExitProcess(runTests());
}
