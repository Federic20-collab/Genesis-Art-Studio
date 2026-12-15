// SPDX-License-Identifier: 0BSD
module eraser_tests;

import studio.curves;
import studio.document;
import studio.editor;
import studio.layers;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Document doc;
private __gshared Stroke[maxCurves] drawing;
private __gshared char[65536] bytes;
private __gshared View view;

private bool near(double a, double b) { return a > b-0.00001 && a < b+0.00001; }

private void line(int i)
{
    auto s = &drawing[i];
    *s = Stroke.init;
    s.id = i+1;
    s.defaultName();
    s.span(Point(100,300),Point(500,300));
    s.style.width = 10;
    s.style.profile = Profile.even;
}

private void begin(int n)
{
    e.load(drawing[0..n]);
    e.use(Tool.eraser);
    e.stepWidth(20-e.shownWidth());
}

private int gesture()
{
    view.resize(1600,1000,0,1);
    view.actualSize();
    line(0);
    begin(1);
    if (e.selected != -1 || e.shownWidth() != 20 || e.pen.width != 16 || e.dirty()) return 1;
    e.beginWidth();
    e.previewWidth(150);
    if (e.shownWidth() != 96) return 2;
    e.cancel();
    if (e.shownWidth() != 20 || e.canUndo() || e.begin(view,Point(-2,300))) return 3;
    if (!e.press(view,Point(300,300),false,false) || e.scene().length != 2 || e.count != 1 ||
        e.canUndo() || e.dirty() || !near(e.scene()[0].b.x,285) || !near(e.scene()[1].a.x,315)) return 4;
    e.cancel();
    if (e.scene().length != 1 || e.strokes[0] != drawing[0] || e.copySeed() != 2) return 5;
    e.begin(view,Point(200,100));
    e.move(view,Point(200,500));
    e.move(view,Point(400,500));
    e.move(view,Point(400,100));
    e.move(view,Point(400,500));
    if (e.scene().length != 3 || !near(e.scene()[1].a.x,215) || !near(e.scene()[1].b.x,385)) return 6;
    auto preview = e.scene()[1];
    e.finish();
    if (e.count != 3 || !e.dirty() || e.strokes[1] != preview || e.copySeed() != 4 ||
        e.strokes[0].id != 1 || e.strokes[1].id != 2 || e.strokes[2].id != 3 ||
        !validName(e.strokes[1].label()) || e.strokes[0].name != drawing[0].name) return 7;
    e.undo();
    if (e.count != 1 || e.strokes[0] != drawing[0] || e.canUndo() || e.dirty()) return 8;
    e.begin(view,Point(500,50));
    e.finish();
    if (e.dirty() || !e.canRedo()) return 9;
    e.redo();
    if (e.count != 3 || e.strokes[1] != preview) return 10;
    e.begin(view,Point(50,300));
    e.move(view,Point(550,300));
    if (e.scene().length || e.count != 3) return 11;
    e.finish();
    if (e.count) return 12;
    e.undo();
    if (e.count != 3 || e.strokes[1] != preview) return 13;
    return 0;
}

private int protectedInk()
{
    foreach (i; 0 .. 6) line(i);
    drawing[0].hidden = true;
    drawing[1].locked = true;
    drawing[2].loop.box(Point(100,100),Point(500,500),false);
    drawing[3].style.paint.strokeOpacity = 0;
    drawing[4].id = uint.max-1;
    drawing[4].setGroup("Wave"w);
    drawing[4].coat = 9;
    drawing[5].style.paint.strokeOpacity = 60;
    begin(6);
    view.resize(800,500,40,2);
    view.actualSize();
    e.begin(view,view.screen(Point(300,300)));
    e.finish();
    if (e.count != 8 || !near(e.strokes[4].b.x,285) || !near(e.strokes[5].a.x,315) ||
        e.strokes[5].group != drawing[4].group || e.strokes[5].coat != 9 ||
        e.strokes[7].style != drawing[5].style || e.strokes[6].id != 6) return 14;
    foreach (i; 0 .. 4) if (e.strokes[i] != drawing[i]) return 15;
    foreach (i; 0 .. e.count) if (!e.strokes[i].id || e.find(e.strokes[i].id) != i) return 16;
    e.undo();
    if (e.count != 6 || e.dirty()) return 17;
    foreach (i; 0 .. 6) if (e.strokes[i] != drawing[i]) return 18;
    e.stepLayerOpacity(-100);
    if (!e.begin(view,view.screen(Point(300,300)))) return 70;
    e.finish();
    if (e.count != 6 || e.strokes[4].layerOpacity || e.strokes[5].layerOpacity) return 71;
    e.undo();
    if (e.dirty() || e.strokes[4] != drawing[4] || e.strokes[5] != drawing[5]) return 72;
    return 0;
}

