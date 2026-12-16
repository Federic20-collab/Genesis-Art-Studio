// SPDX-License-Identifier: 0BSD
module selection_tests;

import studio.editor;
import studio.curves;
import studio.transform;
import studio.selection;
import studio.objects;
import studio.view;
import studio.palette;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke[maxCurves] initial, next;
private __gshared View v;

private void init(int n = 8)
{
    foreach (i; 0 .. n)
    {
        auto s = &initial[i];
        *s = Stroke.init;
        s.id = i+1;
        const x = 70+(i%8)*180;
        if (i%2) s.span(Point(x,110),Point(x+100,190));
        else s.loop.box(Point(x,90),Point(x+100,210),true);
        s.defaultName();
    }
    v.resize(1600,1000,0,1.0);
    v.actualSize();
    e.load(initial[0..n]);
}

private bool sameInitial(int n = 8)
{
    if (e.count != n || e.dirty()) return false;
    foreach (i; 0 .. n) if (e.strokes[i] != initial[i]) return false;
    return true;
}

private bool pair(int a, int b)
{
    return e.selectionCount() == 2 && e.selectedAt(a) && e.selectedAt(b);
}

private int choosing()
{
    init();
    initial[4].locked = true;
    initial[5].hidden = true;
    e.load(initial[0..8]);
    if (!e.selectAll() || e.selectionCount() != 6 || e.selectedAt(4) || e.selectedAt(5) || e.dirty()) return 1;
    ObjectList list;
    list.opened = true;
    list.setQuery("Shape"w);
    list.sync(e,600);
    if (!list.selectMatches(e) || e.selectionCount() != 3 || !e.selectedAt(0) ||
         !e.selectedAt(2) || !e.selectedAt(6) || e.selected != 6) return 2;
    if (list.choose(e,4,true) || !list.choose(e,2,true) || !pair(0,6)) return 3;
    if (!list.choose(e,2,false,true) || !pair(2,6) || e.selected != 2) return 4;
    if (!list.choose(e,0) || e.multiple() || !e.selectedAt(0)) return 5;
    if (e.press(v,Point(480,150),true,false) || !pair(0,2)) return 6;
    if (e.press(v,Point(120,150),true,false) || e.multiple() || e.selected != 2) return 7;
    if (!e.press(v,Point(35,40),false,false) || e.part != Part.marquee) return 8;
    e.move(v,Point(380,255));
    if (!pair(0,1) || e.dirty()) return 9;
    e.cancel();
    if (e.selected != 2 || e.multiple() || e.busy()) return 10;
    if (!e.press(v,Point(380,255),true,false)) return 11;
    e.move(v,Point(35,40));
    e.finish();
    if (e.selectionCount() != 3 || e.canUndo() || !sameInitial()) return 12;
    if (!e.press(v,Point(1000,700),false,false)) return 13;
    e.finish();
    if (e.selected != -1 || e.multiple() || e.dirty()) return 14;
    if (!e.selectId(5) || !e.protectedSelection() || !e.toggleMember(1) ||
        e.selected != 1 || e.multiple()) return 15;
    if (!e.press(v,Point(10,10),false,false)) return 16;
    e.move(v,Point(1600,1000));
    e.finish();
    if (e.selectionCount() != 6 || !sameInitial()) return 17;
    return 0;
}

