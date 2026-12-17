// SPDX-License-Identifier: 0BSD
module endurance_tests;

import studio.curves;
import studio.document;
import studio.editor;
import studio.platform.files;
import studio.platform.recovery;
import studio.view;
import core.sys.windows.winbase;

private __gshared Editor e;
private __gshared Recovery vault;
private __gshared Pending draft;
private __gshared Document art;
private __gshared Block initial;
private __gshared FilePath root = 0, snapshot = 0;

private enum drawing = "Session.genart"w;
private enum stage = "Session.genart.writing"w;
private enum allow = "Endurance.test"w;
private enum restart = "Reopen.test"w;
private enum slotName = "Snapshot.test"w;

private void interruptWriter()
{
    // Only linked into the isolated child. Do not close the recovery slot.
    TerminateProcess(GetCurrentProcess(),86);
    ExitProcess(87);
}

private int edit()
{
    if (!loadProject(drawing.ptr,art,&initial) || art.count != 184) return 1;
    e.load(art.content(),art.layers);
    if (!e.selectId(1)) return 2;
    foreach (i; 0 .. 20000)
    {
        const name = i % 2 ? "Turn B"w : "Turn A"w;
        if (!e.rename(name)) return 3;
        e.undo();
        if (e.strokes[0].label == name) return 4;
        e.redo();
        if (e.strokes[0].label != name || !e.dirty()) return 5;
        if ((i+1) % 500 == 0)
        {
            vault.sync(e,drawing.ptr);
            if (vault.failed || !vault.current() || vault.find() || !unchanged(drawing.ptr,initial))
                return 6;
        }
    }
    const p = vault.current();
    size_t n;
    while (p[n]) ++n;
    if (!writeFile(slotName.ptr,p[0..n+1],false)) return 7;
    // Leave an unfinished two-anchor path in the last successful draft.
    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    e.use(Tool.path);
    foreach (point; [Point(90,202),Point(274,307)])
    {
        if (!e.begin(v,point)) return 8;
        e.finish();
        vault.sync(e,drawing.ptr);
        if (vault.failed) return 9;
    }
    if (e.draft.count != 2 || !e.plotting()) return 10;
    afterFlush = &interruptWriter;
    saveProject(drawing.ptr,e.scene(),&initial,true,e.layers);
    return 11;
}

private int reopen()
{
    Block name;
    if (!readProject(slotName.ptr,name) || name.bytes.length < 4 ||
        name.bytes.length > snapshot.sizeof || name.bytes.length % 2) return 12;
    const count = name.bytes.length/2;
    snapshot[0..count] = (cast(wchar*)name.bytes.ptr)[0..count];
    name.free();
    if (snapshot[count-1] || !vault.find() || !vault.read(snapshot.ptr,draft)) return 13;
    if (!vault.install(draft,e) || !e.dirty() || e.count != 184 ||
        e.strokes[0].label != "Turn B"w || !e.plotting() || e.draft.count != 2) return 14;
    if (!loadProject(drawing.ptr,art,&initial) || art.items[0].label != "Brow / arch"w ||
        !loadProject(stage.ptr,art) || art.items[0].label != "Turn B"w) return 15;
    // The abandoned sibling must not be overwritten. Use a new destination.
    if (!stagingExists(drawing.ptr) || saveProject(drawing.ptr,e.scene(),&initial,true,e.layers) ||
        !unchanged(drawing.ptr,initial)) return 16;
    e.stepWidth(1);
    vault.sync(e,drawing.ptr);
    if (vault.failed || !vault.current() || GetFileAttributesW(snapshot.ptr) != uint.max) return 17;
    if (!saveProjectCopy("Rescued.genart"w.ptr,e.scene(),e.layers) ||
        !loadProject("Rescued.genart"w.ptr,art) || art.items[0].label != "Turn B"w) return 18;
    vault.close(true);
    return vault.find() ? 19 : 0;
}

extern(C) void enduranceEntry()
{
    const n = GetCurrentDirectoryW(root.length,root.ptr);
    if (!n || n >= root.length || GetFileAttributesW(allow.ptr) == uint.max || !vault.atFolder(root.ptr))
        ExitProcess(20);
    ExitProcess(GetFileAttributesW(restart.ptr) == uint.max ? edit() : reopen());
}
