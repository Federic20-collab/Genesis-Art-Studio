// SPDX-License-Identifier: 0BSD
module width_tests;

import studio.curves;
import studio.document : Document, Reader, Writer, loadProject, matchesDocument, parse, saveProjectCopy, serialize;
import studio.editor : Editor, ResizeResult;
import studio.platform.files : Block, unchanged, sameBytes, readProject;
import studio.platform.png : renderPng, renderTile;
import studio.preview : RasterFrame;
import studio.svg : writeSvg;
import studio.view : Point, Page, PageRegion, RegionScale, ResizeAnchor;
import core.sys.windows.winbase;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
import core.sys.windows.windef : DWORD;

// Test-StudioFiles supplies a private directory. The registered drawing
// is a read-only reference, never a save target.
private enum sample = "../../art/mira-001/Mira.genart"w;
private enum smallFile = "half.genart"w;
private enum svgFile = "half.svg"w;
private __gshared Document original, reopened;
private __gshared Editor e;
private __gshared char[1024] output;
private __gshared Writer line;

private void metric(string key, uint value)
{
    line.put(' '); line.add(key); line.put('='); line.number(value);
}

// Compare a 50% render of the original path to its fitted 100% render.
// The overshoot comparison uses the former whole-pixel rounding rule.
private bool compare(uint id, PageRegion box, string key)
{
    int i;
    while (i < e.count && e.strokes[i].id != id) ++i;
    if (i == e.count) return false;
    auto oldRounding = e.strokes[i];
    oldRounding.style.width += 0.5f;
    const area = PageRegion(box.x*2,box.y*2,box.width*2,box.height*2);
    RasterFrame scaled, actual;
    if (!scaled.crop(original.layers.page,area,RegionScale(50)) ||
        !actual.crop(e.layers.page,box)) return false;
    Block target, now, saved, exact, rounded;
    scope(exit) { target.free(); now.free(); saved.free(); exact.free(); rounded.free(); }
    const items = e.strokes[i..i+1];
    if (!renderPng(target,original.items[i..i+1],scaled) ||
        !renderPng(now,items,actual) ||
        !renderPng(saved,reopened.items[i..i+1],actual) || !sameBytes(now,saved) ||
        !renderTile(exact,items,e.layers.page,box) ||
        !renderTile(rounded,(&oldRounding)[0..1],e.layers.page,box) ||
        exact.bytes.length != rounded.bytes.length) return false;
    uint coverage, prior, changed;
    for (size_t j = 3; j < exact.bytes.length; j += 4)
    {
        const a = cast(ubyte)exact.bytes[j], b = cast(ubyte)rounded.bytes[j];
        coverage += a;
        prior += b;
        if (a != b) ++changed;
    }
    line.put(' '); line.add(key);
    metric("id",id);
    metric("differentAlpha",changed);
    metric("matches50pct",sameBytes(now,target) ? 1 : 0);
    return coverage && prior > coverage && changed && sameBytes(now,target);
}

private int halfPage()
{
    Block baseline, half;
    scope(exit) { baseline.free(); half.free(); }
    if (!loadProject(sample.ptr,original,&baseline) || original.count != 559 ||
        original.layers.page != Page(2400,3200)) return 10;
    e.load(original.content(),original.layers);
    if (e.resizeCanvas(Page(1200,1600),ResizeAnchor.topLeft,true) != ResizeResult.resized ||
        e.count != original.count || e.capacity().undo != 1) return 11;
    uint enabled, odd, exact;
    foreach (i, ref before; original.content())
    {
        const after = &e.strokes[i];
        if (after.id != before.id || before.style.paint != after.style.paint ||
            before.pressure != after.pressure || before.style.profile != after.style.profile) return 12;
        if (!before.style.paint.outline)
        {
            if (after.style.width != before.style.width) return 13;
            continue;
        }
        ++enabled;
        if (cast(uint)before.style.width % 2) ++odd;
        if (2*after.style.width == before.style.width) ++exact;
    }
    metric("outlines",enabled);
    metric("formerlyRounded",odd);
    metric("exact",exact);
    if (enabled != 269 || odd != 112 || exact != enabled) return 14;
    if (!saveProjectCopy(smallFile.ptr,e.scene(),e.layers) ||
        !loadProject(smallFile.ptr,reopened,&half) ||
        !matchesDocument(half.bytes,e.scene(),e.layers) ||
        half.bytes[0.."GenesisArtStudio 19".length] != "GenesisArtStudio 19") return 15;
    metric("file_B",cast(uint)half.bytes.length);
    if (!compare(98,PageRegion(650,355,100,100),"lash")) return 16;
    if (!compare(407,PageRegion(570,925,235,235),"thumb")) return 17;
    if (!compare(204,PageRegion(600,680,360,360),"stitch")) return 18;
    e.undo();
    if (e.dirty() || e.canUndo() || !matchesDocument(baseline.bytes,e.scene(),e.layers)) return 19;
    e.redo();
    if (e.canRedo() || !matchesDocument(half.bytes,e.scene(),e.layers)) return 20;
    if (e.resizeCanvas(original.layers.page,ResizeAnchor.topLeft,true) != ResizeResult.resized ||
        !matchesDocument(baseline.bytes,e.scene(),e.layers) || !unchanged(sample.ptr,baseline)) return 21;
    return 0;
}