private int transferAppearance()
{
    alias R = AppearanceResult;
    init(4);
    initial[0].loop.box(Point(20,40),Point(120,90),false);
    initial[0].style.paint.fillOpacity = 38;
    initial[0].style.paint.fill = 0xffae10;
    initial[0].gradient = Gradient(FillKind.radial,0x33bbee,Point(45,50),Point(120,90));
    initial[0].gradient.interior = 1;
    initial[0].gradient.middle[0] = ColorStop(60,0xeeda20,75);
    initial[2].loop.box(Point(300,120),Point(500,320),true);
    initial[2].group = initial[2].name;
    initial[1].pressure.levels[3] = 35;
    initial[1].style.width = 26;
    initial[1].taperFrom = 0.125;
    initial[3].coat = 1;
    e.load(initial[0..4]);
    if (!e.selectId(initial[2].id) || e.pasteAppearance(initial[0]) != R.changed) return 155;
    auto expected = initial[2];
    expected.style = initial[0].style;
    expected.gradient = initial[0].gradient;
    expected.gradient.start = Point(350,160);
    expected.gradient.end = Point(500,320);
    const rev = e.revision();
    if (e.strokes[2] != expected || e.strokes[0] != initial[0] ||
        e.pasteAppearance(initial[0]) != R.same || e.revision() != rev) return 156;
    e.undo();
    if (!sameInitial(4) || e.selected != 2 || !e.toggleMember(3) ||
        e.pasteAppearance(initial[0]) != R.kind || !sameInitial(4) || !e.canRedo()) return 157;
    if (!e.selectId(initial[3].id) || e.pasteAppearance(initial[1]) != R.changed) return 158;
    expected = initial[3];
    expected.style = initial[1].style;
    expected.pressure = initial[1].pressure;
    expected.taperFrom = initial[1].taperFrom;
    if (e.strokes[3] != expected || e.canRedo()) return 159;
    e.undo();
    if (!sameInitial(4)) return 160;
    e.strokes[3].maskFor = 7;
    if (e.pasteAppearance(initial[1]) != R.invalid || e.dirty()) return 161;
    e.load(initial[0..4]);
    auto excessive = initial[0];
    excessive.gradient.end.x = 90000;
    if (!e.selectId(initial[2].id) || e.pasteAppearance(excessive) != R.range ||
        !sameInitial(4) || e.canUndo()) return 162;
    return 0;
}

private int axisMoves()
{
    init();
    initial[0].gradient = Gradient(FillKind.linear,0x446644,Point(90,110),Point(145,135));
    e.load(initial[0..8]);
    if (!e.toggleMember(0) || !e.toggleMember(1) ||
        !e.press(v,Point(120,150),false,false) || e.part != Part.body) return 144;
    const cursor = Point(230,190);
    e.move(v,cursor,true);
    if (e.strokes[1].a != Point(360,110) || e.strokes[0].gradient.start != Point(200,110) ||
        e.strokes[0].loop.nodes[0].anchor != Point(230,90)) return 145;
    if (!e.shiftPreview(v,cursor,false) || e.strokes[1].a != Point(360,150) ||
        !e.shiftPreview(v,cursor,true) || e.strokes[1].a != Point(360,110)) return 146;
    e.move(v,Point(50,-180),true);
    if (e.strokes[0].loop.nodes[0].anchor != Point(120,0) || e.strokes[1].a != Point(250,20) ||
        e.strokes[0].gradient.start != Point(90,20)) return 147;
    e.finish();
    e.undo();
    if (!sameInitial() || !pair(0,1) || e.dirty() || e.canUndo()) return 148;
    e.redo();
    if (e.strokes[1].b != Point(350,100)) return 149;
    e.undo();
    if (!e.selectId(initial[1].id) || !e.press(v,initial[1].a,false,false) || e.part != Part.start) return 150;
    e.move(v,Point(260,175),true);
    if (e.strokes[1].a != Point(250,175) ||
        e.strokes[1].h1 != plus(initial[1].h1,Point(0,65)) || e.strokes[1].b != initial[1].b) return 151;
    e.cancel();
    if (!sameInitial() || !e.selectId(initial[0].id) || !e.press(v,Point(120,90),false,false) ||
        e.part != Part.vertex) return 152;
    e.move(v,Point(150,120),true);
    const n = e.strokes[0].loop.nodes[0], old = initial[0].loop.nodes[0];
    if (n.anchor != Point(150,90) || n.incoming != plus(old.incoming,Point(30,0)) ||
        n.outgoing != plus(old.outgoing,Point(30,0)) || e.strokes[0].gradient != initial[0].gradient) return 153;
    e.cancel();
    if (!sameInitial() || e.shiftPreview(v,cursor,true)) return 154;
    return 0;
}

