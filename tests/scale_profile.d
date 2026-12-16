// SPDX-License-Identifier: 0BSD
module scale_profile;

// Two independent layouts. Both run the same 1024-object control.
// This program is invoked only inside a fresh, private test directory.
import studio.curves : Stroke, maxCurves;
import studio.contour : Node, Contour, maxNodes;
import studio.document : Document, Writer, loadProject, saveProject, saveProjectCopy, liveLineBytes, serialize;
import studio.editor : Editor, Tool;
import studio.history : History;
import studio.layers : Layer, LayerStack, maxLayers, layerName;
import studio.live : Session, Disk;
import studio.selection : Selection;
import studio.view : Page, Point;
import studio.workspace : Workspace, Renderer;
import studio.platform.png : CanvasProbe, renderTile, renderPng;
import studio.platform.direct2d : Pixels;
import studio.platform.files : Block, unchanged, sameBytes, maxInput;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
import core.sys.windows.winbase;
import core.sys.windows.winnt : LARGE_INTEGER;
import core.sys.windows.windef : DWORD;

private enum small = "small.genart"w;
private enum large = "large.genart"w;
private enum working = maxCurves == 1024 ? "working.genart"w : "wide-working.genart"w;
private __gshared Workspace ui;
private __gshared Renderer renderer;
private __gshared Document source, copy;
private __gshared Session live;
private __gshared char[liveLineBytes] reply;
private __gshared LARGE_INTEGER hz;
private __gshared char[2048] report;
private __gshared Writer line;

private void metric(string key, size_t value)
{
    line.put(' '); line.add(key); line.put('=');
    if (value > uint.max) line.failed = true;
    else line.number(cast(uint)value);
}

private bool flush()
{
    line.put('\n');
    DWORD written;
    return !line.failed && WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),report.ptr,
        cast(uint)line.used,&written,null) && written == line.used;
}

// Median per operation of three batches after one warm-up. No timing
// threshold is a pass condition. The work itself must always succeed.
private bool measure(string key, int repeats, scope bool delegate() work)
{
    long[3] samples;
    foreach (pass; 0 .. 4)
    {
        LARGE_INTEGER start, end;
        if (!QueryPerformanceCounter(&start)) return false;
        foreach (iteration; 0 .. repeats) if (!work()) return false;
        if (!QueryPerformanceCounter(&end)) return false;
        if (!pass) continue;
        const elapsed = end.QuadPart-start.QuadPart;
        auto at = pass-1;
        while (at && samples[at-1] > elapsed) { samples[at] = samples[at-1]; --at; }
        samples[at] = elapsed;
    }
    metric(key,cast(size_t)(samples[1]*1_000_000.0/hz.QuadPart/repeats+0.5));
    return true;
}

private bool sameScene(ref const Document a, ref const Document b)
{
    if (a.count != b.count || a.layers != b.layers) return false;
    foreach (i; 0 .. a.count)
        if (!a.items[i].equivalent(b.items[i])) return false;
    return true;
}

// The second thousand paths fill the gaps between the first ones.
// Half the records have no contour, the other half have four anchors.
private void buildScene(int count, Page page = Page.init)
{
    source.count = count;
    source.layers = LayerStack.init;
    source.layers.page = page;
    source.layers.count = 8;
    foreach (i; 0 .. source.layers.count)
    {
        source.layers.rows[i].id = i+1;
        wchar[1] name = [cast(wchar)('A'+i)];
        source.layers.rows[i].name = layerName(name[]);
    }
    foreach (i; 0 .. count)
    {
        auto s = &source.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
        const x = 10+(2*(i%32)+i/1024)*((page.width-28)/64);
        const y = 10+(i/32%32)*(page.height/32);
        if (i%2)
        {
            s.span(Point(x,y),Point(x+16,y+18));
            s.h1.y += 8;
        }
        else
        {
            s.loop.box(Point(x,y),Point(x+16,y+18),false);
            s.style.paint.outline = false;
            s.style.paint.solid = true;
            s.style.paint.fill = 0x1166cc;
        }
        source.layers.bind(i*source.layers.count/count,*s);
    }
}