private int taper()
{
    line(0);
    auto s = &drawing[0];
    s.style.profile = Profile.both;
    s.style.width = 32;
    s.h1.y = 80;
    s.h2.y = 80;
    begin(1);
    e.begin(view,view.screen(s.at(0.5)));
    e.finish();
    if (e.count != 2 || !e.strokes[0].clippedTaper() || !e.strokes[1].clippedTaper() ||
        e.strokes[0].radius(1) < 14 || e.strokes[1].radius(0) < 14 ||
        e.strokes[0].radius(0) != 0 || e.strokes[1].radius(1) != 0) return 19;
    // The original x coordinate is linear in t. Check the restricted cubic in between its endpoints.
    foreach (i; 0 .. 2)
    {
        const p = e.strokes[i].at(0.33);
        if (!near(p.y,s.at((p.x-100)/400).y)) return 20;
    }
    const before = e.strokes[0];
    e.begin(view,view.screen(before.at(0.5)));
    e.finish();
    if (e.count != 3 || e.strokes[1].taperTo != before.taperTo ||
        e.strokes[0].taperTo >= e.strokes[1].taperFrom) return 21;
    auto w = Writer(bytes[]);
    if (!serialize(w,e.strokes[0..3]) || bytes[signature.length-1] != '8' ||
        !parse(bytes[0..w.used],doc) || doc.count != 3) return 22;
    foreach (i; 0 .. 3) if (!doc.items[i].equivalent(e.strokes[i])) return 23;
    e.use(Tool.edit);
    e.selected = 1;
    e.setProfile(Profile.both);
    if (e.strokes[1].clippedTaper()) return 24;
    e.undo();
    if (!e.strokes[1].clippedTaper()) return 25;
    e.closePath();
    if (!e.strokes[1].closed() || !e.strokes[1].validTaper()) return 26;
    return 0;
}

private int clippedInk()
{
    view.resize(1600,1000,0,1);
    view.actualSize();
    LayerStack stack;
    stack.count = 2;
    stack.rows[1] = Layer(2,layerName("Clipped"w));
    stack.rows[1].clipped = true;
    stack.rows[0].locked = true;
    line(0);
    drawing[0].loop.box(Point(180,240),Point(400,370),false);
    drawing[0].style.paint.solid = true;
    stack.bind(0,drawing[0]);
    line(1);
    stack.bind(1,drawing[1]);
    e.load(drawing[0..2],stack);
    e.use(Tool.eraser);
    e.stepWidth(20-e.shownWidth());
    e.begin(view,Point(460,300));
    e.finish();
    if (e.dirty() || e.count != 2 || e.pick(view,Point(460,300)) != -1) return 30;
    e.begin(view,Point(300,300));
    e.finish();
    if (!e.dirty() || e.count != 3 || e.strokes[0] != drawing[0] ||
        e.strokes[1].clipBase != 1 || e.strokes[2].clipBase != 1) return 31;
    e.undo();
    if (!e.changeLayer(LayerOp.visibility,1)) return 32;
    e.begin(view,Point(300,300));
    e.finish();
    if (e.count != 2 || e.strokes[1] != drawing[1]) return 33;
    return 0;
}

private int maskInk()
{
    LayerStack stack;
    stack.count = 2;
    stack.rows[1] = Layer(2,layerName("Mask"w));
    stack.rows[1].mask = Mask.hide;
    line(0);
    stack.bind(0,drawing[0]);
    line(1);
    drawing[1].span(Point(200,300),Point(400,300));
    stack.bind(1,drawing[1]);
    e.load(drawing[0..2],stack);
    e.use(Tool.eraser);
    e.stepWidth(20-e.shownWidth());
    e.begin(view,Point(300,300));
    e.finish();
    if (e.dirty() || e.count != 2 || !e.focusMask()) return 34;
    e.begin(view,Point(300,300));
    e.finish();
    if (!e.dirty() || e.count != 3 || e.strokes[0] != drawing[0] ||
        e.strokes[1].maskFor != 1 || e.strokes[2].maskFor != 1) return 35;
    e.undo();
    if (e.count != 2 || !e.focusMask()) return 36;
    e.begin(view,Point(140,300));
    e.finish();
    if (e.count != 3 || e.strokes[2] != drawing[1] || !e.layers.ordered(e.scene())) return 37;
    return 0;
}

private int capacity()
{
    foreach (i; 0 .. maxCurves)
    {
        line(i);
        if (i) drawing[i].locked = true;
    }
    begin(maxCurves);
    e.begin(view,view.screen(Point(300,300)));
    if (!e.eraseFailure().length || e.scene().length != maxCurves) return 27;
    e.finish();
    if (e.count != maxCurves || e.dirty() || e.canUndo() || e.strokes[0] != drawing[0]) return 28;
    e.begin(view,view.screen(Point(100,300)));
    e.finish();
    if (e.count != maxCurves || !near(e.strokes[0].a.x,115) || !e.dirty()) return 29;
    return 0;
}

extern(C) void eraserTestEntry()
{
    auto code = gesture();
    if (!code) code = protectedInk();
    if (!code) code = taper();
    if (!code) code = capacity();
    if (!code) code = clippedInk();
    if (!code) code = maskInk();
    ExitProcess(code);
}