private int moving()
{
    init();
    e.toggleMember(0);
    e.toggleMember(1);
    const originalBox = e.selectionBounds();
    if (originalBox.left != 70 || originalBox.right != 350 || originalBox.top != 90 || originalBox.bottom != 210) return 18;
    if (!e.press(v,Point(120,150),false,false) || e.part != Part.body) return 19;
    e.move(v,Point(-90,140));
    if (e.strokes[0].loop.nodes[0].anchor != Point(50,80) ||
        e.strokes[1].a != Point(180,100) || e.strokes[2] != initial[2]) return 20;
    e.cancel();
    if (!sameInitial() || !pair(0,1)) return 21;
    if (!e.press(v,Point(120,150),false,false)) return 22;
    e.move(v,Point(240,390));
    e.finish();
    if (!e.dirty() || e.strokes[1].b != Point(470,430)) return 23;
    e.undo();
    if (!sameInitial() || !pair(0,1) || e.canUndo()) return 24;
    e.redo();
    if (!pair(0,1) || e.strokes[1].b != Point(470,430)) return 25;
    e.undo();
    if (!e.nudge(Point(10,1)) || e.strokes[0].loop.nodes[0].anchor != Point(130,91) ||
        e.strokes[1].a != Point(260,111)) return 26;
    e.undo();
    if (e.nudge(Point(1300,0)) || !sameInitial()) return 27;
    if (!e.transformObject(-1,1,0) || e.strokes[1].a != Point(170,110) ||
        e.strokes[0].loop.nodes[0].anchor != Point(300,90)) return 28;
    e.undo();
    e.use(Tool.transformBox);
    const frame = e.frame(v), p = frame.handle(Grip.se);
    if (!e.press(v,p,false,false)) return 29;
    e.move(v,plus(p,Point(280,120)),true);
    if (e.strokes[1].b != Point(630,290) || e.strokes[0].loop.nodes[0].anchor != Point(170,90)) return 30;
    e.move(v,plus(p,Point(3000,4000)));
    if (e.strokes[1].b != Point(630,290) || !e.transformRejected()) return 31;
    e.finish();
    e.undo();
    if (!sameInitial() || !pair(0,1)) return 32;
    if (!e.press(v,frame.handle(Grip.rotate),false,false)) return 33;
    e.move(v,plus(frame.center,Point(160,0)),true);
    if (e.strokes[1].b != Point(170,290) || e.strokes[0].loop.nodes[0].anchor != Point(270,60)) return 34;
    e.cancel();
    if (!sameInitial() || !pair(0,1)) return 35;
    if (!frameSelection(e,v) || v.center != Point(210,150)) return 36;
    return 0;
}

private int changes()
{
    init();
    e.toggleMember(0);
    e.toggleMember(3);
    if (e.rename("Bad"w) || e.canClose() || e.refining()) return 37;
    e.setProfile(Profile.end);
    e.paint(Channel.stroke,0x6789ab);
    e.stepWidth(5);
    e.closePath();
    if (!sameInitial()) return 38;
    if (!e.duplicate() || e.count != 10 || !pair(4,5) ||
        e.strokes[4].id != 9 || e.strokes[5].id != 10 || e.strokes[6].id != 5 ||
        e.strokes[4].loop.nodes[0].anchor != Point(136,106) || e.strokes[5].a != Point(626,126)) return 39;
    if (!validName(e.strokes[4].label()) || !validName(e.strokes[5].label())) return 40;
    e.erase();
    if (e.selected >= 0 || e.count != 8) return 41;
    e.undo();
    if (e.count != 10 || !pair(4,5)) return 42;
    e.undo();
    if (!sameInitial() || !pair(0,3)) return 43;
    e.redo();
    if (!pair(4,5)) return 44;
    e.undo();
    foreach (lock; [false,true])
    {
        if (!e.toggleSelectedState(lock) || e.selectionCount() != 0 ||
            e.strokes[0].editable() || e.strokes[3].editable()) return 45;
        e.undo();
        if (!pair(0,3) || !sameInitial()) return 46;
    }
    if (!e.toggleState(3,true) || e.selectionCount() != 1 || e.selected != 0) return 47;
    e.undo();
    if (!sameInitial()) return 48;
    e.selectAll();
    foreach (i; 0 .. 8) next[i] = initial[7-i];
    next[3].locked = true;
    next[7].hidden = true;
    e.accept(next[0..8]);
    if (e.selectionCount() != 6 || e.selected != 0 || e.selectedAt(3) || e.selectedAt(7)) return 49;
    e.undo();
    if (e.selectionCount() != 8 || e.selected != 7) return 50;
    e.redo();
    if (e.selectionCount() != 6 || e.selected != 0) return 51;
    init(maxCurves);
    e.selectAll();
    if (e.duplicate() || !e.full || !sameInitial(maxCurves)) return 52;
    e.erase();
    if (e.count || e.selected >= 0) return 53;
    e.undo();
    if (!sameInitial(maxCurves) || e.selectionCount() != maxCurves) return 54;
    return 0;
}

