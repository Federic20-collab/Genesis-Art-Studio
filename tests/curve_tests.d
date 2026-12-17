// SPDX-License-Identifier: 0BSD
module curve_tests;

import studio.curves;
import studio.editor;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Samples samples;

private bool near(Point a, Point b) { return length(minus(a,b)) < 1e-7; }

private int test()
{
    View view;
    view.resize(1200,700,110,1.25);
    const a = Point(200,300), b = Point(1100,300);
    const p = view.screen(a), q = view.screen(b);
    if (!e.begin(view,p)) return 1;
    e.move(view,q);
    e.finish();
    if (e.count != 1 || e.selected != 0 || !e.canUndo()) return 2;
    const base = e.strokes[0];
    if (!near(base.at(0),a) || !near(base.at(1),b) ||
        !near(base.at(0.5),Point(650,300))) return 3;
    if (base.style.radius(0) != 0 || base.style.radius(1) != 0 || base.style.radius(0.5) != 8) return 4;
    if (e.pick(view,view.screen(Point(650,300))) != 0 ||
        e.pick(view,view.screen(Point(650,520))) != -1) return 5;

    if (!e.begin(view,view.screen(base.h1)) || e.part != Part.first) return 6;
    e.move(view,view.screen(Point(500,100)));
    e.finish();
    const bent = e.strokes[0];
    if (!near(bent.at(0.5),Point(650,225)) || bent.h2 != base.h2 || bent.a != base.a) return 7;
    e.undo();
    if (e.strokes[0] != base) return 8;
    e.redo();
    if (e.strokes[0] != bent) return 9;

    view.wheel(p,360);
    view.pan(59,-27);
    if (e.strokes[0] != bent || e.pick(view,view.screen(bent.at(0.75))) != 0) return 10;
    if (!e.begin(view,view.screen(a)) || e.part != Part.start) return 11;
    e.move(view,view.screen(Point(240,360)));
    if (!near(e.strokes[0].h1,Point(540,160)) || e.strokes[0].h2 != bent.h2) return 12;
    e.cancel();
    if (e.strokes[0] != bent) return 13;
    e.beginWidth();
    foreach (n; 1 .. 77) e.previewWidth(n);
    e.finish();
    if (e.style().width != 76) return 14;
    e.undo();
    if (e.style().width != 16 || e.pen != e.style()) return 15;
    e.setProfile(Profile.end);
    if (e.canRedo() || e.style().radius(1) != 0 || e.style().radius(0) != 8) return 16;
    e.setProfile(Profile.start);
    if (e.style().radius(0) != 0 || e.style().radius(1) != 8) return 17;
    e.stepWidth(1000);
    if (e.style().width != maxWidth) return 18;
    e.undo();
    e.setProfile(Profile.even);
    if (e.style().radius(0) != e.style().radius(1)) return 19;
    const first = e.strokes[0];

    view.fit();
    e.begin(view,view.screen(Point(100,700)));
    e.move(view,view.screen(Point(1200,700)));
    e.finish();
    if (e.count != 2 || e.strokes[0] != first || e.strokes[1].id == first.id) return 20;
    const second = e.strokes[1];
    if (!e.begin(view,view.screen(first.at(0.5))) || e.part != Part.body) return 21;
    e.move(view,view.screen(plus(first.at(0.5),Point(80,40))));
    e.finish();
    if (!near(e.strokes[0].b,plus(first.b,Point(80,40))) || e.strokes[1] != second) return 22;
    e.erase();
    if (e.count != 1 || e.strokes[0] != second) return 23;
    e.undo();
    if (e.count != 2 || e.strokes[1] != second) return 24;
    e.undo();
    if (e.strokes[0] != first) return 25;
    e.begin(view,view.screen(Point(820,880)));
    e.finish();
    if (e.count != 2 || e.selected >= 0) return 26;
    e.tool = Tool.edit;
    if (e.begin(view,view.screen(Point(800,800)))) return 27;
    e.tool = Tool.curve;

    Stroke zero;
    if (samples.sample(zero,32)) return 28;
    foreach (zoom; [View.minZoom, 1.0, View.maxZoom])
    {
        const n = bent.divisions(zoom);
        if (!samples.sample(bent,n) || !near(samples.edge(0,1,bent.style),bent.a) ||
            !near(samples.edge(n,-1,bent.style),bent.b)) return 29;
        foreach (i; 0 .. n+1)
            if (!(length(samples.normal(i)) > 0.999)) return 30;
    }
    // Changing styles and then undoing must also restore the next stroke's pen.
    e.selected = 0;
    e.setProfile(Profile.both);
    e.undo();
    if (e.pen.profile != Profile.even || e.strokes[0] != first) return 31;
    e.beginWidth();
    e.previewWidth(80);
    e.cancel();
    if (e.pen != first.style || e.strokes[0] != first) return 32;

    // Fill the document with independent segments, then roll the history window.
    view.zoomAt(view.midpoint(),View.maxZoom);
    e.selected = -1;
    e.stepWidth(-1000);
    foreach (i; 2 .. maxCurves)
    {
        // Keep all 52 rows inside the bottom strip of the 1,000-pixel page.
        const start = Point(20 + (i % 40)*39,800 + (i/40)*3);
        if (!e.begin(view,view.screen(start)) || e.part != Part.draw) return 33;
        e.move(view,view.screen(plus(start, Point(29,0))));
        e.finish();
        if (e.count != i+1) return 34;
    }
    if (e.begin(view,view.screen(Point(800,600))) || !e.full || e.count != maxCurves) return 35;
    foreach (i; 0 .. Editor.historyLimit) e.undo();
    if (e.canUndo() || e.count != maxCurves-Editor.historyLimit) return 36;
    foreach (i; 0 .. Editor.historyLimit) e.redo();
    if (e.canRedo() || e.count != maxCurves || e.strokes[0] != first || e.strokes[1] != second) return 37;
    return 0;
}

