// SPDX-License-Identifier: 0BSD
module production_tests;

import studio.curves : Stroke, maxCurves, Samples;
import studio.layers : LayerStack, maxLayers, layerName;
import studio.document : Document, Writer, loadProject, saveProjectCopy;
import studio.editor : Tool;
import studio.workspace : Workspace, Renderer;
import studio.platform.png : CanvasProbe, writePng;
import studio.platform.direct2d : Pixels;
import studio.platform.files : Block, sameBytes;
import studio.transform : boundsOf;
import studio.view : Page, Point;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
import core.sys.windows.windef : DWORD;
import core.sys.windows.winbase;
import core.sys.windows.winnt : LARGE_INTEGER;

private __gshared Workspace ui;
private __gshared Renderer renderer;
private __gshared Document source, reopened;
private __gshared LARGE_INTEGER hz;
private __gshared char[1024] line;
private __gshared Writer report;
private __gshared Samples samples;
private enum page = Page(8192,8192);
private enum size = Pixels(960,688);
private enum path = "dense.genart"w;
private enum image = "dense.png"w;

private long stamp()
{
    LARGE_INTEGER t;
    QueryPerformanceCounter(&t);
    return t.QuadPart;
}

private void metric(string key, size_t n)
{
    report.put(' '); report.add(key); report.put('='); report.number(cast(uint)n);
}

private uint us(long start)
{
    return cast(uint)((stamp()-start)*1_000_000.0/hz.QuadPart);
}

private void build()
{
    source.count = maxCurves;
    source.layers.page = page;
    source.layers.count = maxLayers;
    foreach (i; 0 .. maxLayers)
    {
        auto row = &source.layers.rows[i];
        row.id = i+1;
        wchar[2] name = ['L',cast(wchar)(0x410+i)];
        row.name = layerName(name[]);
    }
    foreach (i, ref s; source.items)
    {
        const col = i%64, row = i/64;
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.loop.box(Point(col*128+4,row*256+4),Point(col*128+124,row*256+252),false);
        s.style.paint.outline = s.style.paint.solid = true;
        s.style.paint.stroke = 0x192442;
        s.style.paint.fill = cast(uint)(0x407000+i);
        s.style.width = 2;
        source.layers.bind(cast(int)(i*maxLayers/maxCurves),s);
    }
    ui.editor.load(source.content(),source.layers);
    ui.resize(size.w,size.h,96);
    ui.syncPage();
    ui.showList(false);
    ui.editor.use(Tool.pan);
    ui.view.fit();
    ui.view.fitted = false;
    ui.view.zoom = 1;
    ui.view.center = Point(4096,4096);
}

// A disposable broad phase for a stable, opaque set. Compare the selected
// indices with the editor without reusing an index after a document edit.
private int indexTest()
{
    enum across = 16;
    static __gshared uint[maxCurves/32][across*across] grid;
    const start = stamp();
    foreach (i,ref s; source.content())
    {
        auto b = boundsOf(s,true);
        foreach (y; cast(int)(b.top/512) .. cast(int)(b.bottom/512)+1)
            foreach (x; cast(int)(b.left/512) .. cast(int)(b.right/512)+1)
                grid[y*across+x][i/32] |= 1u << (i%32);
    }
    metric("indexBuild_us",us(start));
    Point[256] points;
    int[256] expected;
    foreach (i,ref p; points)
    {
        const k = (i*977)%maxCurves;
        p = Point((k%64)*128+64,(k/64)*256+128);
        expected[i] = cast(int)k;
    }
    const linear = stamp();
    foreach (i,p; points) if (ui.editor.pick(ui.view,ui.view.screen(p)) != expected[i]) return 10;
    metric("linear256_us",us(linear));
    const indexed = stamp();
    foreach (i,p; points)
    {
        const bucket = cast(int)p.y/512*across+cast(int)p.x/512;
        int found = -1;
        foreach_reverse (word; 0 .. maxCurves/32)
        {
            const mask = grid[bucket][word];
            if (!mask) continue;
            foreach_reverse (bit; 0 .. 32)
            {
                if (!(mask & (1u << bit))) continue;
                const k = 32*word+bit;
                if (samples.hit(source.items[k],p,5/ui.view.scale(),ui.view.zoom)) { found = k; break; }
            }
            if (found >= 0) break;
        }
        if (found != expected[i]) return 11;
    }
    metric("indexed256_us",us(indexed));
    return 0;
}