private int ordering()
{
    foreach (bits; 1 .. 256) foreach (direction; [-1,1]) foreach (all; [false,true])
    {
        init();
        int n;
        foreach (i; 0 .. 8) if (bits & (1<<i)) { e.toggleMember(i); ++n; }
        const possible = e.stepPossible(direction);
        if (e.stepOrder(direction,all) != possible) return 55;
        int previous = -1, previousOther = -1, found;
        foreach (i; 0 .. 8)
        {
            const original = cast(int)e.strokes[i].id-1;
            const selected = (bits & (1<<original)) != 0;
            if (e.selectedAt(i) != selected) return 56;
            if (selected)
            {
                if (original <= previous) return 57;
                const end = direction > 0 ? 8-n+found : found;
                const expected = all ? end : original == end ? original : original+direction;
                if (i != expected) return 58;
                previous = original;
                ++found;
            }
            else
            {
                if (original <= previousOther) return 59;
                previousOther = original;
            }
        }
        if (n != found || possible != e.dirty()) return 60;
        e.undo();
        if (!sameInitial() || e.selectionCount() != n || e.canUndo()) return 61;
        foreach (i; 0 .. 8)
            if (e.selectedAt(i) != ((bits & (1<<i)) != 0)) return 62;
    }
    return 0;
}

private int restoreChecks()
{
    init(3);
    initial[0].gradient = Gradient(FillKind.radial,0x333333,Point(90,110),Point(190,130));
    initial[0].style.paint.fillOpacity = 58;
    initial[1].style.width = 18;
    initial[1].style.profile = Profile.end;
    initial[1].style.paint.strokeOpacity = 67;
    e.load(initial[0..3]);
    // The reference has different paint and the reverse order.
    next[0] = initial[1];
    next[1] = initial[0];
    next[0].span(Point(260,152),Point(350,253));
    next[0].h2 = Point(370,290);
    next[0].style = Style.init;
    next[1].loop.nodes[0].shift(Point(0,20));
    next[1].gradient = Gradient.init;
    next[1].style.paint.fill = 0xff00ff;
    immutable int[2] selected = [0,1];
    const rev = e.revision();
    if (e.restorePaths(next[0..2],Page.init) != PathRestore.invalid || !e.selectRows(selected[],0) ||
        e.restorePaths(next[1..2],Page.init) != PathRestore.missing) return 70;
    const line = next[0];
    next[0].hidden = true;
    if (e.restorePaths(next[0..2],Page.init) != PathRestore.protectedArt) return 71;
    next[0] = line;
    next[0].maskFor = 1;
    if (e.restorePaths(next[0..2],Page.init) != PathRestore.protectedArt) return 72;
    next[0] = line;
    next[0].loop = next[1].loop;
    if (e.restorePaths(next[0..2],Page.init) != PathRestore.kind) return 73;
    next[0] = line;
    next[0].b.x = 1700;
    if (e.restorePaths(next[0..2],Page(3200,2000)) != PathRestore.bounds) return 74;
    next[0] = line;
    e.strokes[1].locked = true;
    if (e.restorePaths(next[0..2],Page.init) != PathRestore.protectedArt) return 75;
    e.strokes[1] = initial[1];
    if (!sameInitial(3) || e.canUndo() || !pair(0,1) || e.revision() != rev) return 76;
    if (e.restorePaths(next[0..2],Page.init) != PathRestore.restored || !e.dirty() || !pair(0,1) ||
        e.selected != 0 || !e.canUndo()) return 77;
    auto shape = initial[0];
    shape.loop = next[1].loop;
    auto open = initial[1];
    open.a = line.a; open.h1 = line.h1; open.h2 = line.h2; open.b = line.b;
    if (e.strokes[0] != shape || e.strokes[1] != open || e.strokes[2] != initial[2] ||
        next[0] != line || next[1].gradient.active()) return 78;
    const restored = e.revision();
    if (e.restorePaths(next[0..2],Page.init) != PathRestore.same || e.revision() != restored) return 79;
    e.undo();
    if (!sameInitial(3) || !pair(0,1) || e.canUndo() || !e.canRedo()) return 80;
    e.redo();
    if (e.strokes[0] != shape || e.strokes[1] != open || !pair(0,1)) return 81;
    return 0;
}

