// SPDX-License-Identifier: 0BSD
module shape_tests;

import studio.contour;
import studio.curves;
import studio.editor;
import studio.palette;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared View v;
private __gshared Editor e;
private __gshared Stroke baseline;

private bool near(Point a, Point b) { return length(minus(a,b)) < 1e-7; }

private bool drag(Point a, Point b, bool square = false, bool force = false)
{
    if (!e.begin(v,v.screen(a),false,force)) return false;
    e.move(v,v.screen(b),square);
    e.finish();
    return true;
}

private int testPaint()
{
    if (swapRedBlue(0x1234ef) != 0xef3412) return 1;
    foreach (rgb; swatches) if (swapRedBlue(swapRedBlue(rgb)) != rgb) return 2;
    e.use(Tool.ellipse);
    e.paint(Channel.fill,0x1144ee);
    e.paint(Channel.stroke,0xabcdef);
    if (!drag(Point(100,100),Point(600,400),true)) return 3;
    if (!e.closedSelection() || e.count != 1) return 4;
    const loop = &e.strokes[0].loop;
    if (loop.count != 4 || !near(loop.nodes[1].anchor,Point(400,250))) return 5;
    if (e.pick(v,v.screen(Point(250,250))) != 0 || e.pick(v,v.screen(Point(101,101))) != -1) return 6;
    baseline = e.strokes[0];
    e.paint(Channel.fill,0x00ff00);
    if (e.style().paint.stroke != 0xabcdef || e.style().paint.fill != 0x00ff00) return 7;
    e.undo();
    if (e.strokes[0] != baseline) return 8;
    e.redo();
    if (e.pen.paint.fill != 0x00ff00) return 9;
    e.undo();
    e.paint(Channel.fill,0,true);
    if (e.canHide(Channel.stroke) || e.pick(v,v.screen(Point(250,250))) != -1) return 10;
    if (e.pick(v,v.screen(Point(250,100))) != 0) return 11;
    e.paint(Channel.stroke,0,true);
    if (!e.style().paint.outline) return 12;
    e.undo();
    if (e.strokes[0] != baseline) return 13;
    e.appearance(false,true);
    if (e.style().paint.outline || !e.style().paint.solid) return 14;
    e.undo();
    return 0;
}

private int testEdit()
{
    const before = baseline.loop.nodes[0];
    if (!drag(before.anchor,Point(270,120))) return 20;
    auto node = &e.strokes[0].loop.nodes[0];
    if (!near(node.incoming,plus(before.incoming,Point(20,20))) ||
        !near(node.outgoing,plus(before.outgoing,Point(20,20)))) return 21;
    e.undo();
    if (!drag(before.outgoing,Point(390,190)) || node.incoming != before.incoming ||
        node.anchor != before.anchor || !near(node.outgoing,Point(390,190))) return 22;
    e.undo();
    if (!drag(Point(250,250),Point(260,300)) || !near(node.anchor,Point(260,150))) return 23;
    e.undo();
    if (e.strokes[0] != baseline) return 24;
    e.use(Tool.box);
    if (!drag(Point(350,350),Point(140,140),false,true)) return 25;
    if (e.count != 2 || e.pick(v,v.screen(Point(240,240))) != 1) return 26;
    e.appearance(true,false);
    if (e.pick(v,v.screen(Point(240,240))) != 0 || e.strokes[0] != baseline) return 27;
    e.undo();
    if (e.pick(v,v.screen(Point(240,240))) != 1) return 28;
    e.erase();
    if (e.count != 1 || e.strokes[0] != baseline) return 29;
    e.undo();
    if (e.count != 2 || !e.strokes[1].closed()) return 30;
    return 0;
}