private int display()
{
    CanvasProbe probe;
    scope(exit) { renderer.discard(); probe.close(); }
    if (!renderer.attachProbe(probe,size)) return 12;
    Block full, clipped, revised, clean;
    scope(exit) { full.free(); clipped.free(); revised.free(); clean.free(); }
    renderer.fullPass = true;
    const start = stamp();
    if (!renderer.paint(null,size,ui) || !probe.capture(full)) return 13;
    metric("coldRead_us",us(start));
    renderer.fullPass = false;
    renderer.clearSnapshots();
    if (!renderer.paint(null,size,ui) || !probe.capture(clipped) || !sameBytes(full,clipped)) return 14;
    metric("skipped",renderer.skippedRows());
    if (renderer.skippedRows() < 1800) return 15;
    const begin = stamp();
    foreach (i; 0 .. 32)
    {
        ui.view.center.x = i%2 ? 4096 : 4112;
        if (!renderer.paint(null,size,ui)) return 16;
    }
    metric("panFrame_us",us(begin)/32);
    // Compare a changed cached tile after a pan with a complete rebuild
    // on freshly allocated rendering resources.
    ui.editor.strokes[32+16*64].style.paint.fill = 0xf66b27;
    if (!renderer.paint(null,size,ui) || !probe.capture(revised) || sameBytes(full,revised)) return 17;
    renderer.discard();
    probe.close();
    renderer.fullPass = true;
    if (!renderer.attachProbe(probe,size) || !renderer.paint(null,size,ui) ||
        !probe.capture(clean) || !sameBytes(clean,revised)) return 18;
    return 0;
}

// Probe contiguous path storage outside the editor ABI. No higher document
// limit is advertised based on a storage-only experiment.
private bool storage(uint count)
{
    Block block;
    if (!block.allocate(count*Stroke.sizeof)) return false;
    scope(exit) block.free();
    auto records = (cast(Stroke*)block.bytes.ptr)[0..count];
    foreach (i, ref s; records)
    {
        s = source.items[i%maxCurves];
        s.id = cast(uint)(i+1);
        s.layer = cast(uint)(i*256/count+1);
    }
    const start = stamp();
    uint hits;
    foreach (i, ref s; records)
    {
        if (s.id != i+1 || !s.layer || s.layer > 256) return false;
        if (samples.hit(s,Point(64,128),2,1)) ++hits;
    }
    metric("rows",count);
    metric("storage_B",block.bytes.length);
    metric("scan_us",us(start));
    return hits == (count+maxCurves-1)/maxCurves;
}

private int run()
{
    if (CoInitializeEx(null,2) < 0) return 1;
    scope(exit) CoUninitialize();
    if (!renderer.initialize()) return 2;
    scope(exit) { renderer.close(); ui.editor.releaseHistory(); }
    if (!QueryPerformanceFrequency(&hz) || hz.QuadPart <= 0) return 3;
    report = Writer(line[]);
    report.add("Production");
    build();
    if (!source.layers.valid() || !source.layers.ordered(source.content())) return 4;
    metric("objects",source.count);
    metric("layers",source.layers.count);
    if (auto code = indexTest()) return code;
    if (auto code = display()) return code;
    foreach (n; [5000u,10000u,25000u,50000u]) if (!storage(n)) return 19;
    if (!saveProjectCopy(path.ptr,source.content(),source.layers) ||
        !loadProject(path.ptr,reopened) || reopened.layers != source.layers ||
        reopened.content() != source.content()) return 20;
    const start = stamp();
    if (GetFileAttributesW(image.ptr) != DWORD.max || !writePng(image.ptr,reopened.content(),page)) return 21;
    metric("png_us",us(start));
    report.put('\n');
    DWORD written;
    return report.failed || !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),line.ptr,
        cast(uint)report.used,&written,null) || written != report.used ? 22 : 0;
}

extern(C) void productionEntry() { ExitProcess(run()); }