private int objectAlignment()
{
    alias A = ObjectAlignment;
    init(4);
    initial[0].loop.box(Point(400,260),Point(640,420),true);
    initial[1].a = Point(40,60);
    initial[1].b = Point(120,60);
    initial[1].h1 = Point(40,220);
    initial[1].h2 = Point(120,220);
    initial[2].loop.box(Point(200,140),Point(260,200),true);
    initial[2].style.paint.solid = true;
    initial[2].gradient = Gradient(FillKind.radial,0x345678,Point(230,170),Point(260,170));
    const int[3] picked = [1,2,0];
    const Point[7] expected = [Point(200,0),Point(290,0),Point(380,0),Point(0,120),Point(0,170),
                               Point(0,220),Point(290,170)];
    foreach (i, ref offset; expected)
    {
        const target = cast(A)(i+1);
        e.load(initial[0..4]);
        if (!e.selectRows(picked[]) || e.selected != 0 ||
            e.alignToPrimary(target) != AlignResult.moved || !e.dirty()) return 120;
        const pupil = &e.strokes[2];
        if (e.strokes[0] != initial[0] || e.strokes[3] != initial[3] ||
            e.selectionCount() != 3 || e.selected != 0 ||
            boundsOf(*pupil).center() != plus(Point(230,170),offset) ||
            pupil.gradient.start != plus(Point(230,170),offset) ||
            pupil.gradient.end != plus(Point(260,170),offset)) return 121;
        const curve = &e.strokes[1];
        if (target == A.center && (boundsOf(*curve).center() != Point(520,340) ||
            curve.a != Point(480,280) || curve.h1 != Point(480,440))) return 122;
        const rev = e.revision();
        if (e.alignToPrimary(target) != AlignResult.unchanged || e.revision() != rev) return 123;
        e.undo();
        if (!sameInitial(4) || e.canUndo() || !e.canRedo() || e.selected != 0) return 124;
        e.redo();
        if (e.strokes[0] != initial[0] || boundsOf(e.strokes[2]).center() != plus(Point(230,170),offset)) return 125;
    }
    // A long last path would cross the left edge. Earlier paths must stay put.
    initial[3].span(Point(0,100),Point(1500,100));
    e.load(initial[0..4]);
    const int[4] all = [1,2,3,0];
    if (!e.selectRows(all[]) || e.alignToPrimary(A.center) != AlignResult.outside ||
        !sameInitial(4) || e.canUndo()) return 126;
    e.strokes[3].locked = true;
    if (e.alignToPrimary(A.top) != AlignResult.invalid || e.strokes[1] != initial[1] || e.canUndo()) return 127;
    e.strokes[3] = initial[3];
    e.strokes[2].maskFor = 1;
    if (e.alignToPrimary(A.left) != AlignResult.invalid || e.strokes[1] != initial[1] || e.dirty()) return 128;
    return 0;
}

