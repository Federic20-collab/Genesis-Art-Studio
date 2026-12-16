// SPDX-License-Identifier: 0BSD
module node_tests;

import studio.nodes;
import studio.contour;
import studio.curves;
import studio.editor;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke sample;

private bool same(Point a, Point b, double limit = 1e-8)
{
    return length(minus(a,b)) <= limit;
}

private int split()
{
    Contour original;
    original.box(Point(20,50),Point(1250,930),true);
    foreach (i; 0 .. 4) foreach (step; 1 .. 100)
    {
        auto path = original;
        const t = step/100.0;
        const p = original.at(i,t);
        const hit = locate(path,p,1);
        if (hit.index != i || hit.vertex || !same(original.at(i,hit.t),p)) return 1;
        if (!refine(path,NodeOp.split,i,t) || path.count != 5 || !same(path.nodes[i+1].anchor,p)) return 2;
        foreach (j; 0 .. 101)
        {
            const u = j/100.0;
            if (!same(original.at(i,u*t),path.at(i,u)) ||
                !same(original.at(i,t+(1-t)*u),path.at(i+1,u))) return 3;
        }
        if (!refine(path,NodeOp.remove,i+1) || path.count != 4) return 4;
        foreach (j; 0 .. 4)
        {
            if (path.nodes[j].anchor != original.nodes[j].anchor ||
                !same(path.nodes[j].incoming,original.nodes[j].incoming) ||
                !same(path.nodes[j].outgoing,original.nodes[j].outgoing)) return 5;
        }
    }
    auto path = original;
    foreach (t; [0.0,1.0,-0.5,2.0,double.nan])
        if (refine(path,NodeOp.split,0,t) || path != original) return 6;
    if (refine(path,NodeOp.remove,-1) || refine(path,NodeOp.corner,4) || path != original) return 7;
    while (path.count < maxNodes)
        if (!refine(path,NodeOp.split,path.count-1,0.5)) return 8;
    const full = path;
    if (refine(path,NodeOp.split,0,0.5) || full != path) return 9;
    path.closeCurve(Point(5,2),Point(-30,20),Point(-60,30),Point(10,50));
    if (refine(path,NodeOp.split,0,0.5) || refine(path,NodeOp.remove,1) || path.count != 2) return 10;
    return 0;
}

private int nearby()
{
    Contour path;
    path.box(Point(100,300),Point(500,700),false);
    auto hit = locate(path,Point(108,300),9);
    if (!hit.vertex || hit.index != 0 || hit.t != 0) return 11;
    hit = locate(path,Point(107,550),9);
    if (hit.vertex || hit.index != 3 || !same(path.at(3,hit.t),Point(100,550))) return 12;
    if (locate(path,Point(120,500),9).index != -1) return 13;
    if (locate(path,Point(40,70),9).index != -1) return 14;
    if (!refine(path,NodeOp.smooth,1)) return 15;
    auto n = &path.nodes[1];
    if (!same(plus(n.incoming,n.outgoing),times(n.anchor,2)) || n.outgoing.y <= 300) return 16;
    if (!refine(path,NodeOp.corner,1) || !same(n.incoming,Point(500-400.0/3,300)) ||
        !same(n.outgoing,Point(500,300+400.0/3))) return 17;
    n.outgoing = Point(560,380);
    couple(*n,true,false);
    if (!same(n.incoming,Point(420,300-320.0/3))) return 18;
    couple(*n,true,true);
    if (!same(n.incoming,Point(440,220))) return 19;
    if (!refine(path,NodeOp.straighten,1) || !same(path.at(1,0.62),Point(500,548))) return 20;
    // Compare the closest root on curves with reversals, crossings and cusps
    // against a dense sampling oracle, including the straight return edge.
    uint seed = 49;
    foreach (test; 0 .. 300)
    {
        Point[5] points;
        foreach (ref p; points)
        {
            seed = seed*1664525+1013904223;
            p.x = seed%1400;
            seed = seed*1664525+1013904223;
            p.y = seed%900;
        }
        if (test%7 == 0) points[1] = points[2];
        if (test%9 == 0) points[3] = points[0];
        path.closeCurve(points[0],points[1],points[2],points[3]);
        const target = points[4];
        double best = double.max;
        foreach (i; 0 .. 2) foreach (j; 0 .. 4097)
        {
            const d = length(minus(target,path.at(i,j/4096.0)));
            if (d < best) best = d;
        }
        const found = locate(path,target,best+1e-5);
        if (found.index < 0 || length(minus(target,path.at(found.index,found.t))) > best+1e-5) return 21;
    }
    return 0;
}