private int testPath()
{
    e.use(Tool.path);
    const a = Point(600,320), b = Point(830,250), c = Point(790,600);
    if (!drag(a,a) || !drag(b,Point(880,270)) || e.canClose()) return 40;
    const n = e.draft.nodes[1];
    if (!near(n.incoming,Point(780,230)) || !near(n.outgoing,Point(880,270))) return 41;
    if (!drag(c,c) || !e.canClose()) return 42;
    e.undo();
    if (e.draft.count != 2 || e.count != 2) return 43;
    drag(c,c);
    e.begin(v,v.screen(a));
    if (e.plotting() || e.count != 3 || e.tool != Tool.edit) return 44;
    if (e.pick(v,v.screen(Point(730,400))) != 2) return 45;
    const id = e.strokes[2].id;
    e.undo();
    if (e.count != 2) return 46;
    e.redo();
    if (e.strokes[2].id != id || e.strokes[2].loop.count != 3) return 47;

    e.use(Tool.curve);
    drag(Point(600,800),Point(1300,800));
    if (!e.canClose() || e.canHide(Channel.stroke)) return 48;
    drag(e.strokes[3].h1,Point(870,620));
    baseline = e.strokes[3];
    e.closePath();
    if (!e.closedSelection() || e.strokes[3].loop.count != 2 || e.strokes[3].id != baseline.id) return 49;
    if (!near(e.strokes[3].loop.at(0,0.42),baseline.at(0.42))) return 50;
    if (e.pick(v,v.screen(Point(980,770))) != 3) return 51;
    e.undo();
    if (e.strokes[3] != baseline) return 52;
    e.redo();
    baseline = e.strokes[3];
    v.wheel(v.midpoint(),330);
    v.pan(250,30);
    if (e.pick(v,v.screen(Point(980,770))) != 3 || e.strokes[3] != baseline) return 53;
    e.use(Tool.path);
    foreach (i; 0 .. maxNodes)
    {
        const p = Point(200+i*50,200+(i%2)*100);
        if (!drag(p,p)) return 54;
    }
    if (drag(Point(1400,800),Point(1400,800)) || e.draft.count != maxNodes) return 55;
    e.closePath();
    if (e.count != 5 || e.strokes[4].loop.count != maxNodes) return 56;
    return 0;
}

private int testLimitsAndCancel()
{
    e.use(Tool.box);
    const a = Point(100,300), b = Point(250,300);
    if (!drag(a,b,false,true) || e.count != 5) return 60;
    if (!drag(a,Point(250,500),true,true)) return 61;
    baseline = e.strokes[5];
    if (baseline.loop.nodes[2].anchor != Point(250,450)) return 62;
    if (!e.begin(v,v.screen(a))) return 63;
    e.move(v,v.screen(Point(-30,60)));
    if (e.strokes[5].loop.nodes[0].anchor.x != 0) return 64;
    e.cancel();
    if (e.strokes[5] != baseline) return 65;
    if (!drag(Point(175,375),Point(-100,375)) ||
        !near(e.strokes[5].loop.nodes[0].anchor,Point(0,300))) return 66;
    e.undo();
    if (e.strokes[5] != baseline) return 67;
    e.use(Tool.path);
    if (!drag(a,a) || !e.begin(v,v.screen(b))) return 68;
    e.cancel();
    if (e.draft.count != 1 || e.canClose()) return 69;
    e.popPoint();
    if (e.plotting() || e.count != 6) return 70;

    // A crossing polygon includes both lobes, but excludes the side wedges.
    Contour loop;
    loop.add(Point(0,0));
    loop.add(Point(100,100));
    loop.add(Point(0,100));
    loop.add(Point(100,0));
    loop.finishCorners();
    if (!loop.hit(Point(50,20),0.01,true,1) || !loop.hit(Point(50,80),0.01,true,1) ||
        loop.hit(Point(20,50),0.01,true,1) || loop.hit(Point(50,20),0.01,false,1)) return 71;
    return 0;
}

// Independent exhaustive reference for the adaptive segment picker.
// Use the original sampling density but visit every edge, including
// distant edges and multiple crossings of the same horizontal ray.
private bool exhaustive(ref const Contour c, Point p, double radius, bool fill, double zoom)
{
    double l = double.max, r = -double.max, t = double.max, b = -double.max;
    foreach (ref n; c.nodes[0..c.count])
        foreach (q; [n.anchor,n.incoming,n.outgoing])
        {
            if (q.x < l) l = q.x;
            if (q.x > r) r = q.x;
            if (q.y < t) t = q.y;
            if (q.y > b) b = q.y;
        }
    int steps = 8;
    while (steps < 1024 && steps*steps < ((r-l)+(b-t))*zoom*6) steps *= 2;
    bool odd;
    foreach (i; 0 .. c.count)
    {
        Point a = c.nodes[i].anchor;
        foreach (j; 1 .. steps+1)
        {
            const q = c.at(i,cast(double)j/steps);
            const d = minus(q,a);
            const u = dot(d,d) ? clamp(dot(minus(p,a),d)/dot(d,d),0,1) : 0;
            const delta = minus(plus(a,times(d,u)),p);
            if (dot(delta,delta) <= radius*radius) return true;
            if ((a.y > p.y) != (q.y > p.y) && p.x < a.x+(p.y-a.y)*d.x/d.y) odd = !odd;
            a = q;
        }
    }
    return fill && odd;
}