private int dimensionChecks()
{
    alias D = SelectionSize;
    init(3);
    initial[0].loop.box(Point(100,100),Point(200,200),false);
    initial[0].style.paint.solid = true;
    initial[0].gradient = Gradient(FillKind.linear,0x345678,Point(120,130),Point(160,170));
    initial[1].span(Point(300,120),Point(500,300));
    e.load(initial[0..3]);
    const int[2] rows = [0,1];
    if (!e.selectRows(rows[]) || !e.beginSizePreview() || !e.busy() || e.beginSizePreview() ||
        e.beginPaintPreview() || e.scene() != initial[0..3]) return 160;
    const rev = e.revision();
    if (e.previewSize(D(200,0)) != AlignResult.moved || e.scene()[0].gradient.start != Point(210,165) ||
        e.scene()[1].b != Point(400,250) || e.scene()[2] != initial[2] || e.dirty() || e.canUndo()) return 161;
    if (e.previewSize(D(0,175)) != AlignResult.moved || e.scene()[1].b != Point(475,287.5) ||
        e.scene()[0].gradient.start != Point(142.5,138.75) || e.revision() != rev) return 162;
    if (e.previewSize(D(400,200)) != AlignResult.unchanged || e.scene() != initial[0..3] ||
        e.previewSize(D(0,0)) != AlignResult.invalid || e.previewSize(D(3201,100)) != AlignResult.invalid ||
        e.previewSize(D(900,200)) != AlignResult.outside || e.scene() != initial[0..3] ||
        e.finishSizePreview(true) || e.busy() || !sameInitial(3)) return 163;
    if (!e.beginSizePreview() || e.previewSize(D(200,160)) != AlignResult.moved ||
        e.finishSizePreview(false) || !sameInitial(3) || e.canUndo() || e.revision() != rev) return 164;
    if (!e.beginSizePreview() || e.previewSize(D(200,160)) != AlignResult.moved ||
        !e.finishSizePreview(true) || !e.dirty() || e.selected != 1 || e.selectionCount() != 2 ||
        e.strokes[0].gradient.start != Point(210,144) || e.strokes[0].style != initial[0].style ||
        e.strokes[1].b != Point(400,280) || e.strokes[2] != initial[2] ||
        e.selectionBounds().center() != Point(300,200)) return 165;
    e.undo();
    if (!sameInitial(3) || e.canUndo() || !e.canRedo()) return 166;
    e.redo();
    if (e.selectionBounds().width() != 200 || e.selectionBounds().height() != 160) return 167;
    initial[1].span(Point(300,120),Point(500,120));
    e.load(initial[0..3]);
    e.selected = 1;
    if (!e.beginSizePreview() || e.previewSize(D(0,30)) != AlignResult.degenerate ||
        e.previewSize(D(100,0)) != AlignResult.moved || !e.finishSizePreview(true) ||
        e.strokes[1].a != Point(350,120) || e.strokes[1].b != Point(450,120)) return 168;
    e.undo();
    if (!sameInitial(3)) return 169;
    e.strokes[1].locked = true;
    if (e.beginSizePreview()) return 170;
    e.strokes[1] = initial[1];
    e.strokes[1].maskFor = 1;
    if (e.beginSizePreview()) return 171;
    return 0;
}

