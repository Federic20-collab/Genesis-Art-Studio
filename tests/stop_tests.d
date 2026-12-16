// SPDX-License-Identifier: 0BSD
module stop_tests;

import studio.curves;
import studio.editor;
import studio.palette;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke sample;

private int runTests()
{
    auto g = Gradient(FillKind.linear,0xffffff,Point(100,200),Point(400,200));
    if (g.extended() || g.count() != 2 || !g.valid()) return 1;
    g.startOpacity = 0;
    if (g.insert(50,0) != 1 || g.at(1,0) != ColorStop(50,0x808080,50)) return 2;
    if (g.insert(20,0) != 1 || g.insert(50,0) >= 0 || g.insert(100,0) >= 0 || g.insert(0,0) >= 0) return 3;
    g.moveStop(1,75);
    if (g.middle[0].position != 49) return 4;
    g.moveStop(2,0);
    if (g.middle[1].position != 50 || !g.remove(1) || g.remove(0) || g.remove(2)) return 5;
    g.moveStop(1,29);
    const original = g;
    uint first;
    g.reverse(first);
    if (g.middle[0].position != 71 || first != 0xffffff || g.endOpacity || g.startOpacity != 100) return 6;
    g.reverse(first);
    if (first || g != original) return 7;
    if (!g.remove(1) || !g.valid() || g.interior || g.middle[0] != ColorStop.init) return 8;
    g.kind = FillKind.radial;
    g.endOpacity = 0;
    if (g.visibleAt(Point(200,200))) return 9;
    if (g.insert(50,0) != 1) return 10;
    g.setAlpha(1,100);
    if (g.visibleAt(g.start) || g.visibleAt(Point(100,520)) || !g.visibleAt(Point(100,350))) return 11;

    View v;
    v.resize(1600,1000,0,1.0);
    v.actualSize();
    sample.id = 1;
    sample.loop.box(Point(100,100),Point(500,500),false);
    sample.defaultName();
    sample.style.paint.fill = 0;
    sample.style.paint.fillOpacity = 65;
    sample.style.paint.outline = false;
    sample.gradient = Gradient(FillKind.linear,0xffffff,Point(200,300),Point(400,300));
    e.load((&sample)[0..1]);
    e.selectId(1);
    e.toggleGradient();
    auto s = &e.strokes[0];
    if (!e.editingGradient() || e.stopIndex() != 1 || e.dirty()) return 12;
    if (!e.beginStrip(50,3)) return 13;
    e.moveStrip(40);
    if (e.currentStop() != ColorStop(40,0x808080,100) || !e.busy()) return 14;
    e.cancel();
    if (*s != sample || e.dirty() || e.canUndo()) return 15;
    if (!e.beginStrip(50,3)) return 16;
    e.moveStrip(60);
    e.moveStrip(40);
    e.finish();
    if (!e.innerStop() || s.gradient.middle[0].position != 40) return 17;
    e.undo(); e.syncGradient();
    if (*s != sample || e.dirty() || e.canUndo()) return 18;
    e.redo(); e.syncGradient();
    e.selectStop(1);
    e.colorStop(0x33cccc);
    e.stepOpacity(Channel.fill,-70);
    if (e.shownOpacity(Channel.fill) != 30 || e.currentStop().rgb != 0x33cccc ||
        e.pen.paint.fillOpacity != 65 || e.pen != sample.style || s.style != sample.style) return 19;
    e.beginOpacity(Channel.fill);
    e.previewOpacity(77);
    e.cancel();
    if (e.shownOpacity(Channel.fill) != 30) return 20;
    if (!e.press(v,Point(280,300),false,false) || e.part != Part.stopCanvas) return 21;
    e.move(v,Point(330,350)); e.finish();
    if (e.currentStop().position != 65 || s.gradient.start != sample.gradient.start) return 22;
    e.nudgeStop(1);
    e.swapStops();
    if (e.currentStop() != ColorStop(34,0x33cccc,30) || s.style.paint.fill != 0xffffff) return 23;
    e.setGradient(FillKind.radial);
    if (e.currentStop().position != 34 || e.shownOpacity(Channel.fill) != 30) return 24;
    e.deleteStop();
    if (s.gradient.count() != 2 || e.innerStop() || s.gradient.extended()) return 25;
    e.undo(); e.syncGradient();
    if (s.gradient.count() != 3 || e.currentStop().position != 34) return 26;
    while (s.gradient.count() < maxStops) if (!e.addStop()) return 27;
    if (e.addStop() || !s.gradient.valid()) return 28;
    e.selectStop(0);
    e.deleteStop();
    if (s.gradient.count() != maxStops) return 29;
    foreach (i; 0 .. maxStops) { e.selectStop(i); e.stepOpacity(Channel.fill,-100); }
    if (e.pick(v,Point(310,320)) != -1) return 30;
    e.selectStop(0);
    e.stepOpacity(Channel.fill,100);
    if (e.pick(v,Point(300,300)) != 0 || e.pick(v,Point(451,410)) != -1) return 31;
    const before = *s;
    if (!e.toggleState(0,true)) return 32;
    e.syncGradient();
    if (e.editingGradient() || e.addStop()) return 33;
    e.undo();
    if (*s != before) return 34;
    return 0;
}