// Exercise a variable-length memory snapshot without changing the editable
// layout or the file format. Keep each non-array field, then only live rows,
// paths and nodes. Never write these ABI-dependent bytes to a project file.
private size_t packedSize()
{
    size_t total = int.sizeof + LayerStack.sizeof-(maxLayers-source.layers.count)*Layer.sizeof;
    foreach (ref s; source.content()) total += Stroke.sizeof-(maxNodes-s.loop.count)*Node.sizeof;
    return total;
}

private bool snapshot(bool storing)(ref Block bytes, ref Document doc)
{
    size_t pos;
    bool transfer(void* address, size_t size)
    {
        if (size > bytes.bytes.length-pos) return false;
        auto field = (cast(char*)address)[0..size];
        static if (storing) bytes.bytes[pos..pos+size] = field[];
        else field[] = bytes.bytes[pos..pos+size];
        pos += size;
        return true;
    }
    static assert(LayerStack.rows.offsetof == 0 && Contour.nodes.offsetof == 0);
    enum rowBytes = maxLayers*Layer.sizeof;
    enum start = Stroke.loop.offsetof;
    enum end = start+maxNodes*Node.sizeof;
    if (!transfer(&doc.count,int.sizeof) || doc.count < 0 || doc.count > maxCurves ||
        !transfer((cast(char*)&doc.layers)+rowBytes,LayerStack.sizeof-rowBytes) ||
        doc.layers.count < 1 || doc.layers.count > maxLayers ||
        !transfer(doc.layers.rows.ptr,doc.layers.count*Layer.sizeof)) return false;
    foreach (ref s; doc.items[0..doc.count])
    {
        if (!transfer(&s,start) || !transfer((cast(char*)&s)+end,Stroke.sizeof-end) ||
            s.loop.count < 0 || s.loop.count > maxNodes ||
            !transfer(s.loop.nodes.ptr,s.loop.count*Node.sizeof)) return false;
    }
    return pos == bytes.bytes.length;
}

private bool storage()
{
    metric("editor_B",Editor.sizeof);
    metric("history_B",History.sizeof);
    metric("selection_B",Selection.sizeof);
    metric("session_B",Session.sizeof);
    metric("document_B",Document.sizeof);
    metric("packed_B",packedSize());
    Block data;
    if (!data.allocate(packedSize())) return false;
    scope(exit) data.free();
    if (!measure("pack_us",8,() => snapshot!true(data,source))) return false;
    copy.count = 0;
    foreach (ref item; copy.items) item = Stroke.init;
    if (!measure("unpack_us",8,() => snapshot!false(data,copy)) || !sameScene(source,copy)) return false;
    // A compact snapshot must also preserve the maximum contour length.
    data.free();
    foreach (ref item; source.items[0..source.count])
    {
        if (!item.closed()) continue;
        foreach (i; 4 .. maxNodes) if (!item.loop.add(Point(32+i,75+i))) return false;
    }
    if (!data.allocate(packedSize()) || !snapshot!true(data,source) ||
        !snapshot!false(data,copy) || !sameScene(source,copy)) return false;
    buildScene(source.count);
    return true;
}

// For each edit width, saturate the ring, undo every retained change,
// and replay the whole surviving branch. The two versions alternate.
private bool batches(int width, string timing, string depth)
{
    auto e = &ui.editor;
    e.load(source.content(),source.layers);
    if (!e.selectAll()) return false;
    copy.count = source.count;
    copy.items[0..source.count] = source.content()[];
    foreach (ref s; copy.items[0..width]) s.style.width += 1;
    bool changed;
    bool edit()
    {
        changed = !changed;
        return e.commitMany(changed ? copy.content() : source.content());
    }
    if (!edit()) return false;
    const cost = e.capacity().historyBytes-History.sizeof;
    if (!cost) return false;
    foreach (i; 1 .. History.limit) if (!edit()) return false;
    if (!measure(timing,6,&edit) || e.scene() != source.content()) return false;
    const retained = e.capacity().undo;
    const room = (History.byteBudget-History.sizeof)/cost;
    if (e.capacity().historyBytes != History.sizeof+retained*cost ||
        e.capacity().historyBytes > History.byteBudget) return false;
    if (width == source.count)
    {
        metric("group_B",cost);
        metric("retained_B",e.capacity().historyBytes);
        metric("budget_B",History.byteBudget);
    }
    if (retained != (room < History.limit ? room : History.limit)) return false;
    metric(depth,retained);
    foreach (i; 0 .. retained)
    {
        e.undo();
        if (e.scene() != (i%2 ? source.content() : copy.content()) ||
            e.selectionCount() != source.count) return false;
    }
    if (e.canUndo() || e.capacity().redo != retained) return false;
    foreach (i; 0 .. retained) e.redo();
    return !e.canRedo() && e.scene() == source.content() && e.selectionCount() == source.count;
}