private int matchingChecks()
{
    alias D = SizeMatch;
    init(4);
    initial[0].loop.box(Point(400,260),Point(640,420),false);
    initial[1].a = Point(160,160);
    initial[1].b = Point(240,160);
    initial[1].h1 = Point(160,320);
    initial[1].h2 = Point(240,320);
    initial[2].loop.box(Point(200,140),Point(260,200),true);
    initial[2].style.paint.solid = true;
    initial[2].gradient = Gradient(FillKind.radial,0x345678,Point(230,170),Point(260,170));
    const int[3] picked = [1,2,0];
    foreach (dim; [D.width,D.height,D.both])
    {
        e.load(initial[0..4]);
        if (!e.selectRows(picked[]) || e.matchSize(dim) != AlignResult.moved || !e.dirty()) return 150;
        const b = boundsOf(e.strokes[1]);
        const g = boundsOf(e.strokes[2]);
        if (b.center() != Point(200,220) || g.center() != Point(230,170) ||
            b.width() != (dim == D.height ? 80 : 240) || g.width() != (dim == D.height ? 60 : 240) ||
            b.height() != (dim == D.width ? 120 : 160) || g.height() != (dim == D.width ? 60 : 160) ||
            e.strokes[0] != initial[0] || e.strokes[3] != initial[3] || e.selected != 0 ||
            e.selectionCount() != 3 || e.strokes[2].style != initial[2].style ||
            e.strokes[2].gradient.start != Point(230,170) ||
            e.strokes[2].gradient.end != Point(dim == D.height ? 260 : 350,170)) return 151;
        const rev = e.revision();
        if (e.matchSize(dim) != AlignResult.unchanged || e.revision() != rev) return 152;
        e.undo();
        if (!sameInitial(4) || e.canUndo() || !e.canRedo() || e.selected != 0) return 153;
        e.redo();
        if (!e.dirty() || boundsOf(e.strokes[1]) != b || boundsOf(e.strokes[2]) != g) return 154;
    }
    const int[4] all = [2,3,1,0];
    initial[3].span(Point(10,100),Point(110,100));
    e.load(initial[0..4]);
    if (!e.selectRows(all[]) || e.matchSize(D.width) != AlignResult.outside ||
        e.matchSize(D.both) != AlignResult.degenerate || !sameInitial(4) || e.canUndo()) return 155;
    initial[3].span(Point(600,180),Point(601,200));
    e.load(initial[0..4]);
    if (!e.selectRows(all[]) || e.matchSize(D.width) != AlignResult.outside ||
        !sameInitial(4) || e.canUndo()) return 156;
    e.strokes[3].locked = true;
    if (e.matchSize(D.both) != AlignResult.invalid || e.strokes[1] != initial[1] || e.canUndo()) return 157;
    e.strokes[3] = initial[3];
    e.strokes[2].maskFor = 1;
    if (e.matchSize(D.height) != AlignResult.invalid || e.strokes[1] != initial[1] || e.dirty()) return 158;
    Mapping exact;
    exact.pivot = Point(500,500);
    exact.sy = 3;
    if (exact.map(Point(0.1,100)).x != 0.1) return 159;
    return 0;
}