private int angleChecks()
{
    import studio.transform : Mapping, angleEndpoint;
    View v;
    v.resize(1200,700,110,1.5);
    v.zoomAt(v.midpoint(),2);
    const a = Point(800,500);
    foreach (i; 0 .. 24)
    {
        Mapping direction;
        direction.angle(i*15);
        const unit = Point(direction.cosine,direction.sine);
        const target = plus(plus(a,times(unit,140)),Point(-5*unit.y,5*unit.x));
        if (!near(angleEndpoint(a,target,v.page),plus(a,times(unit,140)))) return 38;
    }
    const edge = Page(733,509);
    if (!near(angleEndpoint(Point(700,300),Point(820,419),edge),Point(733,333)) ||
        !near(angleEndpoint(Point(12,9),Point(-60,-62),edge),Point(3,0)) ||
        angleEndpoint(Point(0,0),Point(-80,2),edge) != Point(0,0) ||
        angleEndpoint(a,a,v.page) != a) return 39;
    e.load(null);
    const p = v.screen(a), q = v.screen(Point(905,510));
    if (!e.press(v,p,false,false)) return 40;
    e.move(v,q,true);
    if (!near(e.strokes[0].b,Point(905,500))) return 41;
    e.move(v,q,false);
    if (!near(e.strokes[0].b,Point(905,510))) return 42;
    e.move(v,q,true);
    e.finish();
    if (e.count != 1 || !near(e.strokes[0].at(0.5),Point(852.5,500))) return 43;
    const saved = e.strokes[0];
    e.undo();
    if (e.count || e.dirty()) return 44;
    e.redo();
    if (e.count != 1 || e.strokes[0] != saved || !e.begin(v,p,true,true)) return 45;
    e.move(v,q,true);
    e.cancel();
    if (e.count != 1 || e.strokes[0] != saved) return 46;
    return 0;
}

extern(C) void curveTestEntry()
{
    const code = test();
    ExitProcess(code ? code : angleChecks());
}