private int reverseSetChecks()
{
    static __gshared Stroke[3] set;
    foreach (i; 0 .. 3)
    {
        auto s = &set[i];
        s.id = i+1;
        s.defaultName();
        s.loop.box(Point(20,40),Point(260,300),false);
        s.style.paint.fill = 0x112233;
        s.style.paint.solid = true;
        s.style.paint.fillOpacity = 72;
        if (i == 2) continue;
        s.gradient = Gradient(i ? FillKind.radial : FillKind.linear,0xaabbcc,Point(90,110),Point(190,130));
        s.gradient.startOpacity = 15;
        s.gradient.endOpacity = 95;
        s.gradient.interior = 2;
        s.gradient.middle[0] = ColorStop(17,0x336699,35);
        s.gradient.middle[1] = ColorStop(63,0x00aabb,80);
    }
    e.load(set[]);
    if (e.reverseSelection() || !e.selectAll() || e.reverseSelection() || e.dirty() || e.canUndo() ||
        e.strokes[0..3] != set[]) return 40;
    if (!e.toggleMember(2) || !e.reverseSelection() || e.strokes[2] != set[2] || e.selectionCount() != 2) return 41;
    foreach (i; 0 .. 2)
    {
        const s = &e.strokes[i];
        if (s.gradient.kind != set[i].gradient.kind || s.gradient.start != set[i].gradient.start ||
            s.gradient.end != set[i].gradient.end || s.style.paint.fillOpacity != 72 ||
            s.style.paint.fill != 0xaabbcc || s.gradient.endColor != 0x112233 ||
            s.gradient.startOpacity != 95 || s.gradient.endOpacity != 15 ||
            s.gradient.middle[0] != ColorStop(37,0x00aabb,80) ||
            s.gradient.middle[1] != ColorStop(83,0x336699,35)) return 42;
    }
    e.undo();
    if (e.dirty() || e.canUndo() || e.strokes[0..3] != set[] || e.selectionCount() != 2) return 43;
    e.redo();
    if (!e.reverseSelection() || e.strokes[0..3] != set[]) return 44;
    e.strokes[0].locked = true;
    if (e.canReverseSelection() || e.reverseSelection() || e.strokes[1] != set[1]) return 45;
    set[0].gradient = Gradient(FillKind.linear,0x112233,Point(20,30),Point(90,90));
    e.load(set[]);
    if (!e.selectId(1) || !e.reverseSelection() || e.dirty() || e.canUndo()) return 46;
    set[0].style.paint.fillOpacity = 39;
    set[1].style.paint.fill = 0xffaa01;
    e.load(set[]);
    if (!e.selectId(1) || e.matchSelectionStops() || !e.selectAll() || e.matchSelectionStops() ||
        e.canUndo() || !e.toggleMember(2) || e.selected != 1 || !e.matchSelectionStops()) return 47;
    const dest = e.strokes[0];
    if (dest.style.paint.fill != 0xffaa01 || dest.style.paint.fillOpacity != 39 ||
        dest.gradient.kind != FillKind.linear || dest.gradient.start != Point(20,30) ||
        dest.gradient.end != Point(90,90) || dest.gradient.middle != set[1].gradient.middle ||
        dest.gradient.endOpacity != 95 || dest.gradient.startOpacity != 15 ||
        e.strokes[1] != set[1] || e.strokes[2] != set[2] || e.selected != 1) return 48;
    const rev = e.revision();
    if (!e.matchSelectionStops() || e.revision() != rev) return 49;
    e.undo();
    if (e.strokes[0..3] != set[] || e.dirty() || e.canUndo() || e.selectionCount() != 2) return 50;
    e.strokes[0].hidden = true;
    if (e.matchSelectionStops() || e.dirty()) return 51;
    return 0;
}