private int spacingChecks()
{
    alias S = ObjectSpacing;
    init(5);
    const Point[4] centers = [Point(710,230),Point(100,50),Point(202.5,360),Point(364,90.5)];
    foreach (i; 0 .. 4)
    {
        auto s = &initial[i];
        *s = Stroke.init;
        s.id = cast(uint)(i+1);
        s.defaultName();
        const half = Point(12+i*4,10+i*3);
        s.loop.box(minus(centers[i],half),plus(centers[i],half),false);
        s.style.paint.solid = true;
        s.gradient = Gradient(FillKind.linear,0x597599,centers[i],plus(centers[i],Point(5,6)));
    }
    const int[4] order = [3,0,2,1];
    foreach (horizontal; [true,false])
    {
        const axis = horizontal ? S.horizontal : S.vertical;
        e.load(initial[0..5]);
        if (!e.selectRows(order[]) || e.distribute(axis) != AlignResult.moved ||
            e.selectionCount() != 4 || e.selected != 1 || e.strokes[4] != initial[4]) return 130;
        const int[4] across = [3,0,1,2], down = [2,0,3,1];
        foreach (i; 0 .. 4)
        {
            const rank = horizontal ? across[i] : down[i];
            const expected = horizontal ? Point(100+610.0*rank/3,centers[i].y) :
                                          Point(centers[i].x,50+310.0*rank/3);
            auto moved = &e.strokes[i];
            if (length(minus(boundsOf(*moved).center(),expected)) > 1e-8 ||
                length(minus(moved.gradient.start,expected)) > 1e-8 ||
                length(minus(moved.gradient.end,plus(expected,Point(5,6)))) > 1e-8 ||
                ((rank == 0 || rank == 3) && *moved != initial[i])) return 131;
        }
        const rev = e.revision();
        if (e.distribute(axis) != AlignResult.unchanged || e.revision() != rev) return 132;
        e.undo();
        if (!sameInitial(5) || e.canUndo() || !e.canRedo() || e.selected != 1) return 133;
        e.redo();
        if (!e.dirty() || e.strokes[4] != initial[4]) return 134;
    }
    foreach (horizontal; [true,false])
    {
        const axis = horizontal ? S.horizontalGaps : S.verticalGaps;
        e.load(initial[0..5]);
        if (!e.selectRows(order[]) || e.distribute(axis) != AlignResult.moved ||
            e.selectionCount() != 4 || e.selected != 1 || e.strokes[4] != initial[4]) return 138;
        const int[4] across = [1,2,3,0], down = [1,3,0,2];
        const indices = horizontal ? across[] : down[];
        const gap = horizontal ? 494.0/3 : 223.0/3;
        foreach (j; 1 .. 4)
        {
            const previous = boundsOf(e.strokes[indices[j-1]]);
            auto s = &e.strokes[indices[j]];
            const current = boundsOf(*s);
            const distance = horizontal ? current.left-previous.right : current.top-previous.bottom;
            if (!(distance >= gap-1e-8 && distance <= gap+1e-8) ||
                length(minus(current.center(),s.gradient.start)) > 1e-8 ||
                (horizontal ? current.center().y != centers[indices[j]].y :
                              current.center().x != centers[indices[j]].x)) return 139;
        }
        const rev = e.revision();
        if (e.strokes[indices[0]] != initial[indices[0]] || e.strokes[indices[3]] != initial[indices[3]] ||
            e.distribute(axis) != AlignResult.unchanged || e.revision() != rev) return 140;
        e.undo();
        if (!sameInitial(5) || e.canUndo()) return 141;
    }
    // A tie for the first center is broken by drawing order, independent of picks.
    initial[0].loop.box(Point(80,160),Point(120,200),false);
    e.load(initial[0..3]);
    const int[3] reverse = [2,1,0];
    if (!e.selectRows(reverse[]) || e.distribute(S.horizontal) != AlignResult.moved ||
        e.strokes[0] != initial[0] || e.strokes[2] != initial[2] ||
        boundsOf(e.strokes[1]).center() != Point(151.25,50)) return 135;
    initial[2].loop.box(Point(0,200),Point(1000,280),false);
    initial[3].loop.box(Point(540,80),Point(560,120),false);
    e.load(initial[0..4]);
    if (!e.selectAll() || e.distribute(S.horizontal) != AlignResult.outside || !sameInitial(4) ||
        e.canUndo()) return 136;
    if (e.distribute(S.horizontalGaps) != AlignResult.crowded || !sameInitial(4) || e.canUndo()) return 142;
    e.strokes[2].locked = true;
    if (e.distribute(S.vertical) != AlignResult.invalid || e.strokes[1] != initial[1] || e.dirty()) return 137;
    // Exactly enough room is valid, including touching neighboring edges.
    initial[0].loop.box(Point(20,30),Point(40,70),false);
    initial[1].loop.box(Point(44,30),Point(74,70),false);
    initial[2].loop.box(Point(70,30),Point(88,70),false);
    e.load(initial[0..3]);
    if (!e.selectAll() || e.distribute(S.horizontalGaps) != AlignResult.moved ||
        boundsOf(e.strokes[1]).left != 40 || boundsOf(e.strokes[1]).right != 70) return 143;
    return 0;
}

extern(C) void selectionTestEntry()
{
    auto code = choosing();
    if (!code) code = moving();
    if (!code) code = axisMoves();
    if (!code) code = transferAppearance();
    if (!code) code = changes();
    if (!code) code = ordering();
    if (!code) code = restoreChecks();
    if (!code) code = objectAlignment();
    if (!code) code = dimensionChecks();
    if (!code) code = matchingChecks();
    if (!code) code = spacingChecks();
    ExitProcess(code);
}
