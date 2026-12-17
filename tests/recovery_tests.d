// SPDX-License-Identifier: 0BSD
module recovery_tests;

import studio.platform.files;
import studio.platform.recovery;
import studio.document;
import studio.curves;
import studio.editor;
import studio.layers;
import studio.view;
import studio.palette : Channel;
import core.sys.windows.winbase : ExitProcess, GetCurrentDirectoryW, GetFileAttributesW, DeleteFileW;

private __gshared Editor e;
private __gshared Recovery a, b;
private __gshared Pending draft;
private __gshared Stroke sample;
private __gshared FilePath root = 0, path = 0, staging = 0;
private enum title = "C:\\Private\\Curve Test.genart"w;
private enum empty = ""w;

private bool capture(const(wchar)* src, ref FilePath target, wstring extra = ""w)
{
    if (!src) return false;
    size_t i;
    for (; src[i]; ++i)
    {
        if (i+extra.length+1 >= pathLimit) return false;
        target[i] = src[i];
    }
    foreach (c; extra) target[i++] = c;
    target[i] = 0;
    return true;
}

private bool exists(const(wchar)* p) { return p && GetFileAttributesW(p) != uint.max; }

private int runTests()
{
    const n = GetCurrentDirectoryW(root.length,root.ptr);
    if (!n || n >= root.length || !a.atFolder(root.ptr) || !b.atFolder(root.ptr) || a.find()) return 1;
    sample.id = 821;
    sample.defaultName();
    sample.span(Point(731.1,22.75),Point(1004,99.9));
    e.load((&sample)[0..1]);
    a.sync(e,title.ptr);
    if (a.current() || a.failed) return 2;
    e.selectId(sample.id);
    if (!e.rename("Turn 1"w)) return 3;
    a.sync(e,title.ptr);
    if (a.failed || !capture(a.current(),path) || !exists(path.ptr) || a.find() ||
        b.find() || b.read(path.ptr,draft)) return 4;
    Block first;
    if (!readProject(path.ptr,first)) return 5;
    scope(exit) first.free();
    View v;
    v.resize(Sheet.width,Sheet.height,0,1);
    v.actualSize();
    if (!e.begin(v,e.strokes[0].a)) return 6;
    e.move(v,Point(650,40));
    a.sync(e,title.ptr);
    if (!unchanged(path.ptr,first)) return 7;
    e.cancel();
    if (!e.rename("Turn 2"w)) return 8;
    if (!capture(a.current(),staging,".writing"w) || !writeFile(staging.ptr,"busy",false)) return 9;
    a.sync(e,title.ptr);
    if (!a.failed || !unchanged(path.ptr,first)) return 10;
    if (!DeleteFileW(staging.ptr)) return 11;
    a.sync(e,title.ptr,true);
    if (a.failed || unchanged(path.ptr,first)) return 12;
    if (!e.toggleState(0,true) || !e.toggleState(0,false)) return 41;
    const saved = e.strokes[0];
    e.use(Tool.path);
    if (!e.begin(v,Point(80.5,120.25))) return 13;
    e.move(v,Point(61,98));
    e.finish();
    a.sync(e,title.ptr);
    if (!e.begin(v,Point(302.375,101))) return 14;
    e.finish();
    e.stepWidth(5.5f);
    if (e.pen.width != 21.5f) return 74;
    e.stepOpacity(Channel.stroke,-35);
    e.stepOpacity(Channel.fill,-80);
    if (e.pen.paint.strokeOpacity != 65 || e.pen.paint.fillOpacity != 20) return 42;
    a.sync(e,title.ptr);
    if (a.failed || e.draft.count != 2 || !e.plotting()) return 15;
    const old = e.draft;
    const pen = e.pen;
    // Simulate process loss by releasing handles with no normal dismissal.
    a.close(false);
    if (!b.find() || !b.read(path.ptr,draft) || a.find()) return 16;
    draft.cancel();
    if (!b.find() || !b.read(path.ptr,draft)) return 17;
    e.load(null);
    if (!b.install(draft,e) || !e.dirty() || e.count != 1 || saved != e.strokes[0] ||
        e.tool != Tool.path || e.draft != old || e.pen != pen) return 18;
    draft.cancel();
    if (a.read(path.ptr,draft) || !exists(path.ptr)) return 19;
    if (!e.begin(v,Point(190,600))) return 20;
    e.finish();
    b.sync(e,empty.ptr);
    if (b.failed || exists(path.ptr) || !exists(b.current())) return 21;
    if (!capture(b.current(),path)) return 22;
    e.closePath();
    if (!e.setGroup("Recovered shapes"w)) return 43;
    e.setGradient(FillKind.radial);
    if (!e.strokes[1].gradient.active()) return 44;
    e.toggleGradient();
    if (!e.addStop()) return 45;
    e.colorStop(0x99ccff);
    e.stepOpacity(Channel.fill,-72);
    if (e.currentStop() != ColorStop(50,0x99ccff,28)) return 46;
    b.sync(e,empty.ptr);
    if (b.failed || e.count != 2 || !e.dirty()) return 23;
    const shape = e.strokes[1];
    b.close(false);
    e.load(null);
    if (!a.read(path.ptr,draft) || !a.install(draft,e) || !e.dirty() || e.plotting() ||
        e.count != 2 || e.strokes[1] != shape || e.strokes[0] != saved) return 24;
    e.markSaved();
    a.sync(e,empty.ptr);
    if (exists(path.ptr) || a.find() || b.find()) return 25;

    // Undo to the saved revision drops the snapshot. Redo recreates one.
    e.selectId(821);
    if (!e.toggleState(0,true) || !e.toggleState(0,false)) return 42;
    e.markSaved();
    e.erase();
    a.sync(e,empty.ptr);
    if (!capture(a.current(),path) || !exists(path.ptr)) return 26;
    e.undo();
    a.sync(e,empty.ptr);
    if (exists(path.ptr) || a.current()) return 27;
    e.redo();
    a.sync(e,empty.ptr);
    if (!capture(a.current(),path) || !exists(path.ptr)) return 28;
    a.close(false);
    if (!b.read(path.ptr,draft)) return 29;
    if (!writeFile(path.ptr,"GenesisArtStudioRecovery 1\npending 17")) return 30;
    if (b.install(draft,e) || e.count != 1 || e.strokes[0] != shape) return 31;
    draft.cancel();
    if (!exists(path.ptr) || a.read(path.ptr,draft) || !DeleteFileW(path.ptr)) return 32;

    // Never consume an unexpected replacement, even on a normal close.
    a.sync(e,empty.ptr);
    if (!capture(a.current(),path) || !writeFile(path.ptr,"replaced")) return 33;
    e.selectId(shape.id);
    e.erase();
    a.sync(e,empty.ptr);
    if (!a.failed) return 34;
    a.close(true);
    if (!exists(path.ptr) || !DeleteFileW(path.ptr) || b.find()) return 35;
    if (b.read("Other.gasdraft"w.ptr,draft)) return 36;
    e.load(null);
    e.use(Tool.path);
    if (!e.begin(v,Point(11,21))) return 37;
    e.finish();
    a.sync(e,empty.ptr);
    if (!capture(a.current(),path)) return 38;
    a.close(false);
    if (!b.read(path.ptr,draft) || !b.install(draft,e) || e.draft.count != 1 || e.count) return 39;
    b.close(true);
    if (b.find() || exists(path.ptr)) return 40;
    e.load(null);
    if (!e.changeLayer(LayerOp.add,4,"Sketch"w) || !e.changeLayer(LayerOp.add,9,"Highlights"w) ||
        !e.chooseLayer(4)) return 47;
    e.stepLayerOpacity(-63);
    if (!e.setLayerMode(Blend.multiply) || !e.changeLayer(LayerOp.clip,4) || !e.changeLayer(LayerOp.clip,9)) return 52;
    if (!e.changeLayer(LayerOp.mask,4) || e.activeLayer != 2 || !e.changeLayer(LayerOp.reveal,2)) return 53;
    if (!e.changeLayer(LayerOp.folder,4,"Paint"w) || !e.includeNeighbor(true) ||
        !e.changeLayer(LayerOp.collapse,9)) return 54;
    if (!e.changeLayer(LayerOp.add,10,"Guides"w) || !e.changeLayer(LayerOp.folder,10,"Drafts"w) ||
        !e.changeLayer(LayerOp.hideFolder,10) || !e.changeLayer(LayerOp.add,11,"Notes"w) ||
        !e.changeLayer(LayerOp.raiseFolder,10) || !e.chooseLayer(2)) return 56;
    if (!e.reorderLayers(LayerOrder(10,1,false,true)) || !e.reorderLayers(LayerOrder(11,10,false,false)) ||
        !e.reorderLayers(LayerOrder(11,9,true,false)) || !e.reorderLayers(LayerOrder(10,11,false,true)) ||
        e.activeLayer != 2) return 58;
    if (!e.chooseLayer(10) || !e.duplicateLayer(true) || !e.chooseLayer(2)) return 59;
    e.use(Tool.path);
    if (!e.begin(v,Point(30,40))) return 48;
    e.finish();
    a.sync(e,empty.ptr);
    if (a.failed || !capture(a.current(),path)) return 49;
    a.close(false);
    e.load(null);
    if (!b.read(path.ptr,draft) || !b.install(draft,e) || e.activeLayer != 2 || e.layers.count != 7 ||
        e.draft.count != 1 || e.layers.rows[1].name != layerName("Sketch"w) ||
        e.layers.rows[1].opacity != 37 || e.shownLayerOpacity() != 100 ||
        e.layers.rows[1].blend != Blend.multiply || e.layerMode() != Blend.normal ||
        e.layers.clipBase(1) != 1 || e.layers.clipBase(3) != 1 ||
        e.layers.maskFor(2) != 4 || e.layers.effect(1) != Mask.reveal) return 50;
    if (!e.layers.rows[1].collapsed || !e.layers.rows[3].collapsed || e.folderOwner() != 1 ||
        e.layers.rows[1].folder != layerName("Paint"w) || e.layers.folderTop(2) != 3) return 55;
    if (e.layers.rows[4].id != 10 || e.layers.rows[6].id != 11 || e.layers.rows[4].hidden ||
        !e.layers.rows[4].folderHidden || e.layers.writable(10) || !e.layers.writable(2)) return 57;
    if (e.layers.rows[5].folderLabel() != "Drafts copy"w || !e.layers.rows[5].folderHidden ||
        e.layers.rows[5].label() != "Guides copy"w || e.layers.rows[5].id == 10) return 60;
    b.close(true);
    if (b.find() || exists(path.ptr)) return 51;

    LayerStack portrait;
    portrait.page = Page(997,1501);
    e.load(null,portrait);
    v.page = portrait.page;
    v.resize(portrait.page.width,portrait.page.height,0,1);
    v.actualSize();
    e.use(Tool.path);
    if (!e.begin(v,Point(650,1480))) return 61;
    e.finish();
    a.sync(e,empty.ptr);
    if (a.failed || !capture(a.current(),path)) return 62;
    a.close(false);
    e.load(null);
    if (!b.read(path.ptr,draft) || !b.install(draft,e) || e.layers.page != portrait.page ||
        e.draft.count != 1 || e.draft.nodes[0].anchor != Point(650,1480)) return 63;
    b.close(true);
    if (b.find() || exists(path.ptr)) return 64;
    if (e.resizeCanvas(Page(1500,1500),ResizeAnchor.topLeft) != ResizeResult.invalid) return 65;
    e.load((&sample)[0..1]);
    if (e.resizeCanvas(Page(1661,1101),ResizeAnchor.center) != ResizeResult.resized) return 66;
    const resized = e.strokes[0];
    a.sync(e,title.ptr);
    if (a.failed || !capture(a.current(),path)) return 67;
    a.close(false);
    e.load(null);
    if (!b.read(path.ptr,draft) || !b.install(draft,e) || e.layers.page != Page(1661,1101) ||
        e.count != 1 || !resized.equivalent(e.strokes[0]) || !e.dirty()) return 68;
    b.close(true);
    if (b.find() || exists(path.ptr)) return 69;

    e.load((&sample)[0..1]);
    if (e.resizeCanvas(Page(800,800),ResizeAnchor.bottom,true) != ResizeResult.resized ||
        e.strokes[0].style.width != 8 || e.strokes[0].a != Point(365.55,311.375)) return 70;
    const fitted = e.strokes[0];
    a.sync(e,title.ptr);
    if (a.failed || !capture(a.current(),path)) return 71;
    a.close(false);
    e.load(null);
    if (!b.read(path.ptr,draft) || !b.install(draft,e) || e.layers.page != Page(800,800) ||
        e.count != 1 || !fitted.equivalent(e.strokes[0]) || !e.dirty()) return 72;
    b.close(true);
    if (b.find() || exists(path.ptr)) return 73;

    // Recover both the editable source and its linked geometry.
    Stroke guide;
    guide.id = 72;
    guide.defaultName();
    guide.span(Point(150,300),Point(420,300));
    guide.dynamics.levels[2] = 45;
    e.load((&guide)[0..1]);
    if (!e.selectId(72) || !e.components(PartAction.create,Component(Attachment.sleeve)) ||
        e.count!=3 || !e.components(PartAction.local)) return 74;
    const cuff = e.strokes[2];
    a.sync(e,title.ptr,true);
    if (a.failed || !capture(a.current(),path)) return 75;
    a.close(false);
    e.load(null);
    if (!b.read(path.ptr,draft) || !b.install(draft,e) || !e.dirty() || e.count!=3 ||
        !cuff.equivalent(e.strokes[2]) || !guide.equivalent(e.strokes[0])) return 76;
    if (!e.selectId(72) || !e.nudge(Point(0,40)) || !e.selectId(cuff.id) ||
        !e.components(PartAction.refresh) || e.strokes[2].loop == cuff.loop) return 77;
    e.undo();
    if (e.strokes[2]!=cuff) return 78;
    b.close(true);
    if (b.find() || exists(path.ptr)) return 79;
    return 0;
}

extern(C) void recoveryTestEntry()
{
    const code = runTests();
    draft.cancel();
    a.close(false);
    b.close(false);
    ExitProcess(code);
}