private int toneChecks()
{
    import studio.selection : Tone, HueShift, Saturation;
    static __gshared Stroke[4] set;
    foreach (i, ref s; set)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.style.paint = Paint(0x204060,0xa06020,true,true,60,74);
        if (i == 3)
        {
            s.span(Point(90,80),Point(120,130));
            continue;
        }
        s.loop.box(Point(20,40),Point(260,300),false);
        if (i == 2) { s.style.paint.outline = false; continue; }
        s.gradient = Gradient(i ? FillKind.linear : FillKind.radial,0x112233,Point(90,110),Point(190,130));
        s.gradient.startOpacity = 10;
        s.gradient.endOpacity = 0;
        s.gradient.interior = 1;
        s.gradient.middle[0] = ColorStop(30,0x00aa55,82);
    }
    e.load(set[]);
    if (e.beginPaintPreview() || !e.selectAll() || !e.beginPaintPreview() || !e.busy()) return 60;
    const satRev = e.revision();
    if (!e.previewSaturation(Saturation(100,true,true)) || e.dirty() || e.canUndo()) return 112;
    foreach (i, ref s; e.scene())
    {
        auto expected = set[i];
        if (i != 2) expected.style.paint.stroke = 0x004080;
        if (i != 3) expected.style.paint.fill = 0xc06000;
        if (i < 2) expected.gradient.endColor = 0x002244;
        if (expected != s) return 113;
    }
    if (!e.previewSaturation(Saturation(-50,true,false)) || e.scene()[0].style.paint.stroke != 0x304050 ||
        e.scene()[0].style.paint.fill != 0xa06020 || e.scene()[2] != set[2]) return 114;
    foreach (bad; [Saturation(0,true,false),Saturation(101,true,false),Saturation(-101,true,true),Saturation(20,false,false)])
        if (e.previewSaturation(bad) || e.scene() != set[]) return 115;
    if (!e.previewSaturation(Saturation(-100,false,true)) ||
        e.scene()[1].style.paint.fill != 0x606060 || e.scene()[1].gradient.middle[0] != ColorStop(30,0x555555,82) ||
        e.finishPaintPreview(false) || e.scene() != set[] || e.dirty() || e.revision() != satRev) return 116;
    if (!e.beginPaintPreview() || !e.previewSaturation(Saturation(50,false,true)) ||
        !e.finishPaintPreview(true) || e.scene()[0].style.paint.fill != 0xb06010 || e.selectionCount()!=4) return 117;
    e.undo();
    if (e.scene() != set[] || e.canUndo() || e.dirty()) return 118;
    e.load(set[]);
    if (!e.selectAll() || !e.beginPaintPreview()) return 119;
    const hueRev = e.revision();
    if (!e.previewHue(HueShift(120,true,true)) || e.dirty() || e.canUndo() ||
        e.strokes[0..4] != set[]) return 101;
    foreach (i, ref s; e.scene())
    {
        auto expected = set[i];
        if (i != 2) expected.style.paint.stroke = 0x602040;
        if (i != 3) expected.style.paint.fill = 0x20a060;
        if (i < 2)
        {
            expected.gradient.endColor = 0x331122;
            expected.gradient.middle[0].rgb = 0x5500aa;
        }
        if (expected != s) return 102;
    }
    if (!e.previewHue(HueShift(-120,false,true)) || e.scene()[0].style.paint.fill != 0x6020a0 ||
        e.scene()[0].style.paint.stroke != 0x204060 || e.scene()[3] != set[3]) return 103;
    foreach (bad; [HueShift(0,true,false),HueShift(-181,true,true),HueShift(181,true,true),HueShift(45,false,false)])
        if (e.previewHue(bad) || e.scene() != set[]) return 104;
    if (!e.previewHue(HueShift(180,true,true)) || e.finishPaintPreview(false) ||
        e.scene() != set[] || e.busy() || e.revision() != hueRev || e.dirty()) return 105;
    if (!e.beginPaintPreview() || !e.previewHue(HueShift(120,true,true)) || !e.finishPaintPreview(true) ||
        !e.dirty() || e.selectionCount() != 4 || e.scene()[1].gradient.middle[0].rgb != 0x5500aa) return 106;
    e.undo();
    if (e.scene() != set[] || e.dirty() || e.canUndo() || !e.canRedo()) return 107;
    e.redo();
    if (e.scene()[1].gradient.middle[0].rgb != 0x5500aa) return 108;

    e.load(set[]);
    if (!e.selectAll() || !e.beginPaintPreview()) return 109;
    const rev = e.revision();
    if (!e.previewTone(Tone(50,true,true)) || e.dirty() || e.canUndo() ||
        e.strokes[0..4] != set[] || e.beginPaintPreview()) return 61;
    foreach (i, ref s; e.scene())
    {
        auto expected = set[i];
        if (i != 2) expected.style.paint.stroke = 0x90a0b0;
        if (i != 3) expected.style.paint.fill = 0xd0b090;
        if (i < 2)
        {
            expected.gradient.endColor = 0x889199;
            expected.gradient.middle[0].rgb = 0x80d5aa;
        }
        if (expected != s) return 62;
    }
    if (!e.previewTone(Tone(-50,false,true)) || e.scene()[0].style.paint.fill != 0x503010 ||
        e.scene()[0].style.paint.stroke != 0x204060 || e.scene()[3] != set[3]) return 63;
    foreach (bad; [Tone(0,true,false),Tone(-101,true,true),Tone(101,true,true),Tone(50,false,false)])
        if (e.previewTone(bad) || e.scene() != set[]) return 64;
    if (!e.previewTone(Tone(-100,true,true)) || e.scene()[1].gradient.middle[0].rgb ||
        e.finishPaintPreview(false) || e.scene() != set[] || e.busy() || e.revision() != rev || e.dirty()) return 65;
    if (!e.beginPaintPreview() || !e.previewTone(Tone(-50,true,false)) || !e.finishPaintPreview(true) ||
        e.strokes[0].style.paint.stroke != 0x102030 || e.strokes[2] != set[2] ||
        e.strokes[3].style.paint.stroke != 0x102030 || e.selectionCount() != 4 ||
        e.pen.paint.stroke != 0x102030 || !e.dirty()) return 66;
    e.undo();
    if (e.dirty() || e.canUndo() || !e.canRedo() || e.selectionCount() != 4 || e.scene() != set[]) return 67;
    e.redo();
    if (!e.dirty() || e.strokes[1].style.paint.stroke != 0x102030) return 68;
    e.undo();
    e.strokes[1].locked = true;
    if (e.beginPaintPreview() || e.dirty() || e.strokes[0] != set[0]) return 69;
    e.load(set[]);
    if (!e.selectId(4) || !e.beginPaintPreview() || e.previewTone(Tone(15,false,true)) ||
        e.finishPaintPreview(true) || e.dirty()) return 70;
    e.strokes[3].maskFor = 1;
    if (e.beginPaintPreview()) return 71;
    e.load(set[]);
    if (!e.selectId(1) || !e.beginPaintPreview() || !e.previewTone(Tone(100,true,true)) ||
        !e.finishPaintPreview(true) || e.strokes[0].gradient.endColor != 0xffffff) return 72;
    const white = e.revision();
    if (!e.beginPaintPreview() || !e.previewTone(Tone(100,true,true)) || !e.finishPaintPreview(true) ||
        e.revision() != white) return 73;
    e.undo();
    if (e.dirty() || e.scene() != set[]) return 74;
    return 0;
}

