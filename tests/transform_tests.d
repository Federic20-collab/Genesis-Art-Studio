// SPDX-License-Identifier: 0BSD
module transform_tests;

import studio.transform;
import studio.curves;
import studio.view;
import studio.editor;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke sample;

private bool near(double a, double b) { return a >= b-1e-8 && a <= b+1e-8; }
private bool same(Point a, Point b) { return near(a.x,b.x) && near(a.y,b.y); }

private int geometry()
{
    sample.id = 40;
    sample.a = Point(100,300);
    sample.h1 = Point(100,100);
    sample.h2 = Point(500,100);
    sample.b = Point(500,300);
    sample.defaultName();
    const b = boundsOf(sample), hull = boundsOf(sample,true);
    if (!near(b.top,150) || b.bottom != 300 || hull.top != 100 || !same(b.center(),Point(300,225))) return 1;
    Mapping m;
    m.pivot = b.center();
    m.angle(90);
    Stroke outItem;
    if (!m.apply(sample,outItem) || outItem.a != Point(225,25) || outItem.h2 != Point(425,425) ||
        outItem.id != sample.id || outItem.style != sample.style || outItem.name != sample.name) return 2;
    foreach (i; 0 .. 3) if (!m.apply(outItem,outItem)) return 3;
    if (outItem != sample) return 4;
    m.angle(-30);
    m.sx = -0.5;
    m.sy = 1.3;
    if (!m.apply(sample,outItem) || !near(m.cosine,0.8660254037844386) || !near(m.sine,-0.5)) return 5;
    foreach (i; 0 .. 301)
    {
        const t = i/300.0;
        if (!same(outItem.at(t),m.map(sample.at(t)))) return 6;
    }
    const before = outItem;
    m.sx = 0;
    if (m.apply(sample,outItem) || before != outItem) return 7;
    m.sx = 63;
    if (m.apply(sample,outItem) || before != outItem) return 8;
    m.sx = 1;
    m.angle(double.nan);
    if (m.apply(sample,outItem) || before != outItem) return 9;

    // Sample difficult cubic curves, including nearly linear segments,
    // a collapsed axis and loops with controls outside the page.
    uint seed = 7463;
    foreach (k; 0 .. 500)
    {
        Stroke item = sample;
        foreach (p; [&item.a,&item.h1,&item.h2,&item.b])
        {
            seed = seed*1664525+1013904223;
            p.x = cast(int)seed/300000.0;
            seed = seed*1664525+1013904223;
            p.y = k%7 == 0 ? 327 : cast(int)seed/900000.0;
        }
        if (k%9 == 0) item.span(item.a,item.b);
        const box = boundsOf(item);
        foreach (i; 0 .. 251)
        {
            const p = item.at(i/250.0);
            if (!(p.x >= box.left-1e-7 && p.x <= box.right+1e-7 &&
                p.y >= box.top-1e-7 && p.y <= box.bottom+1e-7)) return 10;
        }
    }
    return 0;
}

private int gestures()
{
    View v;
    v.resize(1180,725,114,1.5);
    v.zoom = 1.35;
    v.center = Point(570,380);
    e.load((&sample)[0..1]);
    e.selectId(sample.id);
    e.use(Tool.transformBox);
    const f = e.frame(v);
    if (!e.transforming() || f.hit(f.handle(Grip.rotate)) != Grip.rotate ||
        f.hit(f.center) != Grip.body || e.grip(v,f.handle(Grip.se)) != Part.transformBox) return 11;
    const corner = f.handle(Grip.se);
    if (!e.begin(v,corner)) return 12;
    e.move(v,plus(corner,Point(90,27)));
    if (!same(e.strokes[0].a,Point(100,330)) || !same(e.strokes[0].b,Point(600,330))) return 13;
    const valid = e.strokes[0];
    e.move(v,plus(corner,Point(5000,5100)));
    if (!e.transformRejected() || valid != e.strokes[0]) return 14;
    e.cancel();
    if (e.dirty() || e.strokes[0] != sample || e.busy()) return 15;
    if (!e.begin(v,corner)) return 16;
    e.move(v,plus(corner,Point(90,90)),true);
    e.finish();
    const enlarged = boundsOf(e.strokes[0]);
    if (!e.dirty() || !near(enlarged.width()/400,enlarged.height()/150)) return 17;
    e.undo();
    if (e.dirty() || e.canUndo() || sample != e.strokes[0]) return 18;
    const handle = f.handle(Grip.rotate);
    if (!e.begin(v,handle)) return 19;
    e.move(v,plus(f.center,Point(120,2)),true);
    if (e.transformRejected() || !same(e.strokes[0].a,Point(225,25))) return 20;
    const rotated = e.frame(v);
    if (!near(rotated.u.x,0) || !near(rotated.u.y,1)) return 21;
    e.finish();
    e.undo();
    if (!e.nudge(Point(10,-1)) || e.strokes[0].a != Point(110,299)) return 22;
    if (e.nudge(Point(-111,0)) || e.strokes[0].a != Point(110,299)) return 23;
    e.undo();
    if (!e.transformObject(-1,1,0) || e.strokes[0].a != sample.b) return 24;
    e.undo();
    if (!e.toggleState(0,true) || e.transformObject(1,1,90) || e.nudge(Point(0,20))) return 25;
    e.undo();
    if (!e.toggleState(0,false) || e.transformObject(-1,1,0)) return 26;
    e.undo();
    if (e.strokes[0] != sample || e.dirty()) return 27;
    return 0;
}

