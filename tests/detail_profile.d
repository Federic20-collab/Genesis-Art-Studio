// SPDX-License-Identifier: 0BSD
module detail_profile;

import studio.curves;
import studio.contour : Contour, maxNodes;
import studio.nodes : NodeHit, NodeOp;
import studio.document : Document, Writer, loadProject, parse, saveProject, saveProjectCopy, serialize;
import studio.editor : Editor;
import studio.history : History;
import studio.live : Session, Disk;
import studio.palette : Channel;
import studio.platform.files : Block, unchanged, sameBytes, maxInput, readProject;
import studio.platform.png : renderTile, renderPng;
import studio.preview : RasterFrame;
import studio.svg : writeSvg;
import studio.view : Point, Page, PageRegion;
import core.sys.windows.winbase;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
import core.sys.windows.windef : DWORD;

// The build script supplies a fresh working directory and a copy of the
// registered sample. No drawing window or active Live pipe is used.
private enum sample = "sleeve.genart"w;
private enum splitFile = "split.genart"w;
private enum rampFile = "gradient.genart"w;
private enum restored = "restored.genart"w;
private enum denseFile = "dense.genart"w;
private __gshared Document original, reopened;
private __gshared Editor e;
private __gshared Session live;
private __gshared char[1024] output;
private __gshared Writer line;

private void metric(string key, size_t value)
{
    line.put(' '); line.add(key); line.put('=');
    if (value > uint.max) line.failed = true;
    else line.number(cast(uint)value);
}

private bool matches(ref const Document doc)
{
    if (doc.count != e.count || doc.layers != e.layers) return false;
    foreach (i; 0 .. e.count)
        if (!doc.items[i].equivalent(e.strokes[i])) return false;
    return true;
}

private bool roundTrip(const(wchar)* name)
{
    return saveProjectCopy(name,e.scene(),e.layers) && loadProject(name,reopened) && matches(reopened);
}

private size_t changed(ref const Block a, ref const Block b)
{
    if (a.bytes.length != b.bytes.length || !a.bytes.length) return size_t.max;
    size_t count;
    for (size_t i; i < a.bytes.length; i += 4)
        if (a.bytes[i..i+4] != b.bytes[i..i+4]) ++count;
    return count;
}

private int sleeve()
{
    if (!e.selectId(178)) return 10;
    const index = e.selected;
    const old = e.strokes[index];
    const page = e.layers.page;
    const area = PageRegion(420,1680,380,1020);
    if (old.loop.count != 16 || !e.refining() || !area.valid(page)) return 11;
    const one = e.strokes[index..index+1];
    Block before, after, again;
    scope(exit) { before.free(); after.free(); again.free(); }
    if (!renderTile(before,one,page,area)) return 12;
    const split = e.editNode(NodeHit(0,0.5),NodeOp.split);
    static if (maxNodes == 16)
    {
        if (split || e.dirty() || e.canUndo() || !matches(original)) return 13;
        metric("split",0);
    }
    else
    {
        if (!split || one[0].loop.count != 17 || e.capacity().undo != 1) return 14;
        // Match both halves to the original cubic at 101 parameters each.
        foreach (half; 0 .. 2) foreach (i; 0 .. 101)
        {
            const u = i/100.0;
            const p = old.loop.at(0,(half+u)/2);
            const q = one[0].loop.at(half,u);
            const a = p.x-q.x, b = p.y-q.y;
            if (!(a*a+b*b <= 1e-18)) return 15;
        }
        foreach (i; 0 .. e.count)
            if (i != index && e.strokes[i] != original.items[i]) return 16;
        if (e.layers != original.layers || !renderTile(after,one,page,area)) return 17;
        const delta = changed(before,after);
        if (delta == size_t.max) return 18;
        metric("split",one[0].loop.count);
        metric("edgePixels",delta);
        // Equal cubics can rasterize differently after subdivision. Check
        // coverage separately from RGB in the straight-alpha tile.
        uint peak;
        size_t outside;
        foreach (pixel; 0 .. before.bytes.length/4)
        {
            const i = pixel*4;
            if (before.bytes[i..i+4] == after.bytes[i..i+4]) continue;
            const x = pixel%area.width + area.x, y = pixel/area.width + area.y;
            // First cubic's control hull with a two-pixel margin.
            if (x < 636 || x > 750 || y < 1689 || y > 2018) ++outside;
            const a = cast(ubyte)before.bytes[i+3], b = cast(ubyte)after.bytes[i+3];
            const diff = cast(uint)(a > b ? a-b : b-a);
            if (diff > peak) peak = diff;
        }
        metric("maxAlphaDelta",peak);
        metric("outside",outside);
        if (peak == 255) return 26;
        const divided = one[0];
        e.undo();
        if (e.dirty() || !matches(original)) return 19;
        e.redo();
        if (one[0] != divided || !renderTile(again,one,page,area) || !sameBytes(after,again))
            return 20;
        static if (maxCurves == 1024)
        {
            if (!roundTrip(splitFile.ptr)) return 21;
            again.free();
            if (!renderTile(again,reopened.items[index..index+1],page,area) || !sameBytes(after,again)) return 22;
            e.undo();
            if (!matches(original) || !roundTrip(restored.ptr)) return 23;
            e.redo();
        }
        while (one[0].loop.count < maxNodes)
            if (!e.editNode(NodeHit(one[0].loop.count-1,0.5),NodeOp.split)) return 24;
        const rev = e.revision();
        if (e.editNode(NodeHit(0,0.5),NodeOp.split) || rev != e.revision() ||
            e.capacity().firstFullId != 178) return 25;
    }
    return 0;
}