private int colorSelectionChecks()
{
    static __gshared Stroke[11] items;
    foreach (i, ref s; items)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.loop.box(Point(20,40),Point(260,300),false);
        s.style.paint.fill = 0x112233;
    }
    items[1].style.paint.fillOpacity = 0;
    items[2].locked = true;
    items[3].hidden = true;
    items[4].style.paint.solid = false;
    items[5].maskFor = 1;
    items[6].layerHidden = true;
    items[7].layerLocked = true;
    items[8].style.paint.fill = 0x112234;
    items[8].style.paint.stroke = 0x112233;
    items[9].style.paint.fill = 0xabcdef;
    items[9].gradient = Gradient(FillKind.radial,0x112233,Point(90,110),Point(190,130));
    items[9].gradient.interior = 1;
    items[9].gradient.middle[0] = ColorStop(42,0x112233,0);
    items[10].style.paint.stroke = 0x112233;
    items[10].style.paint.outline = false;
    items[10].style.paint.fill = 0x654321;
    e.load(items[]);
    const rev = e.revision();
    if (!e.selectId(1) || !e.selectColor(Channel.fill,0x112233) || e.selectionCount() != 3 ||
        e.selected != 0 || !e.selectedAt(1) || !e.selectedAt(9)) return 75;
    if (e.selectColor(Channel.stroke,0x998877) || e.selectionCount() != 3 || e.selected != 0) return 76;
    if (!e.selectColor(Channel.stroke,0x112233) || e.selectionCount() != 1 || e.selected != 8) return 77;
    if (!e.selectColor(Channel.fill,0x112234) || e.selectionCount() != 1 || e.selected != 8 ||
        e.dirty() || e.canUndo() || e.revision() != rev || e.scene() != items[]) return 78;
    return 0;
}