private int contours()
{
    Stroke item = sample;
    item.loop.box(Point(330,260),Point(810,640),true);
    const box = boundsOf(item);
    if (!same(box.center(),Point(570,450)) || !near(box.width(),480) || !near(box.height(),380)) return 28;
    Mapping m;
    m.pivot = box.center();
    m.sx = 1.4;
    m.sy = -1;
    m.angle(35.5);
    Stroke target;
    if (!m.apply(item,target)) return 29;
    foreach (i; 0 .. item.loop.count) foreach (j; 0 .. 101)
    {
        const t = j/100.0;
        if (!same(m.map(item.loop.at(i,t)),target.loop.at(i,t))) return 30;
    }

    item = sample;
    item.span(Point(400,200),Point(400,600));
    View v;
    v.resize(600,400,0,1.25);
    const frame = makeFrame(v,item,boundsOf(item));
    if (frame.enabled(Grip.e) || !frame.enabled(Grip.n) || frame.rx < 20) return 31;
    if (frame.hit(frame.handle(Grip.ne)) != Grip.ne) return 32;
    return 0;
}

private int canvasResize()
{
    Stroke line;
    line.id = 41;
    line.defaultName();
    line.style.width = 20;
    line.style.profile = Profile.even;
    line.span(Point(120,100),Point(420,300));
    const bigger = Page(1801,1103);
    static immutable Point[9] shifts =
        [Point(0,0),Point(100.5,0),Point(201,0),
         Point(0,51.5),Point(100.5,51.5),Point(201,51.5),
         Point(0,103),Point(100.5,103),Point(201,103)];
    foreach (i,shift; shifts)
    {
        e.load((&line)[0..1]);
        e.selectId(line.id);
        const anchor = cast(ResizeAnchor)i;
        if (e.resizeCanvas(bigger,anchor) != ResizeResult.resized || e.layers.page != bigger ||
            !e.dirty() || e.selected != 0 || e.strokes[0].a != plus(line.a,shift) ||
            e.strokes[0].h2 != plus(line.h2,shift) || e.strokes[0].style != line.style) return 33;
        const after = e.strokes[0];
        if (e.resizeCanvas(bigger,anchor) != ResizeResult.unchanged) return 34;
        e.undo();
        if (e.dirty() || e.canUndo() || !e.canRedo() || e.selected != 0 || e.layers.page != Page.init ||
            e.strokes[0] != line) return 35;
        if (e.resizeCanvas(Page(0,1),anchor) != ResizeResult.invalid ||
            e.resizeCanvas(Page(50,50),anchor) != ResizeResult.wouldCrop || !e.canRedo()) return 36;
        e.redo();
        if (!e.dirty() || e.canRedo() || e.strokes[0] != after || e.layers.page != bigger) return 37;
    }

    // The last anchor fits, but ten pixels of stroke need room too.
    e.load((&line)[0..1]);
    if (e.resizeCanvas(Page(429,310),ResizeAnchor.topLeft) != ResizeResult.wouldCrop ||
        e.canUndo() || e.dirty() || e.strokes[0] != line ||
        e.resizeCanvas(Page(430,310),ResizeAnchor.topLeft) != ResizeResult.resized ||
        e.strokes[0] != line) return 38;
    line.h1.y = line.h2.y = 900;
    e.load((&line)[0..1]);
    if (e.resizeCanvas(Page(1000,600),ResizeAnchor.topLeft) != ResizeResult.wouldCrop ||
        e.resizeCanvas(Page(1000,800),ResizeAnchor.topLeft) != ResizeResult.resized) return 39;
    line.locked = true;
    e.load((&line)[0..1]);
    if (e.resizeCanvas(bigger,ResizeAnchor.center) != ResizeResult.locked ||
        e.layers.page != Page.init || e.dirty()) return 40;
    line.locked = false;
    line.hidden = true;
    e.load((&line)[0..1]);
    if (e.resizeCanvas(Page(400,910),ResizeAnchor.topLeft) != ResizeResult.wouldCrop ||
        e.resizeCanvas(bigger,ResizeAnchor.bottomRight) != ResizeResult.resized ||
        !e.strokes[0].hidden || e.strokes[0].a != Point(321,203)) return 41;
    e.load(null);
    if (e.resizeCanvas(Page(1,1),ResizeAnchor.center) != ResizeResult.resized ||
        !e.dirty() || e.layers.page != Page(1,1)) return 42;
    e.undo();
    if (e.layers.page != Page.init || e.dirty()) return 43;
    // The projected right tip reaches x = 441.23 even with a 10 px radius.
    Stroke corner;
    corner.id = 42;
    corner.defaultName();
    corner.style.width = 20;
    corner.loop.add(Point(200,150));
    corner.loop.add(Point(400,200));
    corner.loop.add(Point(200,250));
    e.load((&corner)[0..1]);
    if (e.resizeCanvas(Page(441,400),ResizeAnchor.topLeft) != ResizeResult.wouldCrop ||
        e.resizeCanvas(Page(442,400),ResizeAnchor.topLeft) != ResizeResult.resized) return 44;
    corner.gradient = Gradient(FillKind.linear,0x184b92,Point(100,200),Point(100000,200));
    e.load((&corner)[0..1]);
    if (e.resizeCanvas(bigger,ResizeAnchor.center) != ResizeResult.range ||
        e.strokes[0] != corner || e.dirty() || e.canUndo()) return 45;
    // A stroke bleeding off the left edge can retain that edge when trimming the right.
    line.hidden = false;
    line.span(Point(0,100),Point(250,300));
    e.load((&line)[0..1]);
    if (e.resizeCanvas(Page(260,310),ResizeAnchor.topLeft) != ResizeResult.resized ||
        e.strokes[0] != line) return 46;
    return 0;
}

