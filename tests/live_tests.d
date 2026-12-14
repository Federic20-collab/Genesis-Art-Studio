// SPDX-License-Identifier: CC0-1.0
module live_tests;

import studio.live;
import studio.curves;
import studio.editor;
import studio.document;
import studio.view;
import studio.platform.files;
import core.sys.windows.winbase : ExitProcess, GetFileAttributesW;

private __gshared Block baseline;
private __gshared Editor e;
private __gshared Session session;
private __gshared Document doc;
private __gshared char[8192] output;
private enum project = "live-test.genart"w;

private bool expect(string line, string reply, bool change = false, bool held = false)
{
    auto w = Writer(output[]);
    if (session.request(line,w,project.ptr,baseline,e,held) != change ||
        w.failed || w.used < reply.length) return false;
    foreach (i,c; reply) if (output[i] != c) return false;
    return true;
}

private int runTests()
{
    if (GetFileAttributesW(project.ptr) != uint.max) return 1;
    if (!saveProject(project.ptr,null,&baseline)) return 2;
    session.revision = 42;
    if (!expect("status\n","ok 42 ready objects 0")) return 3;
    if (!expect("42 put curve 10 \"Line\" width 8 taper both stroke #234567 on fill #ffaa88 off cubic 100 200 200 80 300 400 500 200\n","ok 43 saved",true)) return 4;
    if (e.dirty() || !e.canUndo() || !unchanged(project.ptr,baseline) || e.count != 1) return 5;
    if (!expect("43 width 10 8\n","ok 43 unchanged")) return 28;
    if (!expect("42 remove 10\n","stale 43") || !expect("43 remove 10 bad\n","invalid 43")) return 6;
    if (!expect("43 width 10 5\n","paused 43",false,true)) return 7;
    if (!expect("43 move 10 -1000 0\n","invalid") || !expect("43 width 10 99\n","invalid") ||
        !expect("43 stroke 10 #ffffff off\n","invalid") || !expect("43 out 10 2 0 0\n","invalid") ||
        !expect("43 remove 20\n","invalid")) return 8;
    if (!expect("43 anchor 10 0 110 190\n","ok 44 saved",true) ||
        e.strokes[0].h1 != Point(210,70) || !e.selectId(10)) return 9;
    if (!expect("44 in 10 1 270 270\n","ok 45 saved",true) ||
        !expect("45 out 10 0 220 70\n","ok 46 saved",true) ||
        !expect("46 width 10 60\n","ok 47 saved",true) ||
        !expect("47 taper 10 start\n","ok 48 saved",true) ||
        !expect("48 rename 10 \"Arc 1\"\n","ok 49 saved",true) ||
        !expect("49 stroke 10 #abcdef on\n","ok 50 saved",true)) return 10;
    if (!loadProject(project.ptr,doc) || doc.count != 1 || doc.items[0] != e.strokes[0] ||
        doc.items[0].style.paint.stroke != 0xabcdef || e.selected != 0) return 11;
    if (!expect("get 10\n","ok 50 GenesisArtStudio 1") || !expect("at 0\n","ok 50 GenesisArtStudio 1")) return 12;
    if (!expect("50 put shape 75 \"Loop\" width 4 taper even stroke #004f8f off fill #ffaa66 on nodes 2 node 100 100 110 90 140 140 node 300 300 200 200 210 210\n","ok 51 saved",true)) return 13;
    if (!expect("51 fill 75 #ffffff on\n","ok 52 saved",true) ||
        !expect("52 move 75 4 5\n","ok 53 saved",true) || e.strokes[1].loop.nodes[0].anchor != Point(104,105)) return 14;
    if (!expect("53 order 75 1\n","ok 53 unchanged") || !expect("53 order 10 2\n","invalid 53") ||
        !expect("53 order 999 0\n","invalid 53") || !expect("53 order 75 0 extra\n","invalid 53")) return 29;
    if (!expect("53 order 75 0\n","ok 54 saved",true) || e.selected != 1 ||
        e.strokes[0].id != 75 || !unchanged(project.ptr,baseline)) return 30;
    e.undo();
    if (e.strokes[0].id != 10 || !expect("54 order 75 0\n","paused 54")) return 31;
    e.redo();
    if (e.strokes[0].id != 75 || e.dirty()) return 32;
    e.selectId(10);
    if (!expect("54 remove 75\n","ok 55 saved",true) || e.count != 1 || e.selected != 0) return 15;
    e.undo();
    if (e.count != 2 || !e.dirty() || !expect("55 remove 10\n","paused 55")) return 16;
    e.redo();
    if (e.dirty() || e.count != 1) return 17;
    e.selectId(10);
    if (!writeFile(project.ptr,"GenesisArtStudio 1 canvas 1600") ||
        session.checkFile(project.ptr,baseline,e,false) || session.disk != Disk.invalid ||
        !expect("55 remove 10\n","conflict 55") || e.count != 1) return 18;
    doc.items[0].style.width = 82;
    if (!saveProject(project.ptr,doc.content())) return 19;
    if (session.checkFile(project.ptr,baseline,e,true) || session.disk != Disk.waiting) return 20;
    if (!session.checkFile(project.ptr,baseline,e,false) || e.strokes[0].style.width != 82 ||
        e.dirty() || e.selected != 0 || !e.canUndo() || session.revision != 56) return 21;
    if (session.checkFile(project.ptr,baseline,e,false) || session.revision != 56) return 22;
    View v;
    v.resize(Sheet.width,Sheet.height,0,1);
    v.actualSize();
    if (!e.begin(v,e.strokes[0].a) || !expect("56 remove 10\n","paused 56")) return 23;
    e.cancel();
    e.stepWidth(2);
    if (!expect("56 width 10 50\n","paused 56") || !saveProject(project.ptr,null)) return 24;
    if (session.checkFile(project.ptr,baseline,e,false) || e.count != 1 || e.strokes[0].style.width != 84) return 25;
    if (saveProject(project.ptr,e.strokes[0..e.count],&baseline,true)) return 26;
    if (!loadProject(project.ptr,doc) || doc.count != 0) return 27;
    return 0;
}

extern(C) void liveTestEntry()
{
    const code = runTests();
    baseline.free();
    ExitProcess(code);
}
