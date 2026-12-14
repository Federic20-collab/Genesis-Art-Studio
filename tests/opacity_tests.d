// SPDX-License-Identifier: CC0-1.0
module opacity_tests;

import studio.curves;
import studio.editor;
import studio.palette;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke[2] sample;

private int runTests()
{
    auto p = Paint.init;
    if (p.translucent() || p.setOpacity(Channel.fill,-1) || p.setOpacity(Channel.stroke,101)) return 1;
    if (!p.setOpacity(Channel.stroke,0) || !p.setOpacity(Channel.fill,40) || !p.translucent() ||
        p.opacity(Channel.fill) != 40 || p.opacity(Channel.stroke) || !p.outline || !p.solid) return 2;
    p.hide(Channel.stroke);
    p.set(Channel.stroke,0x3377aa);
    if (!p.outline || p.stroke != 0x3377aa || p.strokeOpacity != 0 || p.fillOpacity != 40) return 3;

    View v;
    v.resize(1600,1000,0,1.0);
    v.actualSize();
    sample[0].id = 1;
    sample[0].span(Point(40,200),Point(550,200));
    sample[0].defaultName();
    sample[1].id = 2;
    sample[1].loop.box(Point(100,100),Point(400,300),false);
    sample[1].defaultName();
    e.load(sample[]);
    e.selectId(2);
    if (!e.canAdjust(Channel.fill) || !e.canAdjust(Channel.stroke)) return 4;
    e.beginOpacity(Channel.fill);
    foreach (i; 0 .. 75) e.previewOpacity(100-i);
    if (!e.busy() || e.style().paint.fillOpacity != 26 || e.canUndo()) return 5;
    e.cancel();
    if (e.busy() || e.style().paint.translucent() || e.pen.paint.translucent() || e.dirty()) return 6;
    e.beginOpacity(Channel.fill);
    e.previewOpacity(66);
    e.previewOpacity(41);
    e.finish();
    if (!e.canUndo() || !e.dirty() || e.strokes[1].style.paint.fillOpacity != 41 ||
        e.strokes[1].style.paint.strokeOpacity != 100) return 7;
    e.undo();
    if (e.dirty() || e.canUndo() || e.strokes[1] != sample[1]) return 8;
    e.redo();
    if (e.style().paint.fillOpacity != 41 || e.pen.paint.fillOpacity != 41) return 9;
    if (e.pick(v,Point(250,200)) != 1) return 10;
    e.stepOpacity(Channel.fill,-100);
    if (e.pick(v,Point(250,200)) != 0 || e.pick(v,Point(100,150)) != 1) return 11;
    e.stepOpacity(Channel.stroke,-110);
    if (e.pick(v,Point(100,150)) != -1 || e.style().paint.strokeOpacity) return 12;
    e.stepOpacity(Channel.stroke,110);
    e.paint(Channel.fill,0,true);
    if (e.canAdjust(Channel.fill)) return 13;
    e.stepOpacity(Channel.fill,10);
    e.paint(Channel.fill,0xff8844);
    if (e.style().paint.fillOpacity || !e.canAdjust(Channel.fill)) return 14;
    e.stepOpacity(Channel.fill,75);
    if (e.style().paint.fillOpacity != 75 || e.style().paint.fill != 0xff8844) return 15;
    if (!e.toggleState(1,true)) return 16;
    e.stepOpacity(Channel.fill,-5);
    if (e.style().paint.fillOpacity != 75 || e.busy()) return 17;
    e.undo();
    e.selectId(1);
    if (e.canAdjust(Channel.fill)) return 18;
    e.stepOpacity(Channel.stroke,-100);
    if (e.pick(v,Point(70,200)) >= 0) return 19;
    e.toggleMember(1);
    if (e.canAdjust(Channel.stroke)) return 20;

    e.load(null);
    e.use(Tool.ellipse);
    e.stepOpacity(Channel.fill,-65);
    if (e.dirty() || e.canUndo() || !e.begin(v,Point(100,100))) return 21;
    e.move(v,Point(500,500));
    e.finish();
    if (e.strokes[0].style.paint.fillOpacity != 35 || !e.duplicate() ||
        e.strokes[1].style.paint.fillOpacity != 35) return 22;
    return 0;
}

extern(C) void opacityTestEntry()
{
    ExitProcess(runTests());
}