private bool svgStops(int count)
{
    enum svg = "detail.svg"w;
    Block bytes;
    scope(exit) bytes.free();
    if (!writeSvg(svg.ptr,e.scene(),e.layers.page) || !readProject(svg.ptr,bytes)) return false;
    enum token = "<stop offset=";
    if (bytes.bytes.length < token.length) return false;
    int seen;
    foreach (i; 0 .. bytes.bytes.length-token.length+1)
        if (bytes.bytes[i..i+token.length] == token) ++seen;
    return seen == count;
}

private int gradient()
{
    Stroke shape;
    shape.id = 41;
    shape.loop.box(Point(20,20),Point(420,120),false);
    shape.defaultName();
    shape.style.paint.outline = false;
    shape.style.paint.solid = true;
    shape.style.paint.fill = 0x081020;
    shape.gradient = Gradient(FillKind.linear,0x55bbee,Point(20,70),Point(420,70));
    foreach (k; 1 .. 7) if (shape.gradient.insert(k*12,shape.style.paint.fill) != k) return 30;
    e.load((&shape)[0..1]);
    if (!e.selectId(41)) return 31;
    e.toggleGradient();
    const page = e.layers.page;
    const area = PageRegion(0,0,440,140);
    Block before, after, again;
    scope(exit) { before.free(); after.free(); again.free(); }
    if (!renderTile(before,e.scene(),page,area)) return 32;
    const added = e.addStop();
    auto s = &e.strokes[0];
    static if (maxStops == 8)
    {
        if (added || e.canUndo() || e.dirty() || *s != shape) return 33;
        metric("ninth",0);
    }
    else
    {
        if (!added || s.gradient.count() != 9 || e.currentStop().position != 86) return 34;
        e.colorStop(0xff4020);
        e.stepOpacity(Channel.fill,-40);
        if (e.currentStop() != ColorStop(86,0xff4020,60) ||
            !s.gradient.valid() || !renderTile(after,e.scene(),page,area)) return 35;
        const delta = changed(before,after);
        if (!delta || delta == size_t.max) return 36;
        metric("ninth",s.gradient.count());
        metric("paintPixels",delta);
        const nine = *s;
        foreach (k; 0 .. 3) e.undo();
        if (*s != shape || e.dirty()) return 37;
        foreach (k; 0 .. 3) e.redo();
        if (*s != nine || !renderTile(again,e.scene(),page,area) || !sameBytes(after,again)) return 38;
        static if (maxCurves == 1024)
        {
            if (!roundTrip(rampFile.ptr) || !svgStops(9)) return 39;
            again.free();
            if (!renderTile(again,reopened.content(),page,area) || !sameBytes(after,again)) return 40;
        }
        e.syncGradient();
        while (s.gradient.count() < maxStops) if (!e.addStop()) return 41;
    }
    const rev = e.revision();
    if (e.addStop() || rev != e.revision() || !s.gradient.valid() ||
        e.capacity().firstGradientId != 41 || e.capacity().peakStops != maxStops) return 42;
    e.setGradient(FillKind.radial);
    if (!svgStops(maxStops)) return 43;
    RasterFrame frame;
    Block first, second;
    scope(exit) { first.free(); second.free(); }
    if (!frame.crop(page,area) || !renderPng(first,e.scene(),frame)) return 44;
    e.swapStops();
    e.swapStops();
    if (!renderPng(second,e.scene(),frame) || !sameBytes(first,second)) return 45;
    return 0;
}