private int edgePicking()
{
    Contour[4] paths;
    paths[0].box(Point(100,100),Point(500,400),false);
    paths[1].box(Point(100,100),Point(500,400),true);
    paths[2].closeCurve(Point(80,100),Point(50,650),Point(600,-200),Point(480,350));
    paths[3].add(Point(100,100));
    paths[3].add(Point(480,350));
    paths[3].add(Point(100,350));
    paths[3].add(Point(480,100));
    paths[3].finishCorners();
    paths[3].nodes[1].outgoing = Point(680,-150);
    paths[3].nodes[2].incoming = Point(520,700);
    foreach (ref c; paths)
    foreach (zoom; [0.125,1.0,12.0,32.0])
    foreach (radius; [0.0,5.0,48.0])
    foreach (fill; [false,true])
    foreach (p; [Point(100,100),Point(300,100),Point(480,350),Point(300,250),Point(205,144),
                  Point(290,225),Point(95,150),Point(548,250),Point(548.001,250),
                  Point(68,164),Point(520,150),Point(250,401),Point(290,350),Point(580,550)])
        if (c.hit(p,radius,fill,zoom) != exhaustive(c,p,radius,fill,zoom)) return 72;
    return 0;
}

private int pathAngles()
{
    e.load(null);
    e.use(Tool.path);
    const a = Point(500,400), b = Point(708,410), c = Point(714,610);
    if (!e.begin(v,v.screen(a),true)) return 73;
    e.finish();
    if (!e.begin(v,v.screen(b),true)) return 74;
    e.move(v,v.screen(b),true);
    e.finish();
    const corner = e.draft.nodes[1];
    if (!near(corner.anchor,Point(708,400)) || corner.anchor != corner.incoming ||
        corner.anchor != corner.outgoing) return 75;
    if (!e.begin(v,v.screen(c),true)) return 76;
    e.move(v,v.screen(plus(c,Point(20,-15))),false);
    e.finish();
    const smooth = e.draft.nodes[2];
    if (!near(smooth.anchor,Point(708,610)) || !near(smooth.outgoing,Point(728,595)) ||
        !near(smooth.incoming,Point(688,625))) return 77;
    if (e.begin(v,v.screen(a),true) || e.plotting() || e.count != 1 ||
        e.strokes[0].loop.nodes[2] != smooth) return 78;
    e.undo();
    if (e.count || e.dirty()) return 79;
    return 0;
}

private int centeredShapes()
{
    import studio.transform : boundsOf;
    e.load(null);
    v.resize(1600,1000,0,1);
    v.actualSize();
    const a = Point(80,140), b = Point(340,280);
    if (e.toggleOrigin(v,a,false) || e.fromCenter) return 80;
    e.use(Tool.box);
    if (!e.begin(v,a)) return 81;
    e.move(v,b);
    if (e.strokes[0].a != a || e.strokes[0].b != b || !e.toggleOrigin(v,b,false)) return 82;
    auto bounds = boundsOf(e.strokes[0]);
    if (bounds.center() != a || bounds.left != 0 || bounds.top != 0 ||
        bounds.right != 160 || bounds.bottom != 280) return 83;
    if (!e.toggleOrigin(v,b,false) || e.strokes[0].a != a || e.strokes[0].b != b ||
        !e.toggleOrigin(v,b,true)) return 84;
    bounds = boundsOf(e.strokes[0]);
    if (bounds.center() != a || bounds.height() != 160 || bounds.width() != 160) return 85;
    e.finish();
    const first = e.strokes[0];
    e.undo();
    if (e.count || e.dirty() || !e.fromCenter) return 86;
    e.redo();
    if (e.count != 1 || e.strokes[0] != first) return 87;
    e.use(Tool.ellipse);
    if (!e.begin(v,a,false,true)) return 88;
    e.move(v,Point(10,110),true);
    bounds = boundsOf(e.strokes[1]);
    if (bounds.center() != a || bounds.width() != 60 || bounds.height() != 60) return 89;
    e.cancel();
    if (!e.begin(v,Point(1600,880),false,true)) return 90;
    e.move(v,Point(1400,980));
    e.finish();
    if (e.count != 1 || e.strokes[0] != first) return 91;
    e.load(null);
    return e.fromCenter ? 92 : 0;
}

