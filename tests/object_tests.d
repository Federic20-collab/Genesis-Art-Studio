// SPDX-License-Identifier: CC0-1.0
module object_tests;

import studio.objects;
import studio.curves;
import studio.editor;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke[maxCurves] items;
private __gshared ObjectList list;
enum height = ObjectList.top+ObjectList.footer+4*ObjectList.row;

private void search(const(wchar)[] s)
{
    list.setQuery(s);
    list.sync(e,height);
}

private bool same(const(Stroke)[] expected)
{
    if (expected.length != e.count) return false;
    foreach (i, ref s; expected) if (s != e.strokes[i]) return false;
    return true;
}

private int runTests()
{
    foreach (i, ref s; items)
    {
        s.id = cast(uint)i+1;
        s.span(Point(130,100),Point(390,110));
        s.defaultName();
    }
    items[2].name[] = 0;
    items[2].name[0..11] = "Iris / Türk"w[];
    items[2].loop.box(Point(20,40),Point(1598,1000),true);
    e.load(items[0..17]);
    list.opened = true;
    search(""w);
    if (list.visible(0) != 16 || list.rows != 4 || list.count != 17 || list.visible(4) != -1) return 1;
    list.wheel(-60);
    if (list.first) return 2;
    list.wheel(-60);
    if (list.first != 3 || list.visible(3) != 10) return 3;
    list.scrollTo(1200);
    if (list.visible(3) != 0 || !list.choose(e,1) || e.tool != Tool.edit || e.dirty()) return 4;
    search("  TÜRK   IR  "w);
    if (list.count != 1 || list.visible(0) != 2 || list.visible(1) != -1) return 5;
    search("#1"w);
    if (list.count != 1 || list.visible(0) != 0) return 6;
    search("#3 iris"w);
    if (!list.step(e,1) || e.selected != 2 || e.dirty()) return 7;
    search("#4294967299"w);
    if (list.count || list.step(e,1)) return 8;
    search("#"w);
    if (list.count) return 9;
    search("curve 1"w);
    if (list.count != 9 || !list.step(e,-1) || e.selected != 0 || !list.step(e,1) || e.selected != 16) return 10;
    search(""w);
    if (!list.choose(e,2) || list.visible(3) != 2 || list.choose(e,-1) || list.choose(e,17)) return 11;
    if (!e.duplicate() || e.selected != 3 || !e.dirty() || e.count != 18) return 12;
    const c = &e.strokes[3];
    if (c.id != 18 || !validName(c.label()) || c.label().length != 15 || !c.closed()) return 13;
    foreach (i; 0 .. c.loop.count)
    {
        auto n = items[2].loop.nodes[i];
        n.shift(Point(2,0));
        if (n != c.loop.nodes[i]) return 14;
    }
    if (!e.arrange(0) || e.selected || e.find(18) != 0 || e.arrange(0) || e.arrange(18)) return 15;
    if (!e.arrange(17) || e.find(18) != 17 || e.strokes[2] != items[2]) return 16;
    e.undo(); e.undo();
    if (e.find(18) != 3) return 17;
    e.undo();
    if (e.dirty() || !same(items[0..17])) return 18;
    e.redo(); e.redo(); e.redo();
    if (e.find(18) != 17 || !e.dirty()) return 19;
    e.undo(); e.undo(); e.undo();

    // Every possible single move must survive a disk refresh and undo.
    foreach (from; 0 .. 17) foreach (to; 0 .. 17)
    {
        if (from == to) continue;
        e.load(items[0..17]);
        e.selectId(8);
        Stroke[17] incoming = void;
        incoming[] = items[0..17];
        moveTo(incoming[],from,to);
        e.accept(incoming[]);
        if (!same(incoming[]) || e.dirty() || e.strokes[e.selected].id != 8 || !e.canUndo()) return 20;
        e.undo();
        if (!same(items[0..17]) || !e.dirty()) return 21;
        e.redo();
        if (!same(incoming[]) || e.dirty()) return 22;
    }
    e.load(items[]);
    if (!e.selectId(3) || e.duplicate() || !e.full || e.dirty()) return 23;
    list.sync(e,height,true);
    if (list.count != maxCurves || list.visible(3) != 2) return 24;
    e.load(items[0..17]);
    e.selectId(1);
    auto name = &e.strokes[0].name;
    (*name)[0..nameLimit] = 'a';
    (*name)[43] = 0xd83c;
    (*name)[44] = 0xdf11;
    if (!e.duplicate() || !validName(e.strokes[1].label()) ||
        e.strokes[1].h1 != plus(items[0].h1,Point(16,16))) return 25;
    View v;
    v.resize(700,400,114,1.5);
    if (!frameSelection(e,v) || v.fitted || !v.contains(v.screen(e.strokes[1].a)) ||
        !v.contains(v.screen(e.strokes[1].h2))) return 26;
    e.selectId(3);
    if (!frameSelection(e,v)) return 27;
    foreach (i; 0 .. items[2].loop.count)
    {
        const n = items[2].loop.nodes[i];
        if (!v.contains(v.screen(n.anchor)) || !v.contains(v.screen(n.incoming)) ||
            !v.contains(v.screen(n.outgoing))) return 28;
    }
    e.load(null);
    if (frameSelection(e,v) || e.arrange(0) || e.duplicate()) return 29;
    return 0;
}

extern(C) void objectTestEntry() { ExitProcess(runTests()); }