private int fitArtwork()
{
    Stroke line;
    line.id = 73;
    line.defaultName();
    line.style.width = 21;
    line.span(Point(120,100),Point(420,300));
    line.h2 = Point(600,180);
    line.taperFrom = 0.125;
    line.taperTo = 0.75;
    line.pressure.levels[3] = 37;
    line.pressure.start = 0.25;
    line.pressure.end = 0.625;
    // At half scale the page occupies 800 x 500. Check each extra axis separately.
    foreach (i; 0 .. 9)
    {
        const anchor = cast(ResizeAnchor)i;
        foreach (target; [Page(1001,500), Page(800,603)])
        {
            e.load((&line)[0..1]);
            e.selectId(line.id);
            const pen = e.pen;
            const shift = target.width == 800 ? Point(0,(i/3)*51.5) : Point((i%3)*100.5,0);
            auto expected = line;
            expected.a = plus(Point(60,50),shift);
            expected.b = plus(Point(210,150),shift);
            expected.h1 = plus(times(line.h1,0.5),shift);
            expected.h2 = plus(Point(300,90),shift);
            expected.style.width = 10.5f;
            if (e.resizeCanvas(target,anchor,true) != ResizeResult.resized || e.layers.page != target ||
                e.selected != 0 || !e.dirty() || e.pen != pen || e.strokes[0] != expected) return 47;
            if (e.resizeCanvas(target,anchor,true) != ResizeResult.unchanged) return 48;
            e.undo();
            if (e.canUndo() || !e.canRedo() || e.dirty() || e.selected != 0 ||
                e.layers.page != Page.init || e.strokes[0] != line) return 49;
            e.redo();
            if (e.canRedo() || e.strokes[0] != expected || e.layers.page != target) return 50;
        }
    }

    line.locked = true;
    e.load((&line)[0..1]);
    if (e.resizeCanvas(Page(800,500),ResizeAnchor.top,true) != ResizeResult.locked ||
        e.canUndo() || e.dirty() || e.strokes[0] != line) return 51;
    line.locked = false;
    line.style.width = 48;
    auto wide = line;
    wide.id = 74;
    wide.hidden = true;
    wide.style.width = 49;
    Stroke[2] pair = [line,wide];
    e.load(pair[]);
    const twice = Page(3200,2000);
    if (e.resizeCanvas(twice,ResizeAnchor.topLeft,true) != ResizeResult.tooWide ||
        e.layers.page != Page.init || e.dirty() || e.canUndo() || e.scene() != pair[]) return 52;
    e.load((&line)[0..1]);
    if (e.resizeCanvas(twice,ResizeAnchor.topLeft,true) != ResizeResult.resized ||
        e.strokes[0].style.width != maxWidth || e.strokes[0].a != Point(240,200) ||
        e.strokes[0].pressure != line.pressure || e.strokes[0].radius(0.5) != 2*line.radius(0.5)) return 53;

    // Page fits support scales outside the interactive transform range.
    if (e.resizeCanvas(Page(1,1),ResizeAnchor.topLeft,true) != ResizeResult.resized ||
        e.strokes[0].style.width != minWidth || !same(e.strokes[0].a,Point(0.075,0.0625))) return 54;
    Stroke fill;
    fill.id = 75;
    fill.defaultName();
    fill.style.paint.outline = false;
    fill.style.paint.solid = true;
    fill.loop.box(Point(0,0),Point(1,1),false);
    auto tiny = e.layers;
    e.load((&fill)[0..1],tiny);
    if (e.resizeCanvas(Page(3200,3200),ResizeAnchor.bottomRight,true) != ResizeResult.resized ||
        e.strokes[0].style != fill.style || boundsOf(e.strokes[0]).width() != 3200) return 55;
    Mapping transform;
    transform.sx = transform.sy = 3200;
    transform.page = Page(3200,3200);
    Stroke scratch;
    if (transform.apply(fill,scratch)) return 56;

    fill.loop.box(Point(100,100),Point(400,400),false);
    fill.gradient = Gradient(FillKind.radial,0x184b92,Point(150,150),Point(150.015,150));
    e.load((&fill)[0..1]);
    if (e.resizeCanvas(Page(800,500),ResizeAnchor.center,true) != ResizeResult.range ||
        e.canUndo() || e.dirty() || e.strokes[0] != fill || e.layers.page != Page.init) return 57;
    return 0;
}