private int replacementChecks()
{
    import studio.selection : ColorReplacement;
    uint rgb;
    if (!parseColorCode("#00aBff"w,rgb) || rgb != 0x00abff ||
        !parseColorCode("Ff00Aa"w,rgb) || rgb != 0xff00aa) return 79;
    const code = colorCode(0x00012a);
    if (code[0..7] != "#00012A"w || code[7] != 0) return 80;
    foreach (invalid; [""w,"#123"w,"#fffeeeff"w,"##aabbcc"w,"12345G"w," FF0000"w])
        if (parseColorCode(invalid,rgb)) return 81;
    static __gshared Stroke[5] set;
    foreach (i, ref s; set)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.style.paint = Paint(0xabcdef,0xabcdef,true,true,22,57);
        if (i == 3) s.span(Point(90,80),Point(120,130));
        else s.loop.box(Point(20,40),Point(260,300),false);
    }
    set[0].gradient = Gradient(FillKind.radial,0xabcdef,Point(90,110),Point(190,130));
    set[0].gradient.interior = 2;
    set[0].gradient.middle[0] = ColorStop(30,0xabcdef,0);
    set[0].gradient.middle[1] = ColorStop(70,0xabcdee,80);
    set[0].gradient.endOpacity = 10;
    set[1].style.paint.solid = false;
    set[2].style.paint.outline = false;
    e.load(set[]);
    immutable int[4] rows = [0,1,2,3];
    if (!e.selectRows(rows[],0) || !e.beginPaintPreview()) return 82;
    const rev = e.revision();
    auto change = ColorReplacement(Channel.fill,0xabcdef,0x112233);
    auto line = ColorReplacement(Channel.stroke,0xabcdef,0x001100);
    if (e.previewReplacement(line) != 3 || e.scene()[2] != set[2] ||
        e.scene()[3].style.paint.stroke != line.target || e.scene()[4] != set[4]) return 83;
    if (e.previewReplacement(change) != 2 || e.strokes[0..5] != set[] || e.dirty() || e.canUndo()) return 84;
    foreach (i, ref s; e.scene())
    {
        auto expected = set[i];
        if (i == 0 || i == 2) expected.style.paint.fill = change.target;
        if (i == 0) expected.gradient.endColor = expected.gradient.middle[0].rgb = change.target;
        if (s != expected) return 85;
    }
    foreach (bad; [ColorReplacement.init,ColorReplacement(Channel.fill,0xabcdef,0x1000000),
                   ColorReplacement(Channel.stroke,0xff0000,0x345678)])
        if (e.previewReplacement(bad) || e.scene() != set[]) return 86;
    if (!e.previewReplacement(line) || e.finishPaintPreview(false) ||
        e.scene() != set[] || e.dirty() || e.revision() != rev) return 87;
    if (!e.beginPaintPreview() || !e.previewReplacement(change) || !e.finishPaintPreview(true) ||
        !e.dirty() || e.selectionCount() != 4 || e.selected != 0 ||
        e.pen.paint.fill != change.target || e.strokes[0].gradient.middle[0].rgb != change.target) return 88;
    e.undo();
    if (e.scene() != set[] || e.dirty() || e.canUndo() || !e.canRedo() || e.selected != 0) return 89;
    e.redo();
    if (e.strokes[2].style.paint.fill != change.target || e.scene()[4] != set[4]) return 90;
    return 0;
}