// Same offscreen viewport and camera motion in both builds. Verify
// optimized pixels before measuring redraw without the readback.
private bool redraw()
{
    auto e = &ui.editor;
    e.load(source.content(),source.layers);
    const size = Pixels(960,688);
    CanvasProbe probe;
    scope(exit) { renderer.fullPass = false; renderer.discard(); probe.close(); }
    ui.resize(size.w,size.h,96);
    ui.showList(false);
    ui.view.fit();
    ui.editor.use(Tool.pan);
    if (!renderer.attachProbe(probe,size)) return false;
    ui.view.fitted = false;
    foreach (close; [false,true])
    {
        if (close) ui.view.zoom = 6;
        ui.view.center = Point(800,500);
        Block full, visible;
        scope(exit) { full.free(); visible.free(); }
        renderer.clearSnapshots();
        renderer.fullPass = true;
        if (!renderer.paint(null,size,ui) || !probe.capture(full)) return false;
        renderer.clearSnapshots();
        renderer.fullPass = false;
        if (!renderer.paint(null,size,ui) || !probe.capture(visible) || !sameBytes(full,visible))
            return false;
        if (close) metric("skipped",renderer.skippedRows());
        if (!measure(close ? "zoom_us" : "page_us",4,() {
            ui.view.center.x = ui.view.center.x == 800 ? 820 : 800;
            return renderer.paint(null,size,ui);
        })) return false;
    }
    return true;
}

private bool review(ref Block baseline, string label)
{
    auto e = &ui.editor;
    e.load(source.content(),source.layers);
    live.revision = 531;
    live.disk = Disk.current;
    live.tile = &renderTile;
    live.preview.render = &renderPng;
    scope(exit) live.discardProposal();
    if (!measure(label,1,() {
        auto w = Writer(reply[]);
        const accepted = live.request("propose-edit 531 0 0 40 40 200 1 1 1 move 1 1 0",
            w,working.ptr,baseline,*e,false);
        if (accepted || w.failed || !live.currentProposal(*e)) return false;
        live.discardProposal();
        return true;
    })) return false;
    return unchanged(working.ptr,baseline) && live.revision == 531 &&
        e.scene() == source.content() && !e.dirty() && !e.canUndo();
}

// Use all sixteen anchors and fractional coordinates to put pressure
// on decimal serialization. Then pad a valid project to the parser limit.
private bool fileBoundary()
{
    import studio.document : parse;
    foreach (i, ref s; source.items[0..source.count])
    {
        const x = 10+(i%64)*62;
        const y = 10+(i/64)*220;
        s.loop = Contour.init;
        foreach (k; 0 .. maxNodes)
        {
            const col = k < 8 ? k : 15-k;
            if (!s.loop.add(Point(x+2*col+1.0/7,y+(k < 8 ? 0 : 14)+1.0/11))) return false;
        }
    }
    Block data;
    if (!data.allocate(maxInput+1)) return false;
    scope(exit) data.free();
    auto w = Writer(data.bytes[0..maxInput]);
    if (!serialize(w,source.content(),source.layers) || w.used >= maxInput) return false;
    metric("denseFile_B",w.used);
    data.bytes[w.used..$] = ' ';
    return parse(data.bytes[0..maxInput],copy) && sameScene(source,copy) &&
        !parse(data.bytes[],copy) && sameScene(source,copy);
}