private int precision()
{
    Stroke box;
    box.id = 1;
    box.defaultName();
    box.loop.box(Point(20,20),Point(120,120),false);
    box.style.width = 3;
    e.load((&box)[0..1]);
    if (!e.selectId(1)) return 30;
    e.stepWidth(-2.5f);
    if (e.shownWidth() != 0.5f || e.selectionWidth() != 0.5f || e.capacity().undo != 1) return 31;
    if (!writeSvg(svgFile.ptr,e.scene(),e.layers.page)) return 32;
    Block svg;
    scope(exit) svg.free();
    if (!readProject(svgFile.ptr,svg)) return 33;
    enum attr = "stroke-width=\"0.5\"";
    bool found;
    for (size_t i; i+attr.length <= svg.bytes.length; ++i)
        if (svg.bytes[i..i+attr.length] == attr) { found = true; break; }
    if (!found) return 34;
    // Format 19 needs a full layer table even on a default one-layer page.
    char[4096] buffer = void;
    auto w = Writer(buffer[]);
    if (!serialize(w,e.scene()) || !matchesDocument(buffer[0..w.used],e.scene())) return 35;
    buffer["GenesisArtStudio 1".length] = '8';
    if (parse(buffer[0..w.used],reopened)) return 36;
    e.undo();
    if (e.strokes[0] != box || e.dirty()) return 37;
    e.redo();
    if (e.shownWidth() != 0.5f) return 38;
    e.stepWidth(0.5f);
    w = Writer(buffer[]);
    enum prefix = "GenesisArtStudio 1\n";
    if (!serialize(w,e.scene()) || buffer[0..prefix.length] != prefix ||
        !matchesDocument(buffer[0..w.used],e.scene())) return 39;
    foreach (i; 1 .. 193)
    {
        const width = i*0.5f;
        w = Writer(buffer[]);
        w.lineWidth(width);
        auto r = Reader(buffer[0..w.used]);
        if (w.failed || r.lineWidth() != width || r.failed) return 40;
    }
    // A quarter-pixel tie goes up. Other fractions round just once.
    foreach (width; [3,5,7])
    {
        box.style.width = width;
        e.load((&box)[0..1]);
        if (e.resizeCanvas(Page(400,250),ResizeAnchor.topLeft,true) != ResizeResult.resized ||
            e.strokes[0].style.width != (width+1)*0.25f) return 41;
    }
    box.style.width = 5;
    e.load((&box)[0..1]);
    if (e.resizeCanvas(Page(533,334),ResizeAnchor.topLeft,true) != ResizeResult.resized ||
        e.strokes[0].style.width != 1.5f) return 42;
    box.style.width = 48.5f;
    e.load((&box)[0..1]);
    if (e.resizeCanvas(Page(3200,2000),ResizeAnchor.topLeft,true) != ResizeResult.tooWide ||
        e.canUndo() || e.dirty() || e.strokes[0] != box) return 43;
    return 0;
}

private int run()
{
    if (GetFileAttributesW(smallFile.ptr) != DWORD.max || GetFileAttributesW(svgFile.ptr) != DWORD.max) return 1;
    if (CoInitializeEx(null,2) < 0) return 2;
    scope(exit) CoUninitialize();
    scope(exit) e.releaseHistory();
    line = Writer(output[]);
    line.add("Widths");
    const result = halfPage();
    if (!result)
    {
        const detail = precision();
        if (detail) return detail;
        line.add(" steps=192 rollback=preserved");
    }
    line.put('\n');
    DWORD written;
    if (line.failed || !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),output.ptr,cast(uint)line.used,&written,null)
        || written != line.used) return 3;
    return result;
}

extern(C) void widthEntry()
{
    ExitProcess(run());
}