private int editing()
{
    sample.id = 1;
    sample.defaultName();
    sample.loop.box(Point(200,100),Point(800,650),false);
    e.load((&sample)[0..1]);
    e.selectId(1);
    View v;
    v.resize(980,670,90,1.5);
    v.center = Point(500,375);
    v.zoom = 1.25;
    const p = v.screen(Point(803,320));
    const hit = e.targetNode(v,p);
    if (hit.index != 1 || hit.vertex || !e.editNode(hit,NodeOp.split)) return 22;
    const changed = e.strokes[0];
    if (changed.id != 1 || !same(changed.loop.nodes[2].anchor,Point(800,320))) return 23;
    e.undo();
    if (e.dirty() || e.strokes[0] != sample) return 24;
    e.redo();
    if (!e.dirty() || changed != e.strokes[0]) return 25;
    e.undo();
    const vertex = e.targetNode(v,v.screen(Point(200,100)));
    if (!vertex.vertex || !e.editNode(vertex,NodeOp.split) ||
        !same(e.strokes[0].loop.nodes[1].anchor,Point(500,100))) return 26;
    e.undo();
    const initial = sample.loop.nodes[0];
    if (!e.begin(v,v.screen(initial.outgoing),false,true) || e.part != Part.outgoing) return 27;
    e.move(v,v.screen(Point(500,200)),true,true);
    if (!same(e.strokes[0].loop.nodes[0].incoming,Point(-100,0)) || e.editNode(hit,NodeOp.remove)) return 28;
    e.move(v,v.screen(Point(500,200)),false,false);
    if (!same(e.strokes[0].loop.nodes[0].incoming,initial.incoming)) return 29;
    e.cancel();
    if (e.strokes[0] != sample || e.dirty()) return 30;
    foreach (lock; [true,false])
    {
        if (!e.toggleState(0,lock) || e.editNode(hit,NodeOp.split) || e.targetNode(v,p).index >= 0) return 31;
        e.undo();
    }
    e.use(Tool.transformBox);
    if (e.editNode(hit,NodeOp.split)) return 32;
    return 0;
}

private int endpointChecks()
{
    import studio.transform : AlignResult;
    sample = Stroke.init;
    sample.id = 1;
    sample.defaultName();
    sample.span(Point(180.125,220),Point(820,250));
    e.load((&sample)[0..1]);
    e.selectId(1);
    e.use(Tool.edit);
    View v;
    v.resize(980,670,90,1.5);
    v.center = Point(500,250);
    v.zoom = 1;
    foreach (i; 0 .. 2)
    {
        const original = i == 0 ? sample.a : sample.b;
        const hit = e.targetPoint(v,v.screen(original));
        Point start;
        if (!hit.vertex || hit.index != i || e.targetNode(v,v.screen(original)).index >= 0 ||
            e.beginPointPreview(2,start) || !e.beginPointPreview(i,start) ||
            start != original || !e.busy() || e.beginSizePreview()) return 40;
        if (e.previewPoint(start) != AlignResult.unchanged ||
            e.previewPoint(Point(270,150)) != AlignResult.moved ||
            e.previewPoint(Point(99,-1)) != AlignResult.outside ||
            e.scene()[0] != sample || e.dirty() || e.canUndo()) return 41;
        const target = Point(original.x,original.y-30);
        auto expected = sample;
        if (i == 0) { expected.a = target; expected.h1.y -= 30; }
        else { expected.b = target; expected.h2.y -= 30; }
        if (e.previewPoint(target) != AlignResult.moved || e.scene()[0] != expected ||
            e.strokes[0] != sample || e.finishPointPreview(false) ||
            e.scene()[0] != sample || e.dirty() || e.busy()) return 42;
        if (!e.beginPointPreview(i,start) || e.previewPoint(target) != AlignResult.moved ||
            !e.finishPointPreview(true) || e.scene()[0] != expected || !e.dirty()) return 43;
        e.undo();
        if (e.scene()[0] != sample || e.dirty() || e.canUndo()) return 44;
        e.redo();
        if (e.scene()[0] != expected || !e.dirty()) return 45;
        e.undo();
    }
    Point start;
    e.strokes[0].locked = true;
    if (e.beginPointPreview(0,start) || e.targetPoint(v,v.screen(sample.a)).index >= 0) return 46;
    e.strokes[0] = sample;
    e.use(Tool.transformBox);
    if (e.beginPointPreview(1,start)) return 47;
    sample.h1.x = 1e8;
    auto bad = sample;
    if (positionAnchor(bad,0,Point(181,220),Page.init) || bad != sample) return 48;
    sample.loop.box(Point(100,100),Point(170,170),true);
    sample.loop.nodes[2].incoming.y = -1e8;
    bad = sample;
    if (positionAnchor(bad,2,Point(170,169),Page.init) || bad != sample) return 49;
    return 0;
}