private int snappedDrawing()
{
    v.resize(1600,1000,0,1);
    v.actualSize();
    e.load(null);
    e.snapGrid = true;
    if (v.gridSpacing() != 50 || v.gridPoint(Point(-1,1100)) != Point(0,1000)) return 93;
    e.use(Tool.box);
    if (!drag(Point(112,91),Point(289,271)) ||
        e.strokes[0].loop.nodes[0].anchor != Point(100,100) ||
        e.strokes[0].loop.nodes[2].anchor != Point(300,250)) return 94;
    e.undo();
    e.use(Tool.curve);
    if (!drag(Point(112,91),Point(289,271)) ||
        e.strokes[0].a != Point(100,100) || e.strokes[0].b != Point(300,250)) return 95;
    e.undo();
    e.use(Tool.path);
    foreach (p; [Point(112,91),Point(289,271),Point(203,376),Point(112,91)])
    {
        if (e.begin(v,p)) { e.move(v,p); e.finish(); }
    }
    if (e.plotting() || e.count != 1 || e.strokes[0].loop.count != 3 ||
        e.strokes[0].loop.nodes[2].anchor != Point(200,400)) return 96;
    e.undo();
    e.use(Tool.pencil);
    if (!drag(Point(112,91),Point(289,271)) || e.count != 1 ||
        e.strokes[0].a != Point(112,91) || e.strokes[0].b != Point(289,271)) return 97;
    e.snapGrid = false;
    return 0;
}

private int snappedEdit()
{
    static __gshared Stroke[2] items;
    items[0].id = 1;
    items[0].loop.box(Point(113,81),Point(313,281),false);
    items[0].gradient = Gradient(FillKind.linear,0x3377aa,Point(153,101),Point(223,131));
    items[1].id = 2;
    items[1].span(Point(403,91),Point(603,91));
    e.load(items[]);
    e.snapGrid = true;
    if (!e.selectId(1) || !e.begin(v,Point(116,84)) || e.part != Part.vertex) return 98;
    e.move(v,Point(116,84));
    e.finish();
    if (e.dirty() || e.canUndo()) return 99;
    if (!e.begin(v,Point(116,84))) return 100;
    e.move(v,Point(176,143));
    if (e.strokes[0].loop.nodes[0].anchor != Point(150,150)) return 101;
    e.move(v,Point(176,143),true);
    if (e.strokes[0].loop.nodes[0].anchor != Point(150,81)) return 102;
    e.cancel();
    if (!e.selectId(2) || !e.begin(v,Point(401,94)) || e.part != Part.start) return 103;
    e.move(v,Point(440,149));
    if (e.strokes[1].a != Point(450,150) ||
        !near(minus(e.strokes[1].h1,items[1].h1),Point(47,59))) return 104;
    e.cancel();
    if (!e.selectAll() || !e.begin(v,Point(225,200)) || e.part != Part.body) return 105;
    e.move(v,Point(289,271));
    e.finish();
    if (e.strokes[0].loop.nodes[0].anchor != Point(200,150) ||
        e.strokes[0].gradient.start != Point(240,170) || e.strokes[1].b != Point(690,160)) return 106;
    e.undo();
    if (e.dirty() || e.scene() != items[]) return 107;
    if (!e.begin(v,Point(225,200))) return 108;
    e.move(v,Point(1890,100));
    e.finish();
    if (e.strokes[1].b.x != 1600 || e.strokes[0].loop.nodes[0].anchor.x != 1110) return 109;
    e.snapGrid = false;
    return 0;
}

private int roundedChecks()
{
    e.load(null);
    e.use(Tool.box);
    e.cornerPercent = 20;
    if (!drag(Point(400,260),Point(100,160))) return 110;
    const c = e.strokes[0].loop;
    if (c.count != 8 || c.nodes[0].anchor != Point(120,160) || c.nodes[3].anchor != Point(400,240) ||
        !near(c.at(0,0.5),Point(250,160)) || !near(c.at(1,0.5),Point(394.14213562373,165.85786437627))) return 111;
    e.undo();
    if (e.count || e.dirty()) return 112;
    e.redo();
    if (e.count != 1 || e.strokes[0].loop != c) return 113;
    e.use(Tool.box);
    if (!drag(Point(800,100),Point(900,200)) || e.strokes[1].loop.count != 4) return 114;
    return 0;
}

