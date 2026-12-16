// SPDX-License-Identifier: 0BSD
module gradient_tests;

import studio.curves;
import studio.editor;
import studio.palette;
import studio.view;
import studio.transform;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke[2] sample;

private int runTests()
{
    View v;
    v.resize(1600,1000,0,1.0);
    v.actualSize();
    auto g = Gradient(FillKind.linear,0x307799,Point(100,300),Point(200,300));
    if (!g.valid() || g.radius() != 100) return 1;
    g.end = g.start;
    if (g.valid()) return 2;
    g.end.x = double.nan;
    if (g.valid()) return 3;
    sample[0].id = 10;
    sample[0].loop.box(Point(100,100),Point(400,300),false);
    sample[0].defaultName();
    sample[0].style.paint.fillOpacity = 58;
    sample[1].id = 11;
    sample[1].span(Point(20,50),Point(400,50));
    sample[1].defaultName();
    e.load(sample[]);
    e.toggleGradient();
    if (e.canGradient() || e.editingGradient()) return 4;
    e.selectId(11);
    e.toggleGradient();
    if (e.dirty()) return 5;
    e.selectId(10);
    e.toggleGradient();
    auto s = &e.strokes[0];
    const first = s.gradient;
    if (!e.editingGradient() || first.kind != FillKind.linear || first.start != Point(250,100) ||
        first.end != Point(250,300) || s.style != sample[0].style || e.refining()) return 6;
    e.colorStop(0x0000ff);
    if (s.gradient.endColor != 0x0000ff || s.style != sample[0].style) return 7;
    if (!e.press(v,Point(250,100),false,false) || e.stopIndex() != 0) return 8;
    e.move(v,Point(80,125));
    if (s.gradient.start != Point(80,125) || s.loop != sample[0].loop) return 9;
    e.cancel();
    if (s.gradient.start != first.start || e.stopIndex() != 1) return 10;
    e.selectStop(0);
    e.colorStop(0xff0000);
    if (s.style.paint.fill != 0xff0000 || s.style.paint.fillOpacity != 58) return 11;
    e.swapStops();
    if (s.style.paint.fill != 0xff || s.gradient.endColor != 0xff0000 || e.pen != s.style) return 12;
    e.setGradient(FillKind.radial);
    if (s.gradient.start != Point(250,200) || s.gradient.radius() != 150) return 13;
    const radial = *s;
    if (!e.press(v,Point(150,160),false,false)) return 14;
    e.move(v,Point(130,180));
    e.move(v,Point(300,160));
    e.finish();
    if (s.gradient.start != Point(150,160) || s.gradient.end != Point(300,160)) return 15;
    e.undo();
    if (*s != radial) return 16;
    e.redo();
    if (s.gradient.start != Point(150,160)) return 17;
    e.setGradient(FillKind.radial,true);
    if (*s != radial) return 18;
    e.toggleGradient();
    if (e.editingGradient() || !e.refining()) return 19;
    if (!e.press(v,Point(200,200),false,false)) return 20;
    e.move(v,Point(207,205)); e.finish();
    if (s.gradient.start != Point(257,205) || s.gradient.end != Point(257,355)) return 21;
    e.undo();
    if (!e.duplicate() || e.strokes[1].gradient.start != Point(266,216)) return 22;
    e.undo();
    e.selectId(10);
    if (!e.transformObject(1,1,90) || s.gradient.start != Point(250,200) ||
        s.gradient.end != Point(100,200)) return 23;
    e.undo();
    if (!e.toggleMember(1) || e.canGradient() || !e.nudge(Point(12,10)) ||
        s.gradient.start != Point(262,210) || s.gradient.end != Point(262,360)) return 24;
    e.undo();
    e.selectId(10);
    if (!e.toggleState(0,true) || e.canGradient()) return 25;
    e.setGradient(FillKind.solid);
    if (!s.gradient.active()) return 26;
    e.undo();
    e.selectId(10);
    e.appearance(true,false);
    if (e.canGradient() || !s.gradient.active()) return 27;
    e.appearance(true,true);
    if (s.gradient != radial.gradient) return 28;
    e.setGradient(FillKind.solid);
    if (s.gradient != Gradient.init || s.style.paint.fill != 0xff) return 29;
    e.undo();
    e.toggleGradient();
    e.load(sample[]);
    if (e.editingGradient() || e.dirty()) return 30;
    if (!e.selectAll() || e.press(v,Point(90,310),true,true) || e.busy() ||
        e.selectionCount() != 2 || e.canUndo()) return 31;
    sample[0] = radial;
    sample[1] = radial;
    sample[1].id = 11;
    sample[1].gradient = Gradient(FillKind.linear,0x33aaff,Point(20,30),Point(400,60));
    sample[1].gradient.interior = 1;
    sample[1].gradient.middle[0] = ColorStop(39,0x27a599,54);
    const a = Point(-10.5,50), b = Point(430,360.5);
    v.zoomAt(v.midpoint(),2);
    v.center = Point(200,180);
    e.load(sample[]);
    if (!e.selectAll() || !e.press(v,v.screen(a),true,true) || e.part != Part.fillAxis) return 32;
    e.move(v,v.screen(b));
    foreach (i; 0 .. 2)
    {
        Stroke changed = sample[i];
        changed.gradient.start = a;
        changed.gradient.end = b;
        if (e.strokes[i] != changed) return 33;
    }
    e.cancel();
    if (e.busy() || e.dirty() || e.canUndo() || e.strokes[0..2] != sample[]) return 34;
    if (!e.press(v,v.screen(a),true,true)) return 35;
    e.move(v,v.screen(b));
    e.move(v,v.screen(Point(a.x+1,a.y)));
    e.finish();
    if (e.dirty() || e.canUndo() || e.strokes[0..2] != sample[]) return 36;
    if (!e.press(v,v.screen(a),true,true)) return 37;
    e.move(v,v.screen(b));
    e.move(v,v.screen(Point(100001,0)));
    if (e.strokes[0..2] != sample[]) return 38;
    e.move(v,v.screen(b));
    e.finish();
    if (!e.canUndo() || !e.dirty() || !e.multiple() || e.strokes[0].gradient.start != a ||
        e.strokes[1].gradient.end != b) return 39;
    e.undo();
    if (e.dirty() || e.canUndo() || !e.multiple() || e.strokes[0..2] != sample[]) return 40;
    e.redo();
    if (e.strokes[1].gradient.start != a || e.strokes[0].gradient.end != b) return 41;
    return 0;
}

extern(C) void gradientTestEntry()
{
    ExitProcess(runTests());
}