private int bendChecks()
{
    import studio.transform : AlignResult;
    alias K = PointKind;
    alias L = HandleLink;
    sample = Stroke.init;
    sample.id = 1;
    sample.defaultName();
    sample.span(Point(180,220),Point(820,250));
    e.load((&sample)[0..1]);
    e.selectId(1);
    e.use(Tool.edit);
    View v;
    v.resize(980,670,90,1.5);
    v.center = Point(500,250);
    v.zoom = 1;
    Point start;
    foreach (i; 0 .. 2)
    {
        const kind = i ? K.incoming : K.outgoing;
        const handle = i ? sample.h2 : sample.h1;
        const hit = e.targetPoint(v,v.screen(handle));
        if (hit.index != i || hit.kind != kind || hit.vertex ||
            e.beginPointPreview(i,start,i ? K.outgoing : K.incoming) ||
            !e.beginPointPreview(i,start,kind) || start != handle) return 50;
        const target = Point(-75.5,1450.125);
        if (e.previewPoint(target,L.mirrored) != AlignResult.outside || e.scene()[0] != sample ||
            e.previewPoint(target) != AlignResult.moved || e.dirty()) return 51;
        auto expected = sample;
        if (i) expected.h2 = target;
        else expected.h1 = target;
        if (e.scene()[0] != expected || !e.finishPointPreview(true) || e.strokes[0] != expected) return 52;
        e.undo();
        if (e.scene()[0] != sample || e.dirty() || e.canUndo()) return 53;
    }
    sample.loop.box(Point(200,100),Point(800,650),false);
    auto n = &sample.loop.nodes[0];
    n.incoming = Point(170,140);
    n.outgoing = Point(300,100);
    e.load((&sample)[0..1]);
    e.selectId(1);
    v.center = n.anchor;
    const hit = e.targetPoint(v,v.screen(n.incoming));
    const other = e.targetPoint(v,v.screen(n.outgoing));
    if (hit.index != 0 || hit.kind != K.incoming || other.index != 0 || other.kind != K.outgoing ||
        !e.beginPointPreview(0,start,hit.kind) || start != n.incoming) return 54;
    const target = Point(200,-100);
    auto expected = sample;
    expected.loop.nodes[0].incoming = target;
    if (e.previewPoint(target) != AlignResult.moved || e.scene()[0] != expected) return 55;
    expected.loop.nodes[0].outgoing = Point(200,200);
    if (e.previewPoint(target,L.aligned) != AlignResult.moved || e.scene()[0] != expected) return 56;
    expected.loop.nodes[0].outgoing = Point(200,300);
    if (e.previewPoint(target,L.mirrored) != AlignResult.moved || e.scene()[0] != expected ||
        e.previewPoint(n.anchor,L.aligned) != AlignResult.outside || e.scene()[0] != sample ||
        e.previewPoint(Point(-1e8,100),L.mirrored) != AlignResult.outside || e.scene()[0] != sample ||
        e.previewPoint(Point(1e8+1,100)) != AlignResult.outside || e.scene()[0] != sample) return 57;
    if (e.previewPoint(target,L.mirrored) != AlignResult.moved || e.finishPointPreview(false) ||
        e.scene()[0] != sample || e.canUndo()) return 58;
    return 0;
}