private int guideChecks()
{
    FigureGuides g;
    Landmarks marks;
    auto page = Page(1601,997);
    // The test curve reaches 150 at the crown while its upper handles are at 100.
    const box = boundsOf(sample);
    Point d;
    if (!guideOffset(box,page,g,marks,FigureTarget.front,d) ||
        !same(d,Point(1601.0/6-300,0))) return 60;
    if (guideOffset(box,page,g,marks,FigureTarget.threeQuarter,d) ||
        guideOffset(Bounds.init,page,g,marks,FigureTarget.hips,d) ||
        guideOffset(box,page,g,marks,FigureTarget.none,d)) return 61;
    g.columns = 4;
    g.margin = 0;
    marks.percent = [11,33,60,78];
    if (!guideOffset(box,page,g,marks,FigureTarget.threeQuarter,d) ||
        !same(d,Point(1601.0*7/8-300,0))) return 62;
    if (!guideOffset(box,page,g,marks,FigureTarget.top,d) || !same(d,Point(0,-150)) ||
        !guideOffset(box,page,g,marks,FigureTarget.ground,d) || !same(d,Point(0,697))) return 63;
    foreach (i; 0 .. 4)
    {
        const target = cast(FigureTarget)(FigureTarget.shoulders+i);
        if (!guideOffset(box,page,g,marks,target,d) || !same(d,Point(0,997*marks.percent[i]/100.0-225))) return 64;
    }
    FaceGuides face = FaceGuides([42,68,85]);
    foreach (i; 0 .. FaceGuides.count)
    {
        const target = cast(FigureTarget)(FigureTarget.eyes+i);
        if (!guideOffset(box,page,g,marks,target,d,face) ||
            !same(d,Point(0,997*face.percent[i]/750.0-225))) return 66;
    }
    face.spacing = 64;
    foreach (right; [false,true])
    {
        const eye = right ? FigureTarget.rightEye : FigureTarget.leftEye;
        const x = 1601.0/8+(right ? 1 : -1)*997.0/7.5*0.4*0.64;
        if (!guideOffset(box,page,g,marks,eye,d,face) || !same(d,Point(x-300,0))) return 68;
    }
    face.percent[0] = 91;
    if (guideOffset(box,page,g,marks,FigureTarget.eyes,d,face)) return 67;
    marks.percent[2] = 20;
    if (guideOffset(box,page,g,marks,FigureTarget.hips,d)) return 65;
    return 0;
}

extern(C) void transformTestEntry()
{
    auto code = geometry();
    if (!code) code = guideChecks();
    if (!code) code = gestures();
    if (!code) code = contours();
    if (!code) code = canvasResize();
    if (!code) code = fitArtwork();
    ExitProcess(code);
}