// Use many fractional coordinates to put pressure on decimal serialization.
// A failed write must leave a previously readable drawing at the destination.
private int dense()
{
    auto shape = e.strokes[0];
    shape.loop = Contour.init;
    foreach (k; 0 .. maxNodes)
    {
        const col = k < maxNodes/2 ? k : maxNodes-1-k;
        if (!shape.loop.add(Point(200+12*col+1.0/7,100+(k < maxNodes/2 ? 0 : 35)+1.0/11))) return 50;
    }
    const(Stroke)[] one = (&shape)[0..1];
    Block baseline, data;
    scope(exit) { baseline.free(); data.free(); }
    if (!saveProject(denseFile.ptr,one,&baseline) || !data.allocate(2*maxInput)) return 51;
    original.count = maxCurves;
    foreach (i; 0 .. maxCurves)
    {
        original.items[i] = shape;
        original.items[i].id = i+1;
    }
    e.load(original.content());
    auto w = Writer(data.bytes);
    if (!serialize(w,e.scene())) return 52;
    const fits = w.used <= maxInput;
    metric("file_B",w.used);
    metric("fits",fits ? 1 : 0);
    if (saveProject(denseFile.ptr,e.scene(),&baseline,true) != fits || !unchanged(denseFile.ptr,baseline) ||
        !loadProject(denseFile.ptr,reopened)) return 53;
    if (fits)
    {
        if (!matches(reopened) || baseline.bytes.length != w.used) return 54;
    }
    else if (reopened.count != 1 || !reopened.items[0].equivalent(shape) ||
             parse(data.bytes[0..w.used],reopened)) return 55;

    // Exercise compact reversible records at the largest contour and
    // gradient size in each build, including byte-budget eviction.
    foreach (i; 0 .. maxCurves)
    {
        reopened.items[i] = original.items[i];
        reopened.items[i].gradient.middle[0].rgb ^= 0x55;
    }
    reopened.count = maxCurves;
    foreach (i; 0 .. 10)
        if (!e.commitMany(i%2 ? original.content() : reopened.content())) return 56;
    const depth = e.capacity().undo;
    if (!depth || depth >= 10 || e.capacity().historyBytes > History.byteBudget ||
        e.capacity().fullPaths != maxCurves || e.capacity().fullGradients != maxCurves) return 57;
    metric("undo",depth);
    metric("retained_B",e.capacity().historyBytes);
    foreach (k; 0 .. depth)
    {
        e.undo();
        if (e.scene() != (k%2 ? original.content() : reopened.content())) return 58;
    }
    if (e.canUndo()) return 59;
    foreach (k; 0 .. depth) e.redo();
    if (e.canRedo() || e.scene() != original.content()) return 60;
    return 0;
}

private int compatibility(ref Block baseline)
{
    if (!loadProject(restored.ptr,reopened) || !matches(reopened)) return 70;
    live.revision = 158;
    foreach (file; [splitFile,rampFile])
    {
        if (GetFileAttributesW(file.ptr) == DWORD.max || loadProject(file.ptr,reopened) ||
            live.checkFile(file.ptr,baseline,e,false) || live.disk != Disk.invalid ||
            live.revision != 158 || e.dirty() || e.canUndo() || !matches(original) ||
            !unchanged(sample.ptr,baseline)) return 71;
    }
    line.add(" rollback=preserved");
    return 0;
}

private int run()
{
    static assert(maxCurves == 1024 || maxCurves == 2048);
    if (CoInitializeEx(null,2) < 0) return 1;
    scope(exit) CoUninitialize();
    scope(exit) e.releaseHistory();
    Block baseline;
    scope(exit) baseline.free();
    if (!loadProject(sample.ptr,original,&baseline) || original.count != 559) return 2;
    e.load(original.content(),original.layers);
    line = Writer(output[]);
    line.add("Detail");
    metric("objects",maxCurves);
    metric("anchors",maxNodes);
    metric("stops",maxStops);
    metric("stroke_B",Stroke.sizeof);
    metric("editor_B",Editor.sizeof);
    int status;
    if (maxNodes == 16 && GetFileAttributesW(splitFile.ptr) != DWORD.max)
        status = compatibility(baseline);
    else
    {
        foreach (name; [denseFile,"detail.svg"w])
            if (GetFileAttributesW(name.ptr) != DWORD.max) return 4;
        status = sleeve();
        if (!status) status = gradient();
        if (!status) status = dense();
    }
    if (status) return status;
    line.put('\n');
    DWORD written;
    if (!unchanged(sample.ptr,baseline) || line.failed ||
        !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),output.ptr,cast(uint)line.used,&written,null) ||
        written != line.used) return 3;
    return 0;
}

extern(C) void detailEntry()
{
    ExitProcess(run());
}