private int dragBendChecks()
{
    import studio.transform : AlignResult;
    sample = Stroke.init;
    sample.id = 1;
    sample.defaultName();
    sample.span(Point(200,350),Point(800,350));
    e.load((&sample)[0..1]);
    e.selectId(1);
    e.use(Tool.edit);
    View v;
    v.resize(980,670,90,1.5);
    v.center = Point(500,350);
    v.zoom = 1.25;
    foreach (t; [0.25,0.5,0.75])
    {
        const grab = sample.at(t);
        const p = v.screen(grab);
        const delta = Point(30,-45);
        if (!e.press(v,p,false,true) || e.part != Part.bend || !same(e.bendPosition(),grab)) return 60;
        e.move(v,v.screen(plus(grab,Point(40,25))));
        e.move(v,v.screen(plus(grab,delta)));
        if (!same(e.strokes[0].at(t),plus(grab,delta)) || !same(e.bendPosition(),plus(grab,delta)) ||
            e.strokes[0].a != sample.a || e.strokes[0].b != sample.b || e.bendRejected()) return 61;
        const changed = e.strokes[0];
        if (t == 0.5 && (!same(changed.h1,Point(440,290)) || !same(changed.h2,Point(640,290)))) return 62;
        e.move(v,v.screen(Point(2e8,100)));
        if (!e.bendRejected() || e.strokes[0] != changed) return 63;
        e.move(v,p);
        if (e.bendRejected() || e.strokes[0] != sample) return 64;
        e.move(v,v.screen(plus(grab,delta)));
        e.finish();
        if (e.strokes[0] != changed || !e.dirty()) return 65;
        e.undo();
        if (e.strokes[0] != sample || e.dirty() || e.canUndo()) return 66;
        e.redo();
        if (e.strokes[0] != changed) return 67;
        e.undo();
    }
    const p = v.screen(sample.at(0.5));
    if (!e.press(v,p,false,false) || e.part != Part.body) return 68;
    e.cancel();
    if (!e.press(v,v.screen(sample.h1),false,true) || e.part != Part.first) return 69;
    e.cancel();
    if (!e.press(v,p,false,true) || e.part != Part.bend) return 70;
    e.move(v,v.screen(Point(500,415)));
    e.cancel();
    if (e.scene()[0] != sample || e.canUndo() || e.dirty()) return 71;
    sample.h1 = Point(200,50);
    sample.h2 = Point(800,50);
    if (locateEdge(sample,Point(500,350),9).index >= 0 ||
        !same(sample.at(locateEdge(sample,sample.at(0.35),9).t),sample.at(0.35))) return 72;
    sample.loop.box(Point(200,100),Point(800,650),false);
    sample.style.paint.solid = true;
    sample.gradient = Gradient(FillKind.linear,0x345678,Point(240,150),Point(700,300));
    e.load((&sample)[0..1]);
    e.selectId(1);
    v.center = Point(300,375);
    v.zoom = 2;
    const edge = sample.loop.at(3,0.5);
    if (!e.press(v,v.screen(edge),false,true) || e.part != Part.bend) return 73;
    e.move(v,v.screen(plus(edge,Point(45,0))));
    auto expected = sample;
    expected.loop.nodes[3].outgoing.x += 60;
    expected.loop.nodes[0].incoming.x += 60;
    if (e.strokes[0] != expected || !same(e.bendPosition(),Point(245,375))) return 74;
    e.finish();
    e.undo();
    if (e.strokes[0] != sample || e.dirty() || e.canUndo()) return 75;

    // A modal preview is busy but owns no pointer gesture to accept or cancel.
    Point start;
    if (!e.beginPointPreview(1,start) || e.previewPoint(Point(685,225)) != AlignResult.moved) return 76;
    const proposed = e.scene()[0];
    e.cancel();
    e.finish();
    if (!e.busy() || e.strokes[0] != sample || e.scene()[0] != proposed || e.dirty() ||
        e.finishPointPreview(false) || e.canUndo() || e.scene()[0] != sample) return 77;
    return 0;
}

extern(C) void nodeTestEntry()
{
    auto code = split();
    if (!code) code = nearby();
    if (!code) code = editing();
    if (!code) code = endpointChecks();
    if (!code) code = bendChecks();
    if (!code) code = dragBendChecks();
    ExitProcess(code);
}