private int profile(int count)
{
    buildScene(count);
    line = Writer(report[]);
    line.add("Profile");
    metric("limit",maxCurves);
    metric("objects",count);
    if (!source.layers.valid() || !source.layers.ordered(source.content()) || !storage()) return 10;
    auto e = &ui.editor;
    e.load(source.content(),source.layers);
    if (!measure("select_us",80,() => e.selectAll() && e.selectionCount() == count)) return 11;
    if (!batches(1,"batch1_us","undo1")) return 12;
    if (!batches(64,"batch64_us","undo64")) return 13;
    if (!batches(count,"batchAll_us","undoAll")) return 14;
    if (!redraw()) return 15;
    {
        // Catch invalid construction separately from any filesystem failure.
        import studio.document : parse;
        Block serialized;
        if (!serialized.allocate(maxInput)) return 22;
        scope(exit) serialized.free();
        auto w = Writer(serialized.bytes);
        if (!serialize(w,source.content(),source.layers)) return 23;
        if (!parse(serialized.bytes[0..w.used],copy)) return 24;
        if (copy.layers != source.layers || copy.count != source.count) return 25;
        foreach (i; 0 .. count)
            if (!copy.items[i].equivalent(source.items[i])) return 10000+i;
    }
    Block baseline;
    scope(exit) baseline.free();
    if (!measure("save_us",1,() => saveProject(working.ptr,source.content(),&baseline,false,source.layers)))
        return 16;
    metric("file_B",baseline.bytes.length);
    metric("fileLimit_B",maxInput);
    if (!measure("open_us",2,() => loadProject(working.ptr,copy)) || !sameScene(source,copy)) return 17;
    if (count == maxCurves && !saveProjectCopy(count == 1024 ? small.ptr : large.ptr,
            source.content(),source.layers)) return 18;
    if (!review(baseline,"review_us")) return 19;
    buildScene(count,Page(4200,8000));
    if (!saveProject(working.ptr,source.content(),&baseline,true,source.layers) ||
        !review(baseline,"tallReview_us")) return 20;
    if (!fileBoundary()) return 26;
    return flush() ? 0 : 21;
}

private int run()
{
    static assert(maxCurves == 1024 || maxCurves == 2048);
    if (CoInitializeEx(null,2) < 0) return 1;
    scope(exit) CoUninitialize();
    scope(exit) renderer.close();
    scope(exit) ui.editor.releaseHistory();
    if (!renderer.initialize()) return 8;
    if (!QueryPerformanceFrequency(&hz) || hz.QuadPart <= 0) return 2;
    if (!loadProject("legacy.genart"w.ptr,copy) || copy.count != 137) return 3;
    static if (maxCurves == 1024)
    {
        if (GetFileAttributesW(large.ptr) != DWORD.max)
        {
            // The smaller reader must reject the larger project. Exercise
            // the file watcher too, leaving an approved project untouched.
            buildScene(1024);
            Block baseline;
            scope(exit) baseline.free();
            if (!loadProject(small.ptr,copy,&baseline) || !sameScene(source,copy)) return 4;
            ui.editor.load(copy.content(),copy.layers);
            live.revision = 72;
            if (loadProject(large.ptr,copy) || live.checkFile(large.ptr,baseline,ui.editor,false) ||
                live.disk != Disk.invalid || live.revision != 72 || ui.editor.canUndo() ||
                ui.editor.dirty() || ui.editor.scene() != source.content() ||
                ui.editor.layers != source.layers || !unchanged(small.ptr,baseline)) return 5;
            line = Writer(report[]);
            line.add("Profile rollback  legacy=137 preserved=1024 oversized=refused");
            return flush() ? 0 : 6;
        }
    }
    else
    {
        buildScene(1024);
        if (!loadProject(small.ptr,copy) || !sameScene(source,copy)) return 7;
    }
    if (GetFileAttributesW(working.ptr) != DWORD.max) return 9;
    int result = profile(1024);
    static if (maxCurves == 2048) if (!result) result = profile(2048);
    return result;
}

extern(C) void profileEntry()
{
    ExitProcess(run());
}
