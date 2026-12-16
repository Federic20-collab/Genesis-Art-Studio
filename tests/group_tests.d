// SPDX-License-Identifier: 0BSD
module group_tests;

import studio.curves;
import studio.editor;
import studio.objects;
import studio.groups;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared ObjectList list;
private __gshared Stroke[maxCurves] original;

private void setup()
{
    foreach (i; 0 .. maxCurves)
    {
        auto s = &original[i];
        *s = Stroke.init;
        s.id = i+1;
        s.span(Point(i,50),Point(i+50,70));
        s.defaultName();
    }
    e.load(original[0..7]);
    list.opened = true;
    list.showGroups(true);
    list.reset();
}

private void sync()
{
    list.sync(e,540);
}

private bool name(int index, wstring label)
{
    return e.selectId(index+1) && e.rename(label);
}

private int names()
{
    setup();
    if (!name(0,"Light / main"w) || !name(1,"Pupil / glint"w) || !name(2,"Light   /  halo"w) ||
        !name(3,"Pupil/rim"w) || !name(4,"/missing"w) || !name(5,"No suffix /"w) ||
        !name(6,"Lid / locked"w)) return 1;
    e.toggleState(6,true);
    e.toggleState(3,false);
    e.markSaved();
    sync();
    if (!list.indexByGroup.prefixes || list.count != 1 || list.visible(0) != 6 ||
        list.indexByGroup.rows[6].hidden != 1 || list.indexByGroup.rows[6].locked != 1) return 2;
    if (!e.groupByPrefix() || !e.dirty()) return 3;
    sync();
    if (list.count != 3 || list.indexByGroup.prefixes || list.visible(1) != 3 || list.visible(2) != 2 ||
        list.indexByGroup.rows[3].count != 2 || list.indexByGroup.rows[2].count != 2 ||
        list.indexByGroup.rows[6].count != 3 || list.position(0) != 2) return 4;
    if (e.strokes[4].group[0] || e.strokes[5].group[0] || e.strokes[6].group[0]) return 5;
    const rev = e.revision();
    if (e.groupByPrefix() || e.revision() != rev) return 6;
    if (!list.choose(e,2) || !e.multiple() || !e.selectedAt(2) || !e.selectedAt(0)) return 7;
    sync();
    if (list.indexByGroup.rows[2].selected != 2 || !list.choose(e,3,true) ||
        e.selectionCount() != 3 || !e.selectedAt(1) || e.selectedAt(3)) return 8;
    if (!list.choose(e,2,true) || e.multiple() || e.selected != 1) return 9;
    if (!list.choose(e,2,false,true) || e.selectionCount() != 3 || !e.selectedAt(0)) return 10;
    list.setQuery("liGH"w);
    sync();
    if (list.count != 1 || !list.selectMatches(e) || e.selectionCount() != 2 || !e.selectedAt(0)) return 11;
    if (!e.setGroup("Blue & <violet>"w) || !e.groupedSelection()) return 12;
    if (e.setGroup(" unfinished"w) || e.setGroup("quote\""w)) return 13;
    list.showGroups(false);
    list.setQuery("vioLet halo"w);
    sync();
    if (list.count != 1 || list.visible(0) != 2) return 14;
    if (!e.setGroup(null) || e.groupedSelection()) return 15;
    e.undo();
    if (!e.groupedSelection() || e.selectionCount() != 2) return 16;
    e.undo();
    e.undo();
    if (e.dirty()) return 17;
    foreach (i; 0 .. e.count)
        if (e.strokes[i].id != i+1 || e.strokes[i].group[0]) return 18;
    return 0;
}

private int groups()
{
    setup();
    e.toggleMember(1);
    e.toggleMember(3);
    const proposed = suggestGroup(e.strokes[0..e.count],e.selectedMask());
    if (proposed[6] != '1' || !e.setGroup("Group 1"w)) return 19;
    e.selectId(3);
    const second = suggestGroup(e.strokes[0..e.count],e.selectedMask());
    if (second[6] != '2') return 20;
    if (!e.setGroup("group 1"w)) return 21;
    sync();
    if (list.count != 3 || list.position(1) != list.position(3) || list.position(2) == list.position(1)) return 22;
    if (!list.choose(e,3) || !e.stepOrder(1,true)) return 23;
    sync();
    if (list.visible(0) != 6 || !e.selectedAt(6) || !e.selectedAt(5) ||
        e.strokes[6].id != 4 || e.strokes[5].id != 2) return 24;
    e.markSaved();
    if (!e.toggleGroupState(5,true) || !e.strokes[5].locked || !e.strokes[6].locked ||
        e.strokes[4].locked || e.selectionCount()) return 25;
    sync();
    if (!list.indexByGroup.rows[6].allLocked() || !list.choose(e,6) || e.selectionCount()) return 26;
    if (!e.toggleGroupState(6,false) || !e.strokes[5].hidden || !e.strokes[6].hidden) return 27;
    e.undo();
    e.undo();
    if (e.dirty() || e.selectionCount() != 2 || !e.strokes[5].editable() || !e.strokes[6].editable()) return 28;
    if (!e.toggleState(5,false) || !e.toggleGroupState(6,false) || !e.strokes[6].hidden ||
        !e.toggleGroupState(6,false) || !e.strokes[5].editable() || !e.strokes[6].editable()) return 29;
    e.selectId(4);
    if (!e.duplicate() || e.strokes[e.selected].group != e.strokes[5].group) return 30;
    sync();
    if (list.indexByGroup.rows[7].count != 3 || list.indexByGroup.rows[7].selected != 1) return 31;
    return 0;
}

private int capacity()
{
    setup();
    foreach (i; 0 .. maxCurves)
        if (!original[i].setGroup(original[i].label())) return 32;
    e.load(original[]);
    sync();
    if (list.count != maxCurves || list.indexByGroup.total != maxCurves) return 33;
    foreach (i; 0 .. maxCurves)
        if (list.indexByGroup.row(i) != i || list.indexByGroup.rows[i].count != 1 ||
            list.position(i) != maxCurves-i-1) return 34;
    if (!list.selectMatches(e) || e.selectionCount() != maxCurves || !e.setGroup("Shared"w)) return 35;
    sync();
    if (list.count != 1 || list.indexByGroup.rows[maxCurves-1].selected != maxCurves) return 36;
    e.undo();
    sync();
    if (list.count != maxCurves || e.dirty()) return 37;
    return 0;
}

extern(C) void groupTestEntry()
{
    auto code = names();
    if (!code) code = groups();
    if (!code) code = capacity();
    ExitProcess(code);
}