private int polygonChecks()
{
    foreach (n; polygonCounts)
    {
        e.load(null);
        e.use(Tool.box);
        e.polygonSides = n;
        if (!drag(Point(400,200),Point(0,0),true)) return 115;
        const c = e.strokes[0].loop;
        if (c.count != n || c.nodes[0].anchor != Point(300,0)) return 116;
        foreach (i; 0 .. n)
        {
            const start = c.nodes[i].anchor, end = c.nodes[c.next(i)].anchor;
            const radius = length(minus(start,Point(300,100)));
            if (radius < 99.999999 || radius > 100.000001 ||
                !near(c.at(i,0.5),Point((start.x+end.x)/2,(start.y+end.y)/2))) return 117;
        }
        e.undo();
        if (e.dirty() || e.count) return 118;
    }
    return 0;
}

private int starChecks()
{
    foreach (points; 4 .. 9)
    {
        e.load(null);
        e.use(Tool.box);
        e.polygonSides = 2*points;
        e.starDepth = 55;
        e.fromCenter = true;
        if (!drag(Point(100,100),Point(0,0),true)) return 119;
        const c = e.strokes[0].loop;
        if (c.count != 2*points || c.nodes[0].anchor != Point(100,0) ||
            !c.hit(Point(100,100),0.1,true,1)) return 120;
        foreach (i; 0 .. c.count)
        {
            const anchor = c.nodes[i].anchor;
            const expected = (i & 1) ? 45 : 100;
            const r = length(minus(anchor,Point(100,100)));
            if (r < expected-1e-6 || r > expected+1e-6) return 121;
            if ((i & 1) && c.hit(Point(2*anchor.x-100,2*anchor.y-100),0.1,true,1)) return 122;
        }
        e.undo();
        if (e.dirty() || e.count) return 123;
    }
    return 0;
}

private int adjustChecks()
{
    e.load(null);
    e.use(Tool.box);
    const p = Point(100,100), q = Point(400,300);
    e.starDepth = 55;
    e.polygonSides = 10;
    if (e.adjustShape(v,q,1,false,true) || !e.begin(v,p)) return 124;
    e.move(v,q,true);
    if (!e.adjustShape(v,q,1,false,true) || !e.adjustShape(v,q,1,true,true) ||
        e.strokes[0].loop.count != 12 || !near(e.strokes[0].loop.nodes[1].anchor,
            Point(220,165.35898384862244))) return 125;
    e.cancel();
    if (e.count || e.starDepth != 55 || e.polygonSides != 10 || e.dirty()) return 126;
    e.use(Tool.box);
    e.cornerPercent = 40;
    if (!e.begin(v,p)) return 127;
    e.adjustShape(v,q,1,false,false);
    e.adjustShape(v,q,1,false,false);
    e.finish();
    if (e.cornerPercent != 45 || e.strokes[0].loop.nodes[0].anchor != Point(190,100)) return 128;
    e.undo();
    if (e.count || e.dirty() || e.canUndo()) return 129;
    e.use(Tool.box);
    e.polygonSides = 8;
    if (!e.begin(v,p)) return 130;
    foreach (i; 0 .. 10) e.adjustShape(v,q,1,false,false);
    if (e.strokes[0].loop.count != 16 || e.adjustShape(v,q,-1,true,false)) return 131;
    e.cancel();
    return e.polygonSides == 8 ? 0 : 132;
}

extern(C) void shapeTestEntry()
{
    v.resize(1140,700,114,1.25);
    int status = testPaint();
    if (!status) status = testEdit();
    if (!status) status = testPath();
    if (!status) status = testLimitsAndCancel();
    if (!status) status = edgePicking();
    if (!status) status = pathAngles();
    if (!status) status = centeredShapes();
    if (!status) status = snappedDrawing();
    if (!status) status = snappedEdit();
    if (!status) status = roundedChecks();
    if (!status) status = polygonChecks();
    if (!status) status = starChecks();
    if (!status) status = adjustChecks();
    ExitProcess(status);
}