private int hueChecks()
{
    import studio.selection : HueShift, Saturation;
    foreach (i, shift; [30,60,90,120,150,180,-150,-120,-90,-60,-30])
    {
        static immutable uint[11] expected = [0xff8000,0xffff00,0x80ff00,0x00ff00,0x00ff80,0x00ffff,
            0x0080ff,0x0000ff,0x8000ff,0xff00ff,0xff0080];
        Stroke s;
        s.style.paint = Paint(0xff0000,0x123456,true,true,15,40);
        if (!HueShift(shift,true,true).apply(s) || s.style.paint.stroke != expected[i] ||
            s.style.paint.fill != 0x123456) return 110;
    }
    foreach (n; 0u .. 256u)
    {
        Stroke s;
        s.style.paint = Paint(n*0x010101,0x123456,true,true,15,40);
        auto copy = s;
        if (!HueShift(-47,true,false).apply(s) || s != copy ||
            !Saturation(100,true,false).apply(s) || s != copy ||
            !Saturation(-100,true,false).apply(s) || s != copy) return 111;
    }
    return 0;
}

extern(C) void stopTestEntry()
{
    const result = runTests();
    if (result) ExitProcess(result);
    const reverse = reverseSetChecks();
    if (reverse) ExitProcess(reverse);
    const hue = hueChecks();
    if (hue) ExitProcess(hue);
    const tone = toneChecks();
    if (tone) ExitProcess(tone);
    const search = colorSelectionChecks();
    ExitProcess(search ? search : replacementChecks());
}
