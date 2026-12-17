// SPDX-License-Identifier: 0BSD
module document_tests;

import studio.curves;
import studio.view;
import studio.preview : RasterFrame, PixelMap, Pixel, PngResult;
import studio.editor;
import studio.layers;
import studio.document;
import studio.svg;
import studio.platform.png;
import studio.platform.files;
import core.sys.windows.winbase : ExitProcess, GetFileAttributesW;
import studio.contour : maxNodes;

private __gshared Document doc;
private __gshared Editor e;
private __gshared View v;
private __gshared char[maxInput] scratch;

// Compare the saved file with the same white frame used for Live previews.
private bool whiteExport(const(wchar)* path, Page pixels)
{
    RasterFrame frame;
    if (!frame.fitPage(e.layers.page,pixels,ResizeAnchor.center)) return false;
    frame.paper = true;
    Block preview;
    scope(exit) preview.free();
    return writePngAtSize(path,e.scene(),e.layers.page,pixels,ResizeAnchor.center,PngMode.white) &&
           renderPng(preview,e.scene(),frame) && unchanged(path,preview);
}

private bool trimExport(const(wchar)* path, Page pixels)
{
    RasterFrame frame;
    if (!frame.fitPage(e.layers.page,pixels,ResizeAnchor.center)) return false;
    frame.trim = true;
    PngResult disk, live;
    Block preview;
    scope(exit) preview.free();
    return writePngAtSize(path,e.scene(),e.layers.page,pixels,ResizeAnchor.center,PngMode.trimmed,&disk) &&
           renderPng(preview,e.scene(),frame,&live) && disk == live && !disk.empty && disk.width && disk.height &&
           disk.width <= pixels.width && disk.height <= pixels.height && unchanged(path,preview);
}

// Match the assistant's scaled crop, including encoded dimensions and background.
private bool regionExport(const(wchar)* path, PageRegion box, PngMode mode, uint scale = 100)
{
    return sizedRegion(path,box,mode,RegionScale(scale),(box.width*scale+99)/100,
                       (box.height*scale+99)/100,scale/100.0);
}

private bool sizedRegion(const(wchar)* path, PageRegion box, PngMode mode,
                         RegionScale scale, uint w, uint h, double zoom)
{
    RasterFrame frame;
    if (!frame.crop(e.layers.page,box,scale) || frame.zoom != zoom || frame.x != box.x || frame.y != box.y ||
        frame.width != w || frame.height != h || frame.clipPage || frame.offset != Point.init) return false;
    frame.paper = mode == PngMode.white;
    frame.trim = mode == PngMode.trimmed;
    Block preview;
    scope(exit) preview.free();
    PngResult disk, live;
    if (!writePngRegion(path,e.scene(),e.layers.page,box,mode,&disk,scale) ||
        !renderPng(preview,e.scene(),frame,&live) || disk != live || !unchanged(path,preview)) return false;
    return mode == PngMode.trimmed || disk == PngResult(w,h);
}

private int decimals()
{
    char[96] buffer = void;
    ulong seed = 92;
    foreach (i; 0 .. 12000)
    {
        seed = seed*6364136223846793005UL+1;
        double x = cast(int)(seed>>32) / 158824.9;
        if (i%2) x *= 1e-14;
        if (i%7 == 0) x *= 1e-290;
        auto w = Writer(buffer[]);
        w.decimal(x);
        auto r = Reader(buffer[0..w.used]);
        if (w.failed || r.decimal() != x || r.failed) return 1;
    }
    return 0;
}

private bool drag(double x, double y, double u, double z)
{
    if (!e.begin(v,Point(x,y),false,true)) return false;
    e.move(v,Point(u,z));
    e.finish();
    return true;
}

private int roundTrip()
{
    v.resize(Sheet.width,Sheet.height,0,1);
    v.actualSize();
    if (e.dirty() || !drag(100,300,900,300) || !e.dirty()) return 2;
    if (!e.begin(v,e.strokes[0].h1)) return 3;
    e.move(v,Point(233.251993473311,31.25)); e.finish();
    const curve = e.strokes[0];
    e.undo(); e.redo();
    if (e.strokes[0] != curve) return 4;
    if (!e.rename("Bend & <線>"w) || e.rename(" "w) || e.rename("bad\nname"w)) return 5;
    e.use(Tool.ellipse);
    if (!drag(300,200,700,600)) return 6;
    e.appearance(false,true);
    if (!e.rename("Solid"w)) return 7;
    e.use(Tool.box);
    if (!drag(650,400,1200,850)) return 8;
    e.appearance(true,false);
    e.stepWidth(8);
    auto w = Writer(scratch[]);
    if (!serialize(w,e.strokes[0..e.count])) return 9;
    if (!parse(scratch[0..w.used],doc) || doc.count != 3) return 10;
    if (doc.items[0] != e.strokes[0] || doc.items[1].loop != e.strokes[1].loop ||
        doc.items[1].style != e.strokes[1].style || doc.items[2].loop != e.strokes[2].loop ||
        doc.items[2].style != e.strokes[2].style) return 11;
    auto w2 = Writer(scratch[w.used..$]);
    if (!serialize(w2,doc.content()) || w2.used != w.used) return 12;
    foreach (i; 0 .. w.used) if (scratch[i] != scratch[w.used+i]) return 13;
    e.markSaved();
    if (e.dirty()) return 14;
    e.undo();
    if (!e.dirty()) return 15;
    e.redo();
    if (e.dirty()) return 16;
    e.undo(); e.stepWidth(3);
    if (!e.dirty() || e.canRedo()) return 17;
    e.load(doc.content());
    if (e.dirty() || e.canUndo() || e.count != 3) return 18;
    e.use(Tool.curve);
    if (!drag(100,750,450,790) || e.strokes[3].id != 4) return 19;
    e.undo();
    v.wheel(Point(170,300),590);
    v.pan(250,300);
    if (e.dirty() || e.count != 3) return 20;
    return 0;
}

private int invalidFiles()
{
    enum head = "GenesisArtStudio 1 canvas 1600 1000 objects ";
    enum shape = "shape 2 \"A\" width 18 taper even stroke #234567 on fill #ffabcd off ";
    enum curve = "curve 7 \"B\" width 3 taper both stroke #000000 on fill #ffffff on cubic ";
    enum line = curve ~ "100 100 200 200 300 300 400 400 ";
    foreach (s; ["","GenesisArtStudio 2",head ~ "1025 end",head ~ "0 end garbage",
                  head ~ "2 " ~ line ~ line ~ "end",head ~ "1 " ~ shape ~ "nodes 17 end",
                  head ~ "1 " ~ curve ~ "NaN 100 100 100 100 100 100 100 end",
                  head ~ "1 " ~ curve ~ "0 0 0 0 0 0 1601 1 end",head ~ "1 " ~ line,
                  head ~ "1 " ~ curve ~ "1e500 0 0 0 0 0 0 0 end",
                  head ~ "1 curve 0 \"Anon\" width 5 taper end stroke #000000 on fill #ffffff off cubic 0 0 0 0 0 0 0 0 end"])
        if (parse(s,doc)) return 21;
    enum start = "GenesisArtStudio 2 canvas 1600 1000 objects 1 curve 7 \"Marked\" ";
    enum tail = " width 3 taper both stroke #000000 on fill #ffffff on cubic 100 100 200 200 300 300 400 400 end";
    foreach (s; [start ~ tail,start ~ "state visible broken" ~ tail,
                  start ~ "state hidden locked locked" ~ tail,start ~ "state wrong editable" ~ tail,
                  head ~ "1 curve 7 \"Marked\" state visible locked" ~ tail])
        if (parse(s,doc)) return 40;
    if (!parse(start ~ "state hidden editable" ~ tail,doc) ||
        !doc.items[0].hidden || doc.items[0].locked) return 41;
    enum grouped = "GenesisArtStudio 3 canvas 1600 1000 objects 1 curve 7 \"Marked\" state visible editable ";
    foreach (s; [grouped ~ tail,grouped ~ "group \"\"" ~ tail,grouped ~ "group \" invalid\"" ~ tail,
                  grouped ~ "group missing" ~ tail,grouped ~ "group - group -" ~ tail,
                  start ~ "state visible editable group \"bad\"" ~ tail])
        if (parse(s,doc)) return 44;
    if (!parse(grouped ~ "group \"Group 1\"" ~ tail,doc) || doc.items[0].group[6] != '1' ||
        !parse(grouped ~ "group -" ~ tail,doc) || doc.items[0].group[0]) return 45;
    enum v4 = "GenesisArtStudio 4 canvas 1600 1000 objects 1 curve 7 \"Marked\" ";
    enum state = "state visible editable ";
    enum fields = state ~ "group - opacity ";
    static foreach (s; ["","0","50 101","-1 75","25.2 50","1 2 3","100 100 opacity 1 1"])
        if (parse(v4 ~ fields ~ s ~ tail,doc)) return 48;
    static foreach (s; [v4 ~ state ~ "group -",v4 ~ state ~ "opacity 40 20",
                  v4 ~ "group - opacity 40 20",grouped ~ "group - opacity 50 50"])
        if (parse(s ~ tail,doc)) return 49;
    if (!parse(v4 ~ state ~ "group \"線線線線線線線線線線線線線線線線線線線線線線線線線線線線線線線線\" opacity 0 75" ~ tail,doc) ||
        doc.items[0].groupName().length != 32 || doc.items[0].style.paint.strokeOpacity ||
        doc.items[0].style.paint.fillOpacity != 75) return 50;
    enum v5 = "GenesisArtStudio 5 canvas 1600 1000 objects 1 ";
    enum paint = " state visible editable group - opacity 100 50 width 4 taper even stroke #222222 on fill #ffffff on ";
    enum begin = v5 ~ "shape 1 \"S\"" ~ paint;
    enum nodes = " nodes 2 node 2 3 2 3 5 5 node 10 5 10 5 13 3 end";
    static foreach (s; ["","gradient flat","gradient linear #123456 0 0 0 0","gradient radial #ffXXff 0 0 1 1",
                         "gradient solid 1","gradient radial #112233 0 0 0 0.001","gradient linear #fff000 100001 0 1 1"])
        if (parse(begin ~ s ~ nodes,doc)) return 52;
    if (parse(v5 ~ "curve 2 \"C\"" ~ paint ~ "gradient linear #112233 0 0 1 1 cubic 1 1 1 1 3 3 3 3 end",doc) ||
        !parse(begin ~ "gradient radial #cc77ff -25 30 55.25 90" ~ nodes,doc) ||
        doc.items[0].gradient != Gradient(FillKind.radial,0xcc77ff,Point(-25,30),Point(55.25,90))) return 53;
    enum v6 = "GenesisArtStudio 6 canvas 1600 1000 objects 1 shape 1 \"S\"" ~ paint ~
              "gradient linear #123456 0 0 100 0 ";
    static foreach (s; ["","stops 1 0 #ffffff 100","stops 9","stops 2 0 #ffffff 0 99 #123456 100",
        "stops 2 0 #ffffff 30 100 #ff22cc 50","stops 2 0 #cc3333 100 100 #123456 100",
        "stops 2 1 #ffffff 100 100 #123456 100","stops 2 0 #ffffff 101 100 #123456 100",
        "stops 3 0 #ffffff 100 50 #fffddd 77","stops 4 0 #ffffff 100 30 #abcdef 50 30 #222222 20 100 #123456 10",
        "stops 3 0 #ffffff 100 50 #ffffff 0.1 100 #123456 100"])
        if (parse(v6 ~ s ~ nodes,doc)) return 56;
    if (!parse(v6 ~ "stops 3 0 #ffffff 80 37 #ffaaee 25 100 #123456 0" ~ nodes,doc) ||
        doc.items[0].gradient.middle[0] != ColorStop(37,0xffaaee,25)) return 57;
    enum v7 = "GenesisArtStudio 7 canvas 1600 1000 objects 1 ";
    enum base = v7 ~ "curve 7 \"Marked\" " ~ fields ~ "50 100 ";
    enum style = " width 10 taper even stroke #112233 on fill #ffffff off ";
    enum path = "cubic 1 1 1 1 2 2 2 2 end";
    static foreach (s; ["","coat","coat -1","coat 2049","coat 1.5","coat 1 coat 1"])
        if (parse(base ~ s ~ style ~ "gradient solid " ~ path,doc)) return 61;
    if (parse(base ~ "coat 1" ~ style ~ path,doc) ||
        parse(v7 ~ "shape 1 \"S\" " ~ fields ~ "50 100 coat 1" ~ style ~ "gradient solid" ~ nodes,doc) ||
        parse(v7 ~ "shape 1 \"S\" " ~ fields ~ "50 100 coat 0" ~ style ~
              "gradient linear #123456 0 0 100 0" ~ nodes,doc) ||
        !parse(base ~ "coat 2048" ~ style ~ "gradient solid " ~ path,doc) ||
        doc.items[0].coat != maxCurves) return 62;
    enum v8 = "GenesisArtStudio 8 canvas 1600 1000 objects 1 ";
    enum trimmed = v8 ~ "curve 7 \"Marked\" " ~ fields ~ "50 100 coat 0 ";
    enum tapered = " width 10 taper both stroke #112233 on fill #ffffff off gradient solid ";
    static foreach (s; ["","range 0","range 0 0","range -1 1","range 0 1.5","range 0.6 0.5","range nan 1"])
        if (parse(trimmed ~ s ~ tapered ~ path,doc)) return 67;
    if (parse(trimmed ~ "range 0 0.5" ~ style ~ "gradient solid " ~ path,doc) ||
        parse(v8 ~ "shape 1 \"S\" " ~ fields ~ "50 100 coat 0 range 0 0.5" ~ tapered ~ nodes,doc) ||
        parse(base ~ "coat 0 range 0 1" ~ tapered ~ path,doc) ||
        !parse(trimmed ~ "range 0 0.5" ~ tapered ~ path,doc)) return 68;
    enum v9 = "GenesisArtStudio 9 canvas 1600 1000 objects 1 ";
    enum weighted = v9 ~ "curve 7 \"Marked\" " ~ fields ~ "50 100 coat 0 range 0 1 ";
    enum values = "pressure 0 1 5 10 30 80 100 80 30 10 5";
    static foreach (s; ["","pressure 0 1 1 2 3 4 5 6 7 8","pressure 0 1 0 2 3 4 5 6 7 8 9",
                       "pressure 0 1 1 2 3 4 101 6 7 8 9","pressure 0.8 0.2 1 2 3 4 5 6 7 8 9",
                       "pressure 0 1.1 1 2 3 4 5 6 7 8 9","pressure 0 1 1 2 3 4 5 6 7 8 9 10"])
        if (parse(weighted ~ s ~ tapered ~ path,doc)) return 71;
    if (parse(v9 ~ "shape 1 \"S\" " ~ fields ~ "50 100 coat 0 range 0 1 " ~ values ~ tapered ~ nodes,doc) ||
        parse(trimmed ~ "range 0 1 " ~ values ~ tapered ~ path,doc) ||
        !parse(weighted ~ values ~ tapered ~ path,doc)) return 72;
    if (e.count != 3 || e.dirty()) return 22;
    if (!parse(head ~ "0 end",doc) || doc.count != 0) return 23;
    return 0;
}

private int files()
{
    enum project = "phase004-test.genart"w;
    enum svg = "phase004-test.svg"w;
    enum png = "phase004-test.png"w;
    // Even standalone runs must not overwrite previously existing user files.
    enum white = "phase010-white.png"w;
    enum alpha = "phase010-alpha.png"w;
    enum blendPng = "phase016-alpha.png"w;
    enum blendSvg = "phase016-alpha.svg"w;
    enum rampPng = "phase017-gradient.png"w;
    enum rampSvg = "phase017-gradient.svg"w;
    enum rampCrop = "phase017-crop.png"w;
    enum stopPng = "phase018-stops.png"w;
    enum stopSvg = "phase018-stops.svg"w;
    enum stopCrop = "phase018-crop.png"w;
    foreach (path; [project,svg,png,white,alpha,blendPng,blendSvg,rampPng,rampSvg,rampCrop,stopPng,stopSvg,stopCrop])
        if (GetFileAttributesW(path.ptr) != uint.max) return 37;
    const items = e.strokes[0..e.count];
    Block baseline;
    scope(exit) baseline.free();
    const rev = e.revision(), dirty = e.dirty();
    const selected = e.selected;
    const canUndo = e.canUndo(), canRedo = e.canRedo();
    if (!saveProjectCopy(project.ptr,items,e.layers) || !loadProject(project.ptr,doc,&baseline) ||
        doc.count != e.count || doc.layers != e.layers || doc.content() != items) return 401;
    if (saveProjectCopy(project.ptr,null) || !unchanged(project.ptr,baseline) ||
        e.revision() != rev || e.dirty() != dirty || e.selected != selected ||
        e.canUndo() != canUndo || e.canRedo() != canRedo) return 402;
    if (!saveProject(project.ptr,items,&baseline) || !unchanged(project.ptr,baseline)) return 24;
    if (writeFile(project.ptr,"collision",false)) return 25;
    if (!loadProject(project.ptr,doc) || doc.count != 3 || doc.items[0] != items[0]) return 26;
    // A hidden opaque rectangle covers the entire image. Any leakage
    // into SVG or PNG is caught by the path and pixel checks.
    doc.items[1].locked = true;
    doc.items[3] = doc.items[1];
    doc.items[3].id = 4;
    doc.items[3].hidden = true;
    doc.items[3].style.paint.fill = 0xff00ff;
    doc.items[3].loop.box(Point(0,0),Point(Sheet.width,Sheet.height),false);
    doc.count = 4;
    if (!saveProject(project.ptr,doc.content()) || !loadProject(project.ptr,doc) ||
        doc.count != 4 || doc.items[1].hidden || !doc.items[1].locked ||
        !doc.items[3].hidden || !doc.items[3].locked || doc.items[3].style.paint.fill != 0xff00ff)
        return 38;
    const other = doc.items[1];
    if (!doc.items[0].setGroup("Iris & <\u7dda>"w)) return 46;
    const grouped = doc.items[0];
    if (!saveProject(project.ptr,doc.content()) || !loadProject(project.ptr,doc) ||
        doc.count != 4 || doc.items[0] != grouped || doc.items[1] != other ||
        !doc.items[3].hidden || !doc.items[3].locked) return 47;
    if (!writeSvg(svg.ptr,doc.content())) return 27;
    if (!writePng(png.ptr,doc.content())) return 28;
    Block preview;
    scope(exit) preview.free();
    RasterFrame area;
    area.width = 800;
    area.height = 500;
    area.zoom = 0.5;
    area.paper = true;
    if (!renderPng(preview,doc.content(),area) || !writeFile(white.ptr,preview.bytes,false)) return 42;
    preview.free();
    area = RasterFrame(200,350,800,400,2,false);
    if (!renderPng(preview,doc.content(),area) || !writeFile(alpha.ptr,preview.bytes,false)) return 43;
    if (!saveProject(project.ptr,items) || !unchanged(project.ptr,baseline)) return 39;
    doc.items[0].a.x = -1;
    if (saveProject(project.ptr,doc.content()) || !unchanged(project.ptr,baseline)) return 29;
    if (!saveProject(project.ptr,null) || unchanged(project.ptr,baseline)) return 30;
    if (!saveProject(project.ptr,items) || !loadProject(project.ptr,doc) ||
        !unchanged(project.ptr,baseline)) return 31;

    // Overlap two translucent fills, and sample the outline and ribbon separately.
    foreach (i; 0 .. 3)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
    }
    auto red = &doc.items[0], blue = &doc.items[1], line = &doc.items[2];
    red.loop.box(Point(100,100),Point(400,400),false);
    red.style.paint.fill = 0xff0000;
    red.style.paint.fillOpacity = 50;
    red.style.paint.outline = false;
    blue.loop.box(Point(300,200),Point(600,500),false);
    blue.style.paint.fill = 0x0000ff;
    blue.style.paint.fillOpacity = 50;
    blue.style.paint.stroke = 0x00ff00;
    blue.style.paint.strokeOpacity = 25;
    blue.style.width = 20;
    line.span(Point(100,650),Point(700,650));
    line.style.paint.stroke = 0;
    line.style.paint.strokeOpacity = 40;
    line.style.profile = Profile.even;
    line.style.width = 40;
    if (!saveProject(project.ptr,doc.content()) || !loadProject(project.ptr,doc) ||
        doc.count != 3 || red.style.paint.fillOpacity != 50 || blue.style.paint.strokeOpacity != 25 ||
        line.style.paint.strokeOpacity != 40 || !writeSvg(blendSvg.ptr,doc.content()) ||
        !writePng(blendPng.ptr,doc.content())) return 51;

    red.gradient = Gradient(FillKind.linear,0x0000ff,Point(150,200),Point(350,200));
    red.style.paint.fillOpacity = 100;
    blue.loop.box(Point(500,100),Point(900,500),false);
    blue.style.paint.fill = 0xffffff;
    blue.gradient = Gradient(FillKind.radial,0x000000,Point(700,300),Point(850,300));
    blue.setGroup("Shade"w);
    blue.locked = true;
    doc.items[3] = *blue;
    doc.items[3].id = 4;
    doc.items[3].hidden = true;
    doc.count = 4;
    const one = *red, two = *blue;
    if (!saveProject(project.ptr,doc.content()) || !loadProject(project.ptr,doc) ||
        doc.count != 4 || !red.equivalent(one) || !blue.equivalent(two) || line.gradient.active() ||
        !doc.items[3].hidden || !writeSvg(rampSvg.ptr,doc.content()) ||
        !writePng(rampPng.ptr,doc.content())) return 54;
    preview.free();
    area = RasterFrame(100,100,600,600,2,false);
    if (!renderPng(preview,doc.content(),area) || !writeFile(rampCrop.ptr,preview.bytes,false)) return 55;

    red.gradient.interior = 1;
    red.gradient.middle[0] = ColorStop(50,0x00ff00,50);
    red.gradient.endOpacity = 0;
    blue.gradient.interior = 2;
    blue.gradient.middle[0] = ColorStop(30,0xff00ff,50);
    blue.gradient.middle[1] = ColorStop(75,0x00ffff,100);
    blue.gradient.endOpacity = 0;
    const multi = *red, glow = *blue;
    if (!saveProject(project.ptr,doc.content()) || !loadProject(project.ptr,doc) ||
        !red.equivalent(multi) || !blue.equivalent(glow) || line.gradient.active() ||
        !doc.items[3].hidden || !writeSvg(stopSvg.ptr,doc.content()) ||
        !writePng(stopPng.ptr,doc.content())) return 58;
    preview.free();
    if (!renderPng(preview,doc.content(),area) || !writeFile(stopCrop.ptr,preview.bytes,false)) return 59;
    return 0;
}

private int sharedOpacity()
{
    enum svg = "phase023-coats.svg"w;
    enum png = "phase023-coats.png"w;
    enum zoom = "phase023-zoom.png"w;
    foreach (path; [svg,png,zoom])
        if (GetFileAttributesW(path.ptr) != uint.max) return 63;

    // Draw both right angles with the same paint and group. The first
    // uses one coat. The second keeps the normal overlap of two marks.
    doc.count = 6;
    foreach (i; 0 .. doc.count)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
        s.setGroup("Ink & wash"w);
        s.style.profile = Profile.even;
        s.style.width = 32;
        s.style.paint.stroke = 0xff0000;
        s.style.paint.strokeOpacity = 50;
        s.coat = i < 2 ? 1 : i >= 4 ? 2 : 0;
        const x = 200 + (i/2)*300;
        if (i%2) s.span(Point(x,200),Point(x,350));
        else s.span(Point(x-100,200),Point(x,200));
    }
    doc.items[1].locked = true;
    doc.items[5].style.paint.strokeOpacity = 25;
    auto w = Writer(scratch[]);
    if (!serialize(w,doc.content()) || scratch[signature.length-1] != '7' || !parse(scratch[0..w.used],doc) ||
        doc.items[1].coat != 1 || doc.items[3].coat || doc.items[4].coat != 2) return 64;
    if (!writeSvg(svg.ptr,doc.content()) || !writePng(png.ptr,doc.content())) return 65;
    Block preview;
    scope(exit) preview.free();
    auto area = RasterFrame(150,150,300,300,3,true);
    if (!renderPng(preview,doc.content(),area) || !writeFile(zoom.ptr,preview.bytes,false)) return 66;
    return layerOpacity();
}

// Reuse the shared and separate corners, then add overlapping opaque fills.
// An opacity applied to every object separately would darken the overlap.
private int layerOpacity()
{
    v.resize(Sheet.width,Sheet.height,0,1);
    v.actualSize();
    enum svg = "phase032-layers.svg"w;
    enum png = "phase032-layers.png"w;
    enum crop = "phase032-crop.png"w;
    foreach (path; [svg,png,crop])
        if (GetFileAttributesW(path.ptr) != uint.max) return 109;
    foreach (i; 6 .. 8)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
        const x = 100+200*(i-6);
        s.loop.box(Point(x,600),Point(x+300,800),false);
        s.style.paint.outline = false;
        s.style.paint.solid = true;
        s.style.paint.fill = i == 6 ? 0xff0000 : 0x0000ff;
    }
    doc.count = 8;
    e.load(doc.content());
    const original = e.strokes[7];
    if (!e.beginLayerOpacity()) return 110;
    e.previewLayerOpacity(19);
    e.previewLayerOpacity(50);
    if (e.scene()[7].layerOpacity != 50 || e.strokes[7] != original || e.dirty()) return 111;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(350,700),p) ||
        p.rgb != 0x0000ff || p.alpha < 127 || p.alpha > 128) return 112;
    e.cancel();
    if (e.dirty() || e.canUndo() || e.scene()[7] != original) return 113;
    if (!e.beginLayerOpacity()) return 114;
    e.previewLayerOpacity(4);
    e.previewLayerOpacity(50);
    e.finish();
    if (!e.dirty() || e.shownLayerOpacity() != 50 || e.strokes[7].style != original.style ||
        !e.strokes[1].locked || e.strokes[1].style.paint.strokeOpacity != 50) return 115;
    e.undo();
    if (e.dirty() || e.canUndo() || e.strokes[7] != original) return 116;
    e.redo();
    if (e.shownLayerOpacity() != 50 || !e.layers.ordered(e.scene())) return 117;
    auto w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '1' ||
        !matchesDocument(scratch[0..w.used],e.scene(),e.layers) ||
        !parse(scratch[0..w.used],doc) || doc.layers.rows[0].opacity != 50 ||
        doc.items[7].layerOpacity != 50) return 118;
    if (!e.changeLayer(LayerOp.add,2,"Top"w)) return 119;
    e.use(Tool.curve);
    e.pen.profile = Profile.even;
    if (!drag(800,720,950,720) || e.strokes[8].layerOpacity != 100 ||
        !writeSvg(svg.ptr,e.scene()) || !writePng(png.ptr,e.scene())) return 120;
    Block preview;
    scope(exit) preview.free();
    auto area = RasterFrame(300,650,200,200,2,false);
    if (!renderPng(preview,e.scene(),area) || !writeFile(crop.ptr,preview.bytes,false)) return 121;
    if (!e.chooseLayer(1) || !e.changeLayer(LayerOp.lock,1) || e.beginLayerOpacity()) return 122;
    e.stepLayerOpacity(22);
    if (e.shownLayerOpacity() != 50 || !e.changeLayer(LayerOp.lock,1)) return 123;
    e.stepLayerOpacity(-70);
    map.clear();
    if (e.shownLayerOpacity() || !map.prepare(&renderPixels,e.scene(),false) ||
        !map.read(Point(350,700),p) || p.alpha) return 124;
    if (!map.read(Point(870,720),p) || p.alpha != 255) return 129;
    if (e.strokes[7].hidden || !e.strokes[7].editable()) return 130;
    e.stepLayerOpacity(150);
    w = Writer(scratch[]);
    if (e.layers.translucent() || !serialize(w,e.scene(),e.layers) || scratch[signature.length] != '0') return 125;
    e.stepLayerOpacity(-75);
    if (!drag(200,830,670,830) || e.strokes[8].layerOpacity != 25 || e.strokes[9].layerOpacity != 100 ||
        !e.layers.ordered(e.scene())) return 126;
    enum head = "GenesisArtStudio 11 canvas 1600 1000 objects 0 layers 1 layer 1 visible editable ";
    static foreach (bad; ["","opacity ","opacity -1 ","opacity 101 ","opacity 0.5 ","opacity 50 opacity 25 "])
        if (parse(head ~ bad ~ "\"Ink\" end",doc)) return 127;
    if (parse("GenesisArtStudio 10 canvas 1600 1000 objects 0 layers 1 layer 1 visible editable opacity 10 \"X\" end",doc))
        return 128;
    return 0;
}

private int pressureInk()
{
    Stroke s;
    s.id = 1;
    s.defaultName();
    s.span(Point(100,300),Point(500,300));
    s.style.width = 64;
    s.style.profile = Profile.even;
    s.pressure.levels = [10,20,40,80,100,80,40,20,10];
    auto w = Writer(scratch[]);
    if (!serialize(w,(&s)[0..1]) || !parse(scratch[0..w.used],doc)) return 73;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,doc.content(),false) ||
        !map.read(Point(300,324),p) || p.alpha != 255 ||
        !map.read(Point(150,315),p) || p.alpha ||
        !map.read(Point(450,303),p) || p.alpha != 255) return 74;
    return 0;
}

private int erasedInk()
{
    Stroke s;
    s.id = 1;
    s.defaultName();
    s.span(Point(100,300),Point(500,300));
    s.style.width = 32;
    e.load((&s)[0..1]);
    e.use(Tool.eraser);
    e.begin(v,v.screen(Point(300,300)));
    e.finish();
    auto w = Writer(scratch[]);
    if (e.count != 2 || !serialize(w,e.strokes[0..2]) || !parse(scratch[0..w.used],doc)) return 69;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,doc.content(),false) ||
        !map.read(Point(300,300),p) || p.alpha ||
        !map.read(Point(260,312),p) || p.alpha != 255 ||
        !map.read(Point(340,312),p) || p.alpha != 255 ||
        !map.read(Point(104,310),p) || p.alpha) return 70;
    return 0;
}

private int capacity()
{
    e.load(null);
    v.actualSize();
    e.use(Tool.path);
    foreach (i; 0 .. maxNodes)
    {
        const x = 70+i*90, y = 200+(i%3)*80;
        if (!drag(x,y,x+12.375,y-42.5)) return 32;
    }
    e.closePath();
    if (e.count != 1 || e.strokes[0].loop.count != maxNodes) return 33;
    foreach (i; 0 .. maxCurves)
    {
        auto s = &doc.items[i];
        *s = e.strokes[0];
        s.id = i ? i : uint.max-1;
        s.defaultName();
        s.hidden = (i%2) == 1;
        s.locked = (i%3) == 1;
        s.group = s.name;
        s.style.paint.strokeOpacity = i%101;
        s.gradient = Gradient(FillKind.linear,0xabcdef,Point(i,100),Point(i,512));
        foreach (j; 1 .. maxStops-1)
            if (s.gradient.insert(j*13,s.style.paint.fill) != j) return 60;
        s.loop.nodes[0].outgoing.x = (i+0.125)/67.0;
    }
    doc.count = maxCurves;
    auto w = Writer(scratch[]);
    if (!serialize(w,doc.content()) || !parse(scratch[0..w.used],doc)) return 34;
    foreach (i; 0 .. maxCurves)
        if (doc.items[i].hidden != ((i%2) == 1) || doc.items[i].locked != ((i%3) == 1) ||
            doc.items[i].name != doc.items[i].group || doc.items[i].style.paint.strokeOpacity != i%101 ||
            doc.items[i].gradient.count() != maxStops || doc.items[i].gradient.middle[5].position != 78 ||
            doc.items[i].gradient.start != Point(i,100) || doc.items[i].gradient.end != Point(i,512) ||
            doc.items[i].loop.nodes[0].outgoing.x != (i+0.125)/67.0 ||
            doc.items[i].loop.nodes[15] != e.strokes[0].loop.nodes[15]) return 35;
    e.load(doc.content());
    e.selected = maxCurves-1;
    if (e.strokes[e.selected].hidden) e.toggleState(e.selected,false);
    if (e.strokes[e.selected].locked) e.toggleState(e.selected,true);
    e.erase();
    e.use(Tool.curve);
    if (!drag(400,700,600,700) || e.strokes[maxCurves-1].id != maxCurves-1) return 36;
    return 0;
}

private int layered()
{
    e.load(null);
    v.resize(Sheet.width,Sheet.height,0,1);
    v.actualSize();
    if (e.activeLayer != 1 || e.changeLayer(LayerOp.remove,1) ||
        e.changeLayer(LayerOp.add,2,"Layer 1"w) || e.changeLayer(LayerOp.add,1,"New"w) || e.dirty()) return 80;
    if (!e.changeLayer(LayerOp.add,8,"Ink é"w) || e.activeLayer != 8 || !e.dirty()) return 81;
    auto w = Writer(scratch[]);
    if (!serialize(w,null,e.layers) || !matchesDocument(scratch[0..w.used],null,e.layers)) return 82;
    e.undo();
    if (e.dirty() || e.layers != LayerStack.init || e.activeLayer != 1) return 83;
    e.redo();
    if (e.activeLayer != 8 || e.layers.count != 2) return 84;
    e.pen.paint.stroke = 0xff2255;
    e.pen.profile = Profile.even;
    if (!drag(100,300,450,300) || !e.setGroup("Keep this"w)) return 85;
    const red = e.strokes[0];
    if (red.layer != 8 || !e.chooseLayer(1)) return 86;
    e.use(Tool.curve);
    e.pen.paint.stroke = 0x1166cc;
    if (!e.begin(v,Point(40,40),false,true)) return 87;
    e.cancel();
    if (e.count != 1 || e.strokes[0] != red || !drag(100,300,450,300) || e.strokes[1] != red) return 88;
    const blue = e.strokes[0];
    if (blue.layer != 1 || e.arrange(1) || e.stepOrder(1) || e.changeLayer(LayerOp.remove,8)) return 89;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(250,300),p) || p.rgb != 0xff2255) return 90;
    map.clear();
    if (!e.changeLayer(LayerOp.raise,1) || e.strokes[1] != blue || e.strokes[0] != red ||
        !map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(250,300),p) || p.rgb != 0x1166cc) return 91;
    map.clear();
    e.undo();
    if (e.strokes[0] != blue || e.strokes[1] != red || !e.changeLayer(LayerOp.visibility,8) ||
        e.strokes[1].hidden || !e.strokes[1].invisible() ||
        !map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(250,300),p) || p.rgb != 0x1166cc) return 92;
    if (!e.chooseLayer(8) || drag(20,25,90,90) || !e.changeLayer(LayerOp.visibility,8) ||
        !e.changeLayer(LayerOp.lock,8) || !e.selectId(red.id) || !e.protectedSelection() ||
        e.toggleState(1,true) || e.duplicate() || e.nudge(Point(3,3)) || e.changeLayer(LayerOp.assign,1)) return 93;
    e.erase();
    if (e.count != 2 || !e.changeLayer(LayerOp.lock,8) || e.strokes[1] != red) return 94;
    if (!e.toggleState(1,false) || !e.toggleState(1,true) || !e.changeLayer(LayerOp.visibility,8) ||
        !e.changeLayer(LayerOp.lock,8)) return 95;
    w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || !matchesDocument(scratch[0..w.used],e.scene(),e.layers) ||
        !parse(scratch[0..w.used],doc) || doc.layers != e.layers || doc.count != 2) return 96;
    e.load(doc.content(),doc.layers);
    if (!e.changeLayer(LayerOp.lock,8) || !e.changeLayer(LayerOp.visibility,8) ||
        !e.strokes[1].locked || !e.strokes[1].hidden || !e.toggleState(1,true) || !e.toggleState(1,false) ||
        !e.strokes[1].equivalent(red)) return 97;
    if (!e.selectId(red.id) || !e.changeLayer(LayerOp.assign,1) || e.strokes[1].layer != 1 ||
        e.strokes[1].group != red.group || !e.changeLayer(LayerOp.remove,8)) return 98;
    e.undo();
    e.undo();
    if (e.layers.count != 2 || e.strokes[1].layer != 8 || e.selected != 1) return 99;
    if (!e.chooseLayer(1)) return 100;
    e.use(Tool.pencil);
    if (!e.begin(v,Point(100,100))) return 101;
    e.move(v,Point(230,110));
    if (e.scene().length != 3 || e.scene()[1].layer != 1 || e.scene()[2].id != red.id) return 102;
    e.move(v,Point(220,210));
    e.finish();
    if (e.count != 4 || e.strokes[3].id != red.id || !e.layers.ordered(e.scene())) return 103;
    e.undo();
    if (!e.selectAll() || !e.duplicate() || e.count != 4 || !e.layers.ordered(e.scene()) ||
        !e.selectedAt(1) || !e.selectedAt(3)) return 104;
    e.undo();
    if (!e.changeLayer(LayerOp.rename,1,"Paper"w)) return 105;
    for (uint id = 9; id < 9 + maxLayers - 2; ++id)
    {
        wchar[2] name = ['L',cast(wchar)(0x410+id)];
        if (!e.changeLayer(LayerOp.add,id,name[])) return 106;
    }
    if (e.layers.count != maxLayers || e.changeLayer(LayerOp.add,999,"Extra"w)) return 107;
    enum head = "GenesisArtStudio 10 canvas 1600 1000 objects 0 layers ";
    static foreach (bad; ["0 end","129 end","1 layer 0 visible editable \"X\" end",
        "2 layer 1 visible editable \"A\" layer 1 hidden locked \"B\" end",
        "2 layer 1 visible editable \"A\" layer 2 hidden locked \"A\" end"])
        if (parse(head ~ bad,doc)) return 108;
    return 0;
}

private int blendModes()
{
    enum svg = "phase033-blends.svg"w;
    enum png = "phase033-blends.png"w;
    enum crop = "phase033-paper.png"w;
    foreach (path; [svg,png,crop]) if (GetFileAttributesW(path.ptr) != uint.max) return 131;
    doc.layers = LayerStack.init;
    doc.layers.count = 4;
    doc.layers.rows[1] = Layer(2,layerName("Shade"w));
    doc.layers.rows[2] = Layer(3,layerName("Light"w));
    doc.layers.rows[3] = Layer(4,layerName("Top"w));
    doc.count = 5;
    // The two overlapping objects on Shade should multiply the base once.
    static immutable int[5] x = [100,200,300,600,780], right = [900,400,460,800,900];
    static immutable int[5] index = [0,1,1,2,3];
    foreach (i; 0 .. doc.count)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
        doc.layers.bind(index[i],*s);
        s.style.paint.solid = true;
        s.style.paint.outline = false;
        s.style.paint.fill = i == 0 ? 0x804020 : i == 4 ? 0x00ff00 : 0x4080ff;
        s.loop.box(Point(x[i],i ? 200 : 100),Point(right[i],i ? 600 : 400),false);
    }
    e.load(doc.content(),doc.layers);
    if (!e.chooseLayer(2) || !e.setLayerMode(Blend.multiply) || !e.dirty() ||
        e.setLayerMode(Blend.multiply) || e.setLayerMode(cast(Blend)9)) return 132;
    e.undo();
    if (e.dirty() || e.layers.blended() || e.strokes[2].layerBlend != Blend.normal) return 133;
    e.redo();
    if (e.strokes[2].layerBlend != Blend.multiply || !e.chooseLayer(3) ||
        !e.setLayerMode(Blend.screen) || !e.layers.ordered(e.scene())) return 134;
    auto w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '2' ||
        !matchesDocument(scratch[0..w.used],e.scene(),e.layers) ||
        !parse(scratch[0..w.used],doc) || doc.layers != e.layers) return 135;
    e.load(doc.content(),doc.layers);
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,e.scene(),false) ||
        !map.read(Point(150,300),p) || p.rgb != 0x804020 ||
        !map.read(Point(250,300),p) || p.rgb != 0x202020 ||
        !map.read(Point(350,300),p) || p.rgb != 0x202020 ||
        !map.read(Point(650,300),p) || p.rgb != 0xa0a0ff ||
        !map.read(Point(790,300),p) || p.rgb != 0x00ff00 ||
        !map.read(Point(650,500),p) || p.rgb != 0x4080ff ||
        !map.read(Point(250,500),p) || p.rgb != 0x4080ff ||
        !map.read(Point(950,300),p) || p.alpha) return 136;
    if (!writeSvg(svg.ptr,e.scene()) || !writePng(png.ptr,e.scene())) return 137;
    if (!e.chooseLayer(2)) return 138;
    e.stepLayerOpacity(-50);
    if (!e.chooseLayer(1)) return 139;
    e.stepLayerOpacity(-50);
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(350,300),p) ||
        p.alpha < 190 || p.alpha > 193 || (p.rgb>>16) < 72 || (p.rgb>>16) > 77 ||
        (p.rgb&255) < 103 || (p.rgb&255) > 109) return 140;
    Block preview;
    scope(exit) preview.free();
    // Both layers have partial opacity. Paper must sit outside the blend.
    if (!writePngAtSize("phase048-blends.png"w.ptr,e.scene(),e.layers.page,Page(160,100),ResizeAnchor.center) ||
        !trimExport("phase048-blends-trim.png"w.ptr,Page(160,100)) ||
        !whiteExport("phase046-blends.png"w.ptr,e.layers.page) || !e.dirty() ||
        !e.canUndo() || !e.layers.blended()) return 294;
    auto area = RasterFrame(200,200,400,700,2,true);
    if (!renderPng(preview,e.scene(),area) || !writeFile(crop.ptr,preview.bytes,false)) return 141;
    if (!e.changeLayer(LayerOp.visibility,2) || !e.chooseLayer(2) || e.layerMode() != Blend.multiply) return 142;
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(350,300),p) ||
        p.alpha < 127 || p.alpha > 128 || (p.rgb>>16) < 126) return 143;
    if (!e.changeLayer(LayerOp.visibility,2) || !e.setLayerMode(Blend.normal) ||
        !e.chooseLayer(3) || !e.setLayerMode(Blend.normal)) return 144;
    w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '1' ||
        !parse(scratch[0..w.used],doc) || doc.layers.blended()) return 145;
    enum head = "GenesisArtStudio 12 canvas 1600 1000 objects 0 layers 1 layer 1 visible editable ";
    static foreach (bad; ["","blend darken opacity 10 ","blend screen ","opacity 10 ",
                           "blend multiply opacity 101 ","blend normal blend screen opacity 90 "])
        if (parse(head ~ bad ~ "\"Ink\" end",doc)) return 146;
    if (parse("GenesisArtStudio 11 canvas 1600 1000 objects 0 layers 1 layer 1 visible editable blend normal opacity 100 \"A\" end",doc))
        return 147;
    return 0;
}

private int clippingMasks()
{
    enum svg = "phase034-masks.svg"w;
    enum png = "phase034-masks.png"w;
    enum crop = "phase034-crop.png"w;
    foreach (path; [svg,png,crop]) if (GetFileAttributesW(path.ptr) != uint.max) return 148;
    doc.layers = LayerStack.init;
    doc.layers.count = 5;
    doc.layers.rows[1] = Layer(7,layerName("Base"w));
    doc.layers.rows[2] = Layer(3,layerName("Shade"w),false,false,100,Blend.multiply);
    doc.layers.rows[3] = Layer(8,layerName("Light"w),false,false,100,Blend.screen);
    doc.layers.rows[4] = Layer(5,layerName("Stripe"w));
    doc.count = 5;
    static immutable int[5] x = [0,200,40,450,50], right = [350,800,500,1020,1020];
    static immutable int[5] y = [0,200,300,400,460], bottom = [700,500,600,640,490];
    static immutable uint[5] colors = [0x00ff00,0x804020,0x4080ff,0x4080ff,0xff0000];
    foreach (i; 0 .. doc.count)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
        doc.layers.bind(i,*s);
        s.style.paint.solid = true;
        s.style.paint.outline = false;
        s.style.paint.fill = colors[i];
        s.loop.box(Point(x[i],y[i]),Point(right[i],bottom[i]),false);
    }
    e.load(doc.content(),doc.layers);
    if (e.changeLayer(LayerOp.clip,1) || e.dirty() || !e.changeLayer(LayerOp.clip,3)) return 149;
    e.undo();
    if (e.dirty() || e.layers.clipping() || e.strokes[2].clipBase) return 150;
    e.redo();
    if (!e.changeLayer(LayerOp.clip,8) || !e.changeLayer(LayerOp.clip,5) ||
        !e.layers.ordered(e.scene()) || e.strokes[4].clipBase != 7 || e.strokes[3].clipBase != 7 ||
        e.strokes[2].clipBase != 7 || e.strokes[1].clipBase) return 151;
    auto w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '3' ||
        !matchesDocument(scratch[0..w.used],e.scene(),e.layers) ||
        !parse(scratch[0..w.used],doc) || doc.layers != e.layers) return 152;
    e.load(doc.content(),doc.layers);
    v.resize(1600,1000,0,1);
    v.actualSize();
    if (e.pick(v,Point(90,470)) != 0 || e.pick(v,Point(740,470)) != 4 ||
        e.pick(v,Point(880,410)) != -1) return 153;
    int position, total;
    if (e.stepPick(v,Point(880,410),false,position,total) || total ||
        !e.stepPick(v,Point(740,470),false,position,total) || e.selected != 4 ||
        position != 1 || total < 1 || e.dirty()) return 416;
    e.selected = -1;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,e.scene(),false) ||
        !map.read(Point(90,470),p) || p.rgb != 0x00ff00 ||
        !map.read(Point(250,260),p) || p.rgb != 0x804020 ||
        !map.read(Point(250,340),p) || p.rgb != 0x202020 ||
        !map.read(Point(650,420),p) || p.rgb != 0xa0a0ff ||
        !map.read(Point(470,420),p) || p.rgb != 0x5890ff ||
        !map.read(Point(740,470),p) || p.rgb != 0xff0000 ||
        !map.read(Point(900,470),p) || p.alpha ||
        !map.read(Point(420,570),p) || p.alpha) return 154;
    if (!e.chooseLayer(7)) return 155;
    e.stepLayerOpacity(-50);
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false)) return 156;
    // Even three overlapping clipped paints must not build up the base alpha.
    foreach (point; [Point(420,340),Point(650,420),Point(470,470)])
        if (!map.read(point,p) || p.alpha < 127 || p.alpha > 128) return 157;
    if (p.rgb != 0xff0000 || !writeSvg(svg.ptr,e.scene()) || !writePng(png.ptr,e.scene())) return 158;
    Block preview;
    scope(exit) preview.free();
    auto area = RasterFrame(400,400,1000,400,2,true);
    if (!renderPng(preview,e.scene(),area) || !writeFile(crop.ptr,preview.bytes,false)) return 159;
    if (!e.changeLayer(LayerOp.visibility,7) || e.pick(v,Point(470,470)) != -1) return 160;
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(470,470),p) || p.alpha ||
        !map.read(Point(90,470),p) || p.rgb != 0x00ff00) return 161;
    e.undo();
    if (!e.changeLayer(LayerOp.lock,5) || e.changeLayer(LayerOp.unclip,5) ||
        e.changeLayer(LayerOp.unclip,8) || e.changeLayer(LayerOp.lower,7)) return 162;
    e.undo();
    if (!e.changeLayer(LayerOp.lower,7) || e.strokes[4].clipBase != 1 ||
        !e.changeLayer(LayerOp.clip,1) || e.strokes[4].clipBase != 7 ||
        e.changeLayer(LayerOp.raise,7) || e.changeLayer(LayerOp.lower,1)) return 163;
    e.undo();
    e.undo();
    if (e.strokes[4].clipBase != 7 || !e.changeLayer(LayerOp.unclip,3) ||
        e.strokes[4].clipBase != 3 || !e.changeLayer(LayerOp.unclip,8) ||
        !e.changeLayer(LayerOp.unclip,5)) return 164;
    w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '2') return 165;

    // Leave the base empty. The only other painted layer is behind it.
    doc.items[1] = doc.items[2];
    doc.count = 2;
    e.load(doc.content(),doc.layers);
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(250,340),p) || p.rgb != 0x00ff00 ||
        !map.read(Point(420,340),p) || p.alpha || e.pick(v,Point(250,340)) != 0) return 166;
    map.clear();
    if (!map.prepare(&renderPixels,e.scene()[1..$],false) || !map.read(Point(250,340),p) || p.alpha) return 167;
    enum head = "GenesisArtStudio 13 canvas 1600 1000 objects 0 layers 1 layer 1 visible editable ";
    static foreach (bad; ["", "clip off ", "clip on blend screen opacity 90 ", "clip yes blend normal opacity 100 ",
                          "blend normal opacity 100 ", "clip off blend normal "])
        if (parse(head ~ bad ~ "\"A\" end",doc)) return 168;
    if (parse("GenesisArtStudio 12 canvas 1600 1000 objects 0 layers 1 " ~
              "layer 1 visible editable clip off blend normal opacity 100 \"A\" end",doc)) return 169;
    return 0;
}

private int layerMasks()
{
    enum svg = "phase035-masks.svg"w;
    enum png = "phase035-masks.png"w;
    enum crop = "phase035-paper.png"w;
    foreach (path; [svg,png,crop]) if (GetFileAttributesW(path.ptr) != uint.max) return 182;
    doc.layers = LayerStack.init;
    doc.layers.count = 2;
    doc.layers.rows[1] = Layer(7,layerName("Mask 1"w));
    doc.layers.rows[1].clipped = true;
    doc.count = 2;
    static immutable int[5] x = [100,300,200,400,350], right = [900,1000,500,650,590];
    static immutable uint[5] colors = [0xff0000,0x0000ff,0xffff00,0x28107a,0xff8822];
    foreach (i; 0 .. 5)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
        s.style.paint.solid = true;
        s.style.paint.outline = false;
        s.style.paint.fill = colors[i];
        s.loop.box(Point(x[i],i == 1 ? 250 : 100),Point(right[i],500),false);
        if (i < 2) doc.layers.bind(i,*s);
    }
    const original = doc.items[0];
    e.load(doc.content(),doc.layers);
    if (!e.chooseLayer(1) || !e.focusMask() || !e.onMask() || e.activeLayer != 2 ||
        e.layers.rows[1].name != layerName("Mask 2"w) || e.layers.clipBase(2) != 1 ||
        e.layers.preferred() != 7 || e.changeLayer(LayerOp.mask,2) || e.changeLayer(LayerOp.mask,1) ||
        e.changeLayer(LayerOp.raise,2) || e.setLayerMode(Blend.screen) || e.changeLayer(LayerOp.clip,2)) return 183;
    e.undo();
    if (e.dirty() || e.layers.masked() || e.strokes[0] != original || e.activeLayer != 1) return 184;
    e.redo();
    if (!e.onMask() || !e.changeLayer(LayerOp.reveal,2)) return 185;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    // An empty Reveal mask has zero coverage, including clipped ink.
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(450,320),p) || p.alpha) return 186;
    if (!e.changeLayer(LayerOp.conceal,2) || !e.changeLayer(LayerOp.mask,7) || e.activeLayer != 3 ||
        !e.changeLayer(LayerOp.reveal,3)) return 187;
    doc.layers = e.layers;
    doc.layers.bind(1,doc.items[2]);
    doc.layers.bind(1,doc.items[3]);
    doc.layers.bind(3,doc.items[4]);
    doc.count = 5;
    if (!doc.layers.regroup(doc.items[0..doc.count])) return 188;
    e.load(doc.content(),doc.layers);
    auto w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '4' ||
        !matchesDocument(scratch[0..w.used],e.scene(),e.layers) ||
        !parse(scratch[0..w.used],doc) || doc.layers != e.layers ||
        doc.items[1].maskFor != 1 || doc.items[3].layerMask != Mask.reveal ||
        doc.items[4].maskFor != 7 || doc.items[3].clipBase != 1) return 189;
    // File the clipped layer, its base and both masks without touching a path.
    const originalLayers = e.layers;
    if (!e.changeLayer(LayerOp.folder,1,"Lumière"w) || e.changeLayer(LayerOp.folder,2,"Edges"w) ||
        !e.changeLayer(LayerOp.folder,7,"Lumière"w) || !e.changeLayer(LayerOp.collapse,7) ||
        e.layers.folderTop(0) != 3 || e.layers.folderBottom(3) != 0 ||
        !e.layers.rows[0].collapsed || !e.layers.rows[2].collapsed ||
        e.scene() != doc.content() || e.layers.clipBase(2) != 1 || e.layers.maskFor(3) != 7) return 205;
    e.undo();
    if (e.layers.rows[0].collapsed || e.layers.rows[2].collapsed) return 206;
    e.redo();
    w = Writer(scratch[]);
    if (!e.layers.rows[0].collapsed || !serialize(w,e.scene(),e.layers) ||
        scratch[signature.length] != '5' || !matchesDocument(scratch[0..w.used],e.scene(),e.layers) ||
        !parse(scratch[0..w.used],doc) || doc.layers != e.layers) return 207;
    e.load(doc.content(),doc.layers);
    if (!e.changeLayer(LayerOp.dissolve,1) || e.layers != originalLayers ||
        e.scene() != doc.content()) return 208;
    w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '4') return 209;
    e.undo(); // Run the existing picker, SVG and pixel checks while folded.
    if (!e.layers.rows[0].collapsed) return 210;
    const folded = e.layers;
    if (!e.changeLayer(LayerOp.hideFolder,7) || !e.layers.rows[0].folderHidden ||
        !e.layers.rows[2].folderHidden || e.layers.writable(1) || e.layers.writable(2) ||
        e.layers.writable(7) || e.layers.writable(3) || e.layers.insertion(e.scene(),3) >= 0 ||
        e.layers.rows[0].hidden || !e.layers.rows[2].collapsed || !e.layers.ordered(e.scene())) return 215;
    foreach (ref s; e.scene()) if (!s.layerHidden || s.editable()) return 216;
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(730,320),p) || p.alpha ||
        !map.read(Point(440,320),p) || p.alpha) return 217;
    map.clear();
    w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '6' ||
        !matchesDocument(scratch[0..w.used],e.scene(),e.layers)) return 218;
    e.undo();
    if (e.layers != folded || e.scene() != doc.content()) return 219;
    e.redo();
    if (!e.layers.hiddenFolders() || !parse(scratch[0..w.used],doc) || doc.layers != e.layers) return 220;
    e.load(doc.content(),doc.layers);
    if (!e.changeLayer(LayerOp.showFolder,1) || e.layers != folded ||
        !e.changeLayer(LayerOp.visibility,2) || !e.changeLayer(LayerOp.visibility,7) ||
        !e.changeLayer(LayerOp.hideFolder,1) || !e.changeLayer(LayerOp.showFolder,7) ||
        !e.layers.rows[1].hidden || !e.layers.rows[2].hidden || e.layers.effect(0) != Mask.none ||
        !e.changeLayer(LayerOp.visibility,7) || !e.changeLayer(LayerOp.visibility,2) ||
        e.layers != folded || !e.layers.ordered(e.scene())) return 221;

    // Exchange both pairs with an adjacent folder in one history step.
    if (!e.changeLayer(LayerOp.add,4,"Above"w) || !e.changeLayer(LayerOp.add,5,"Top"w) ||
        !e.changeLayer(LayerOp.folder,4,"Extras"w) || !e.changeLayer(LayerOp.folder,5,"Extras"w) ||
        !e.changeLayer(LayerOp.lock,3) || e.changeLayer(LayerOp.raiseFolder,1) ||
        !e.changeLayer(LayerOp.lock,3) || !e.changeLayer(LayerOp.lock,5) ||
        e.changeLayer(LayerOp.raiseFolder,7) || !e.changeLayer(LayerOp.lock,5) ||
        !e.chooseLayer(2)) return 222;
    const order = e.layers;
    if (!e.reorderLayers(LayerOrder(1,5,true,true)) || e.layers.rows[0].id != 4 ||
        e.layers.rows[1].id != 5 || e.layers.rows[2].id != 1 || e.layers.maskFor(3) != 1 ||
        e.layers.clipBase(4) != 1 || e.layers.maskFor(5) != 7 || e.activeLayer != 2 ||
        !e.layers.ordered(e.scene())) return 229;
    e.undo();
    if (e.layers != order || e.activeLayer != 2 || !e.layers.ordered(e.scene())) return 230;
    if (!e.changeLayer(LayerOp.raiseFolder,7) || e.layers.rows[0].id != 4 ||
        e.layers.rows[1].id != 5 || e.layers.maskFor(3) != 1 || e.layers.maskFor(5) != 7 ||
        e.layers.clipBase(4) != 1 || e.activeLayer != 2 || !e.layers.ordered(e.scene()) ||
        e.changeLayer(LayerOp.raiseFolder,1)) return 223;
    e.undo();
    if (e.layers != order || e.activeLayer != 2) return 224;
    e.redo();
    if (!e.changeLayer(LayerOp.lowerFolder,1) || e.layers != order ||
        !e.changeLayer(LayerOp.remove,5) || !e.changeLayer(LayerOp.remove,4) ||
        !e.chooseLayer(1) || e.layers != folded) return 225;
    // The complete folder contains an independent base, a clipped follower
    // and two different masks. Test the copy from the follower's mask.
    if (!e.chooseLayer(3) || !e.selectId(5) || !e.duplicateLayer(true) ||
        e.activeLayer != 8 || e.count != 10 || e.layers.count != 8 ||
        e.layers.rows[4].folder != layerName("Lumière copy"w) || !e.layers.rows[6].collapsed ||
        e.layers.maskFor(5) != 4 || e.layers.maskFor(7) != 6 || e.layers.clipBase(6) != 4 ||
        e.layers.clipBase(2) != 1 || e.strokes[8].layerMask != Mask.reveal ||
        e.strokes[9].maskFor != 6 || e.selected != 9 || !e.layers.ordered(e.scene())) return 236;
    foreach (i; 0 .. 5)
    {
        auto check = e.strokes[i];
        check.id = e.strokes[i+5].id;
        e.layers.bind(e.layers.find(check.layer)+4,check);
        if (check.id <= 5 || check != e.strokes[i+5]) return 237;
    }
    const duplicate = e.layers;
    w = Writer(scratch[]);
    if (!serialize(w,e.scene(),duplicate) || !matchesDocument(scratch[0..w.used],e.scene(),duplicate)) return 238;
    e.undo();
    if (e.activeLayer != 3 || e.selected != 4 || e.count != 5 || e.layers != folded) return 239;
    e.redo();
    if (e.layers != duplicate || e.activeLayer != 8 || e.selected != 9 ||
        !matchesDocument(scratch[0..w.used],e.scene(),e.layers) ||
        !e.changeLayer(LayerOp.conceal,8) || e.layers.effect(2) != Mask.reveal ||
        e.layers.effect(6) != Mask.hide) return 240;
    e.undo();
    e.undo();
    if (!e.duplicateLayer(false) || e.layers.count != 6 || e.count != 7 ||
        e.layers.maskFor(5) != 4 || e.layers.clipBase(4) != 1 || e.layers.rows[4].folder != folded.rows[2].folder)
        return 241;
    e.undo();
    if (!e.chooseLayer(1) || !e.duplicateLayer(false) || e.layers.count != 8 ||
        e.layers.rows[4].folder != folded.rows[0].folder || e.layers.clipBase(6) != 4) return 242;
    e.undo();
    if (e.layers != folded || e.count != 5 || e.activeLayer != 1) return 243;
    e.selected = -1;
    v.resize(1600,1000,0,1);
    v.actualSize();
    if (e.pick(v,Point(440,320)) != -1 || e.pick(v,Point(730,320)) != 0 ||
        !e.chooseLayer(2) || e.pick(v,Point(440,320)) != 2 || e.pick(v,Point(730,320)) != -1) return 190;
    int position, total;
    if (!e.stepPick(v,Point(440,320),false,position,total) || e.selected != 2 ||
        e.stepPick(v,Point(730,320),false,position,total) || e.selected != 2) return 417;
    e.selected = -1;
    e.stepLayerOpacity(-50);
    map.clear();
    if (!writeSvg(svg.ptr,e.scene()) || !writePng(png.ptr,e.scene())) return 192;
    if (!map.prepare(&renderPixels,e.scene(),false)) return 191;
    // WIC can truncate a saturated channel to 254 when unpremultiplying
    // an alpha of 127. Require both unused channels to stay exactly zero.
    if (!map.read(Point(230,320),p) || (p.rgb != 0xfe0000 && p.rgb != 0xff0000) ||
        p.alpha < 127 || p.alpha > 128) return 201;
    if (!map.read(Point(440,320),p) || (p.rgb != 0x0000fe && p.rgb != 0x0000ff) ||
        p.alpha < 127 || p.alpha > 128) return 202;
    if (!map.read(Point(730,320),p) || p.rgb != 0xff0000 || p.alpha != 255) return 203;
    if (!map.read(Point(930,320),p) || p.alpha) return 204;
    Block preview;
    scope(exit) preview.free();
    auto area = RasterFrame(400,200,400,400,2,true);
    if (!renderPng(preview,e.scene(),area) || !writeFile(crop.ptr,preview.bytes,false)) return 193;
    if (!e.changeLayer(LayerOp.dissolve,7)) return 211;
    if (!e.changeLayer(LayerOp.visibility,2) || e.strokes[0] != original ||
        !e.focusMask() || e.activeLayer != 1 || e.pick(v,Point(440,320)) != 3) return 194;
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false) || !map.read(Point(440,320),p) ||
        p.rgb != 0x0000ff || p.alpha != 255) return 195;
    if (!e.changeLayer(LayerOp.visibility,2) || !e.changeLayer(LayerOp.lock,2) ||
        e.changeLayer(LayerOp.reveal,2) || e.changeLayer(LayerOp.releaseMask,2) ||
        !e.changeLayer(LayerOp.lock,2) || !e.changeLayer(LayerOp.unclip,7) ||
        !e.changeLayer(LayerOp.raise,1) || e.layers.maskFor(1) != 7 || e.layers.maskFor(3) != 1 ||
        !e.changeLayer(LayerOp.lower,1) || e.layers.maskFor(1) != 1 || e.layers.maskFor(3) != 7 ||
        !e.layers.ordered(e.scene())) return 196;
    if (!e.changeLayer(LayerOp.releaseMask,2) || !e.layers.rows[3].hidden || e.strokes[0] != original ||
        e.strokes[4].id != 4 || e.strokes[4].maskFor || e.count != 5 || !e.changeLayer(LayerOp.releaseMask,3))
        return 197;
    w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || scratch[signature.length] != '1' || e.layers.masked()) return 198;
    enum head = "GenesisArtStudio 14 canvas 1600 1000 objects 0 layers ";
    enum first = "layer 1 visible editable mask none clip off blend normal opacity 100 \"A\" ";
    enum second = "layer 2 visible editable mask ";
    enum tail = " opacity 100 \"B\" end";
    static foreach (bad; ["bad clip off blend normal","none blend normal","hide clip on blend normal",
                          "reveal clip off blend screen","hide clip off blend unknown"])
        if (parse(head ~ "2 " ~ first ~ second ~ bad ~ tail,doc)) return 199;
    if (parse(head ~ "1 " ~ second ~ "hide clip off blend normal" ~ tail,doc) ||
        parse(head ~ "3 " ~ first ~ second ~ "hide clip off blend normal opacity 100 \"B\" " ~
              "layer 3 visible editable mask reveal clip off blend normal opacity 100 \"C\" end",doc)) return 200;
    return 0;
}

private int folderRules()
{
    enum head = "GenesisArtStudio 15 canvas 1600 1000 objects 0 layers 2 ";
    enum first = "layer 1 visible editable folder open \"Sky\" mask none clip off blend normal opacity 100 \"A\" ";
    enum second = "layer 2 visible editable folder ";
    enum tail = " clip off blend normal opacity 100 \"B\" end";
    static foreach (bad; ["closed \"Sky\" mask none", "open \"Sky\" mask hide",
                          "open \"\" mask none", "unknown mask none", "closed mask none"])
        if (parse(head ~ first ~ second ~ bad ~ tail,doc)) return 212;
    e.load(null,LayerStack.init);
    if (!e.changeLayer(LayerOp.add,2,"B"w) || !e.changeLayer(LayerOp.add,3,"C"w) ||
        !e.changeLayer(LayerOp.add,4,"D"w) || !e.changeLayer(LayerOp.folder,1,"Sky"w) ||
        e.changeLayer(LayerOp.folder,3,"Sky"w) || !e.changeLayer(LayerOp.collapse,1) ||
        !e.changeLayer(LayerOp.folder,2,"Sky"w) || !e.layers.rows[1].collapsed ||
        !e.changeLayer(LayerOp.folder,3,"Sky"w) || !e.changeLayer(LayerOp.folder,4,"Sea"w)) return 213;
    const before = e.layers;
    if (e.changeLayer(LayerOp.renameFolder,2,"Sea"w) || e.changeLayer(LayerOp.unfile,2) ||
        e.changeLayer(LayerOp.lower,4) || e.layers != before || !e.changeLayer(LayerOp.lower,3) ||
        !e.changeLayer(LayerOp.lock,3) || e.changeLayer(LayerOp.dissolve,1) ||
        e.changeLayer(LayerOp.renameFolder,2,"New"w) || !e.changeLayer(LayerOp.expand,3) ||
        !e.changeLayer(LayerOp.unfile,2) || !e.changeLayer(LayerOp.lock,3) ||
        !e.changeLayer(LayerOp.renameFolder,1,"Clouds"w) || e.layers.rows[1].folder != layerName("Clouds"w) ||
        !e.changeLayer(LayerOp.dissolve,3) || e.layers.rows[0].folder[0] ||
        e.layers.rows[3].folder != layerName("Sea"w)) return 214;
    return 0;
}

private int folderControls()
{
    enum head = "GenesisArtStudio 16 canvas 1600 1000 objects 0 layers 2 ";
    enum first = "layer 1 visible editable folder-hidden on folder open \"Sky\" mask none clip off blend normal opacity 100 \"A\" ";
    enum second = "layer 2 visible editable folder-hidden ";
    enum tail = " clip off blend normal opacity 100 \"B\" end";
    static foreach (bad; ["off folder open \"Sky\" mask none", "on folder none mask hide",
                          "on folder none mask none", "maybe folder none mask none"])
        if (parse(head ~ first ~ second ~ bad ~ tail,doc)) return 226;

    e.load(null,LayerStack.init);
    if (!e.changeLayer(LayerOp.add,2,"B"w) || !e.changeLayer(LayerOp.add,3,"C"w) ||
        !e.changeLayer(LayerOp.clip,2) || !e.changeLayer(LayerOp.folder,3,"Sky"w)) return 227;
    const before = e.layers;
    if (e.changeLayer(LayerOp.lowerFolder,3) || e.layers != before ||
        e.changeLayer(LayerOp.hideFolder,1) || !e.changeLayer(LayerOp.hideFolder,3) ||
        e.layers.preferred() != 2 || !e.changeLayer(LayerOp.folder,2,"Sky"w) ||
        e.layers.preferred() != 1 || !e.layers.rows[1].folderHidden ||
        !e.changeLayer(LayerOp.unfile,2) || !e.layers.writable(2) ||
        !e.changeLayer(LayerOp.dissolve,3) || e.layers.hiddenFolders() ||
        !e.layers.writable(3)) return 228;
    return 0;
}

private int directOrdering()
{
    e.load(null,LayerStack.init);
    if (!e.changeLayer(LayerOp.add,2,"Base"w) || !e.changeLayer(LayerOp.add,3,"Light"w) ||
        !e.changeLayer(LayerOp.add,4,"Shade"w) || !e.changeLayer(LayerOp.add,5,"Near"w) ||
        !e.changeLayer(LayerOp.add,6,"Closer"w) || !e.changeLayer(LayerOp.clip,3) ||
        !e.changeLayer(LayerOp.clip,4) || !e.changeLayer(LayerOp.mask,2) ||
        !e.changeLayer(LayerOp.mask,3)) return 231;
    const before = e.layers;
    if (e.reorderLayers(LayerOrder(6,2,true,false)) || e.reorderLayers(LayerOrder(4,6,true,false)) ||
        e.reorderLayers(LayerOrder(7,5,true,false)) || e.reorderLayers(LayerOrder(5,8,true,false)) ||
        e.reorderLayers(LayerOrder(2,6,true,true)) || e.layers != before) return 232;
    if (!e.reorderLayers(LayerOrder(2,6,true,false)) || e.layers.rows[1].id != 5 ||
        e.layers.rows[2].id != 6 || e.layers.rows[3].id != 2 || e.layers.maskFor(4) != 2 ||
        e.layers.clipBase(5) != 2 || e.layers.maskFor(6) != 3 || e.layers.clipBase(7) != 2) return 233;
    e.undo();
    if (e.layers != before || !e.reorderLayers(LayerOrder(3,4,true,false)) ||
        e.layers.rows[3].id != 4 || e.layers.maskFor(5) != 3 || e.layers.clipBase(4) != 2) return 234;
    e.undo();
    if (!e.reorderLayers(LayerOrder(6,2,false,false)) || e.layers.rows[1].id != 6 ||
        !e.reorderLayers(LayerOrder(6,5,true,false)) || e.layers != before ||
        !e.changeLayer(LayerOp.lock,7) || e.reorderLayers(LayerOrder(2,6,true,false)) ||
        e.reorderLayers(LayerOrder(1,6,true,false))) return 235;
    return 0;
}

private int copyLimits()
{
    // One long name would split a surrogate pair at the suffix boundary.
    enum longName = "123456789012345678901234567890123456789012\U0001f308test"w;
    e.load(null);
    if (!e.changeLayer(LayerOp.rename,1,longName) || !e.duplicateLayer(false) ||
        !e.chooseLayer(1) || !e.duplicateLayer(false) || !e.layers.valid() ||
        e.layers.rows[1].label() != "12345678901234567890123456789012345678901 copy 2"w ||
        e.layers.rows[2].label() != "123456789012345678901234567890123456789012 copy"w) return 244;
    while (e.layers.count < maxLayers)
        if (!e.chooseLayer(1) || !e.duplicateLayer(false)) return 245;
    if (e.layers.rows[1].label() != "123456789012345678901234567890123456789 copy 127"w) return 245;
    e.markSaved();
    if (e.copyStatus(false) != CopyStatus.layersFull || e.duplicateLayer(false) || e.dirty()) return 246;
    e.load(null);
    foreach (i; 1 .. 65)
    {
        wchar[1] label = [cast(wchar)(0x410+i)];
        if (i > 1 && !e.changeLayer(LayerOp.add,e.layers.freeId(),label[])) return 246;
        if (!e.changeLayer(LayerOp.mask,e.activeLayer)) return 246;
    }
    if (e.layers.rows[127].label() != "Mask 64"w) return 246;
    e.load(null);
    if (!e.changeLayer(LayerOp.add,2,"Top"w) || !e.changeLayer(LayerOp.clip,2) ||
        !e.changeLayer(LayerOp.folder,2,"Top only"w) || e.duplicateLayer(true) ||
        !e.chooseLayer(1) || e.duplicateLayer(false) || !e.changeLayer(LayerOp.unfile,2) ||
        !e.changeLayer(LayerOp.folder,1,"Base only"w) || e.duplicateLayer(true) ||
        !e.changeLayer(LayerOp.folder,2,"Base only"w) || !e.changeLayer(LayerOp.mask,2) ||
        !e.changeLayer(LayerOp.lock,3) || !e.chooseLayer(1) || e.copyStatus(true) != CopyStatus.locked ||
        e.duplicateLayer(false) || !e.changeLayer(LayerOp.lock,3) ||
        !e.changeLayer(LayerOp.hideFolder,1) || !e.duplicateLayer(true) ||
        !e.layers.hiddenAt(5) || !e.changeLayer(LayerOp.showFolder,4) ||
        !e.layers.hiddenAt(0) || e.layers.hiddenAt(5)) return 247;

    foreach (i; 0 .. maxCurves/2)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i ? i : uint.max-1;
        s.defaultName();
        s.coat = 1;
        s.setGroup("Ink"w);
    }
    doc.items[0].locked = true;
    e.load(doc.items[0..maxCurves/2]);
    if (e.copyStatus(false) != CopyStatus.locked || e.duplicateLayer(false) || e.dirty()) return 248;
    doc.items[0].locked = false;
    e.load(doc.items[0..maxCurves/2]);
    if (!e.duplicateLayer(false) || e.count != maxCurves || e.strokes[maxCurves/2].id != maxCurves/2 ||
        e.strokes[maxCurves/2].coat == 1 || !e.strokes[maxCurves/2].coat || e.strokes[maxCurves/2].coat != e.strokes[maxCurves-1].coat ||
        e.strokes[0].group == e.strokes[maxCurves/2].group || e.strokes[maxCurves/2].group != e.strokes[maxCurves-1].group ||
        e.copyStatus(false) != CopyStatus.objectsFull || e.duplicateLayer(false)) return 249;
    e.undo();
    if (e.dirty() || e.layers.count != 1 || e.scene() != doc.items[0..maxCurves/2]) return 250;
    return 0;
}

private int canvasSizes()
{
    foreach (page; pagePresets)
    {
        LayerStack stack;
        stack.page = page;
        e.load(null,stack);
        v.page = page;
        v.resize(page.width,page.height,0,1);
        v.actualSize();
        if (e.symmetryAxis().position != page.width/2 || !drag(page.width-120,page.height-100,page.width-5,page.height-5))
            return 251;
        if (e.strokes[0].b != Point(page.width-5,page.height-5)) return 252;
        auto w = Writer(scratch[]);
        if (!serialize(w,e.scene(),stack) || !parse(scratch[0..w.used],doc) || doc.layers != stack ||
            doc.count != 1 || doc.items[0] != e.strokes[0]) return 253;
        if (page == Page.init) continue;
        if (scratch[signature.length] != '7') return 254;
        scratch[signature.length] = '6';
        if (parse(scratch[0..w.used],doc)) return 255;
        scratch[signature.length] = '7';
        scratch["GenesisArtStudio 17\ncanvas ".length] = '9';
        if (parse(scratch[0..w.used],doc)) return 256;
    }
    LayerStack portrait;
    portrait.page = Page(1000,1600);
    e.load(null,portrait);
    v.page = portrait.page;
    v.resize(1000,1600,0,1);
    v.actualSize();
    e.use(Tool.box);
    if (!drag(830,1400,970,1560)) return 257;
    e.appearance(false,true);
    e.strokes[0].style.paint.fill = 0x184b92;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,e.scene(),false,v.page) || !map.read(Point(900,1500),p) ||
        p.rgb != 0x184b92 || p.alpha != 255 || map.read(Point(1000,1500),p)) return 258;
    if (!writePng("phase041-portrait.png"w.ptr,e.scene(),v.page) ||
        !writeSvg("phase041-portrait.svg"w.ptr,e.scene(),v.page)) return 259;
    return 0;
}

private int customSizes()
{
    foreach (size; [Page(1,1),Page(1,8192),Page(8192,1),Page(8192,8192),Page(3200,3200),Page(1537,911)])
    {
        LayerStack stack;
        stack.page = size;
        auto w = Writer(scratch[]);
        if (!serialize(w,null,stack) || scratch[signature.length] != '8' ||
            !matchesDocument(scratch[0..w.used],null,stack)) return 260;
        scratch[signature.length] = '7';
        if (parse(scratch[0..w.used],doc)) return 261;
        scratch[signature.length] = '8';
        scratch["GenesisArtStudio 18\ncanvas ".length] = '0';
        if (size.width == 1 && parse(scratch[0..w.used],doc)) return 262;
    }
    LayerStack odd;
    odd.page = Page(1537,911);
    e.load(null,odd);
    v.page = odd.page;
    v.resize(v.page.width,v.page.height,0,1);
    v.actualSize();
    e.use(Tool.box);
    if (!drag(1410,820,1537,911)) return 263;
    e.appearance(false,true);
    e.strokes[0].style.paint.fill = 0x184b92;
    auto w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) || !parse(scratch[0..w.used],doc) ||
        doc.layers != odd || doc.count != 1 || !doc.items[0].equivalent(e.strokes[0])) return 264;
    // Closed shapes store their loop. Unused open-curve drag fields are temporary.
    e.load(doc.content(),doc.layers);
    auto again = Writer(scratch[w.used..$]);
    if (!serialize(again,e.scene(),e.layers) || again.used != w.used ||
        scratch[0..w.used] != scratch[w.used..w.used+again.used]) return 267;
    // A valid but narrower header must still reject an anchor beyond its edge.
    scratch["GenesisArtStudio 18\ncanvas 153".length] = '6';
    if (parse(scratch[0..w.used],doc)) return 265;
    if (!writePng("phase042-edge.png"w.ptr,e.scene(),v.page) ||
        !writeSvg("phase042-edge.svg"w.ptr,e.scene(),v.page)) return 266;
    return 0;
}

private int resizeArt()
{
    LayerStack stack;
    stack.count = 3;
    stack.rows[1] = Layer(2,layerName("Window"w));
    stack.rows[1].mask = Mask.reveal;
    stack.rows[2] = Layer(3,layerName("Hidden"w),true);
    doc.count = 3;
    foreach (i; 0 .. 3)
    {
        auto s = &doc.items[i];
        *s = Stroke.init;
        s.id = i+1;
        s.defaultName();
        s.style.width = 8+6*i;
        s.style.paint.solid = true;
        s.style.paint.outline = i != 1;
        stack.bind(i,*s);
    }
    doc.items[0].loop.box(Point(100,100),Point(500,500),false);
    doc.items[0].gradient = Gradient(FillKind.linear,0x184b92,Point(100,200),Point(500,200));
    doc.items[1].loop.box(Point(200,100),Point(640,500),false);
    doc.items[2].loop.box(Point(390,190),Point(460,340),false);
    e.load(doc.content(),stack);
    e.selectId(1);
    if (!e.chooseLayer(2) || !e.onMask()) return 268;
    auto w = Writer(scratch[]);
    if (!serialize(w,e.scene(),stack) || !matchesDocument(scratch[0..w.used],e.scene(),stack)) return 269;
    PixelMap map;
    scope(exit) map.clear();
    Pixel before, after, clear;
    if (!map.prepare(&renderPixels,e.scene(),false,stack.page) ||
        !map.read(Point(270,300),before) || before.alpha != 255 ||
        !map.read(Point(180,300),clear) || clear.alpha) return 270;
    // A fitted export retains the mask, the active layer and the source geometry.
    if (!writePngAtSize("phase045-mask.png"w.ptr,e.scene(),stack.page,Page(800,800),ResizeAnchor.center) ||
        !whiteExport("phase046-mask.png"w.ptr,Page(800,800)) ||
        !trimExport("phase048-mask.png"w.ptr,Page(800,800)) ||
        !regionExport("phase049-mask.png"w.ptr,PageRegion(180,240,180,120),PngMode.transparent) ||
        !regionExport("phase052-mask.png"w.ptr,PageRegion(180,240,180,120),PngMode.transparent,200) ||
        !sizedRegion("phase053-mask.png"w.ptr,PageRegion(180,240,180,120),PngMode.transparent,
                     RegionScale(180,RegionScale.Unit.height),270,180,1.5) ||
        e.canUndo() || e.dirty() || !e.onMask() || e.activeLayer != 2 || e.selected != 0 ||
        e.layers != stack || e.scene() != doc.content()) return 285;
    // The mask extends beyond the artwork. A late failure must not move any earlier object.
    if (e.resizeCanvas(Page(600,1000),ResizeAnchor.topLeft) != ResizeResult.wouldCrop ||
        e.canUndo() || e.layers != stack || e.scene() != doc.content()) return 271;
    const target = Page(1800,1200);
    if (e.resizeCanvas(target,ResizeAnchor.center) != ResizeResult.resized || !e.dirty() ||
        e.layers.page != target || e.activeLayer != 2 || !e.onMask() || e.selected != 0 ||
        e.strokes[0].gradient.start != Point(200,300) || e.strokes[0].gradient.end != Point(600,300) ||
        e.strokes[1].maskFor != 1 || !e.strokes[2].layerHidden) return 272;
    foreach (i; 0 .. 3)
    {
        if (e.strokes[i].style != doc.items[i].style || e.strokes[i].id != doc.items[i].id) return 273;
        foreach (j; 0 .. doc.items[i].loop.count)
        {
            auto shifted = doc.items[i].loop.nodes[j];
            shifted.shift(Point(100,100));
            if (shifted != e.strokes[i].loop.nodes[j]) return 274;
        }
    }
    if (!map.prepare(&renderPixels,e.scene(),false,target) || !map.read(Point(370,400),after) ||
        after != before || !map.read(Point(280,400),clear) || clear.alpha) return 275;
    auto saved = Writer(scratch[w.used..$]);
    if (!serialize(saved,e.scene(),e.layers) ||
        !matchesDocument(scratch[w.used..w.used+saved.used],e.scene(),e.layers)) return 276;
    e.undo();
    auto again = Writer(scratch[w.used+saved.used..$]);
    if (e.dirty() || e.canUndo() || e.layers != stack || e.scene() != doc.content() ||
        e.activeLayer != 2 || e.selected != 0 || !serialize(again,e.scene(),e.layers) ||
        w.used != again.used || scratch[0..w.used] != scratch[w.used+saved.used..w.used*2+saved.used]) return 277;
    e.redo();
    if (!e.dirty() || e.layers.page != target || e.activeLayer != 2 || e.selected != 0 ||
        !matchesDocument(scratch[w.used..w.used+saved.used],e.scene(),e.layers)) return 278;

    e.undo();
    const fitted = Page(800,800);
    if (e.resizeCanvas(fitted,ResizeAnchor.center,true) != ResizeResult.resized ||
        e.canRedo() || !e.dirty() || e.layers.page != fitted || e.activeLayer != 2 ||
        !e.onMask() || e.selected != 0 || e.strokes[0].style.width != 4 ||
        e.strokes[0].gradient.start != Point(50,250) || e.strokes[0].gradient.end != Point(250,250) ||
        e.strokes[1].maskFor != 1 || e.strokes[1].style != doc.items[1].style ||
        !e.strokes[2].layerHidden || e.strokes[2].style.width != 10) return 279;
    foreach (i; 0 .. 3)
        foreach (j; 0 .. doc.items[i].loop.count)
        {
            const node = doc.items[i].loop.nodes[j];
            const scaled = e.strokes[i].loop.nodes[j];
            const offset = Point(0,150);
            if (scaled.anchor != plus(times(node.anchor,0.5),offset) ||
                scaled.incoming != plus(times(node.incoming,0.5),offset) ||
                scaled.outgoing != plus(times(node.outgoing,0.5),offset)) return 280;
        }
    if (!map.prepare(&renderPixels,e.scene(),false,fitted) || !map.read(Point(135,300),after) ||
        after.alpha != 255 || !map.read(Point(90,300),clear) || clear.alpha ||
        !map.read(Point(135,75),clear) || clear.alpha) return 281;
    auto fittedFile = Writer(scratch[w.used..$]);
    if (!serialize(fittedFile,e.scene(),e.layers) ||
        !matchesDocument(scratch[w.used..w.used+fittedFile.used],e.scene(),e.layers)) return 282;
    e.undo();
    auto restored = Writer(scratch[w.used+fittedFile.used..$]);
    if (e.dirty() || e.canUndo() || e.layers != stack || e.scene() != doc.content() ||
        !serialize(restored,e.scene(),e.layers) || restored.used != w.used ||
        scratch[0..w.used] != restored.buffer[0..restored.used]) return 283;
    e.redo();
    if (!matchesDocument(scratch[w.used..w.used+fittedFile.used],e.scene(),e.layers)) return 284;
    return 0;
}

private int sizedPng()
{
    LayerStack stack;
    stack.page = Page(160,100);
    doc.count = 4;
    auto lines = doc.items[0..doc.count];
    foreach (i,ref line; lines)
    {
        line = Stroke.init;
        line.id = cast(uint)i+1;
        line.defaultName();
        line.style.width = i == 1 ? 5 : 20;
        line.style.profile = Profile.even;
        line.style.paint.stroke = 0x184b92;
        line.style.paint.solid = false;
        line.span(Point(0,50*i),Point(160,50*i));
    }
    // Top and bottom strokes extend outside the original page. Hidden
    // paint in the middle must not appear in either exported image.
    lines[3].span(Point(0,25),Point(160,25));
    lines[3].hidden = true;
    e.load(lines,stack);
    if (!e.selectId(2) || !e.rename("Temporary"w)) return 286;
    e.undo();
    auto before = Writer(scratch[]);
    if (e.dirty() || e.canUndo() || !e.canRedo() || e.selected != 1 ||
        !serialize(before,e.scene(),e.layers)) return 287;

    RasterFrame frame;
    foreach (i; 0 .. 9)
    {
        const pos = cast(ResizeAnchor)i;
        if (!frame.fitPage(stack.page,Page(80,81),pos) || frame.zoom != 0.5 ||
            frame.offset != Point(0,(i/3)*15.5) || !frame.clipPage ||
            !frame.fitPage(stack.page,Page(401,200),pos) || frame.zoom != 2 ||
            frame.offset != Point((i%3)*40.5,0)) return 288;
    }
    if (!frame.fitPage(Page(3200,3200),Page(1,1),ResizeAnchor.center) ||
        frame.zoom != 1.0/3200 || frame.clipPage ||
        !frame.fitPage(Page(1,1),Page(3200,3200),ResizeAnchor.center) || frame.zoom != 3200 ||
        frame.fitPage(stack.page,Page(0,10),ResizeAnchor.center) ||
        frame.fitPage(stack.page,Page(10,8193),ResizeAnchor.center) ||
        frame.fitPage(stack.page,Page(10,10),cast(ResizeAnchor)9)) return 289;

    enum square = "phase045-square.png"w;
    enum wide = "phase045-wide.png"w;
    if (!writePngAtSize(square.ptr,e.scene(),stack.page,Page(80,80),ResizeAnchor.center) ||
        !writePngAtSize(wide.ptr,e.scene(),stack.page,Page(400,200),ResizeAnchor.right)) return 290;
    // The same frame requested through Live must produce identical PNG bytes.
    Block preview;
    scope(exit) preview.free();
    if (!whiteExport("phase046-square.png"w.ptr,Page(80,80)) ||
        !trimExport("phase048-square.png"w.ptr,Page(80,80)) ||
        !frame.fitPage(stack.page,Page(80,80),ResizeAnchor.center) || frame.paper ||
        !renderPng(preview,e.scene(),frame) || !unchanged(square.ptr,preview) ||
        writePngAtSize(square.ptr,e.scene(),stack.page,Page(8193,1),ResizeAnchor.top) ||
        !unchanged(square.ptr,preview)) return 291;
    const box = PageRegion(37,13,91,61);
    if (!regionExport("phase049-crop.png"w.ptr,box,PngMode.transparent) ||
        !regionExport("phase049-white.png"w.ptr,box,PngMode.white) ||
        !regionExport("phase049-trim.png"w.ptr,box,PngMode.trimmed) ||
        !regionExport("phase049-edge.png"w.ptr,PageRegion(159,99,1,1),PngMode.transparent)) return 301;
    if (!regionExport("phase052-crop.png"w.ptr,box,PngMode.transparent,200) ||
        !regionExport("phase052-white.png"w.ptr,box,PngMode.white,200) ||
        !regionExport("phase052-trim.png"w.ptr,box,PngMode.trimmed,200) ||
        !regionExport("phase052-edge.png"w.ptr,PageRegion(159,99,1,1),PngMode.transparent,400)) return 304;
    const byWidth = RegionScale(137,RegionScale.Unit.width);
    const byHeight = RegionScale(101,RegionScale.Unit.height);
    if (!sizedRegion("phase053-width.png"w.ptr,box,PngMode.transparent,byWidth,137,92,137.0/91) ||
        !sizedRegion("phase053-height.png"w.ptr,box,PngMode.white,byHeight,151,101,101.0/61) ||
        !sizedRegion("phase053-trim.png"w.ptr,box,PngMode.trimmed,byWidth,137,92,137.0/91) ||
        !frame.crop(stack.page,box,byWidth) || frame.cropExtent.y >= 92 || frame.cropExtent.y <= 91.5)
        return 308;
    if (PageRegion(0,0,2,3).pixels(stack.page,RegionScale(3,RegionScale.Unit.width)) != Page(3,5) ||
        PageRegion(0,0,1,100).pixels(stack.page,RegionScale(1,RegionScale.Unit.height)) != Page(1,1) ||
        PageRegion(0,0,3,2).pixels(stack.page,RegionScale(5,RegionScale.Unit.width)) != Page(5,3)) return 309;
    foreach (invalidSize; [RegionScale(0,RegionScale.Unit.width),RegionScale(8193,RegionScale.Unit.width),
                           RegionScale(8192,RegionScale.Unit.height),RegionScale(uint.max,RegionScale.Unit.height)])
        if (frame.crop(stack.page,box,invalidSize) ||
            writePngRegion(square.ptr,e.scene(),stack.page,box,PngMode.transparent,null,invalidSize) ||
            !unchanged(square.ptr,preview)) return 310;
    // A scaled image may be larger than its page. The limit applies before trimming.
    const large = Page(3200,3200);
    if (!frame.crop(large,PageRegion(2400,2400,800,800),RegionScale(400)) || frame.width != 3200 ||
        frame.height != 3200 || frame.zoom != 4 ||
        !frame.crop(stack.page,box,RegionScale(50)) || frame.width != 46 || frame.height != 31) return 305;
    foreach (tooBig; [PageRegion(0,0,2049,1),PageRegion(0,0,1,2049)])
        if (frame.crop(large,tooBig,RegionScale(400)) ||
            writePngRegion(square.ptr,e.scene(),large,tooBig,PngMode.trimmed,null,RegionScale(400)) ||
            !unchanged(square.ptr,preview)) return 306;
    foreach (badScale; [0u,99u,300u,uint.max])
        if (frame.crop(stack.page,box,RegionScale(badScale)) ||
            writePngRegion(square.ptr,e.scene(),stack.page,box,PngMode.transparent,null,RegionScale(badScale)) ||
            !unchanged(square.ptr,preview)) return 307;
    foreach (invalid; [PageRegion.init,PageRegion(0,0,0,5),PageRegion(0,-1,50,2),PageRegion(-1,5,7,3),
                       PageRegion(1,1,160,50),PageRegion(5,2,20,99),PageRegion(int.max,2,10,10)])
        if (frame.crop(stack.page,invalid) || writePngRegion(square.ptr,e.scene(),stack.page,invalid)) return 302;
    PngResult empty;
    if (writePngRegion(square.ptr,e.scene(),stack.page,PageRegion(20,20,40,8),PngMode.trimmed,&empty) ||
        !empty.empty || !unchanged(square.ptr,preview)) return 303;
    auto after = Writer(scratch[before.used..$]);
    if (e.dirty() || e.canUndo() || !e.canRedo() || e.selected != 1 || e.layers != stack ||
        !serialize(after,e.scene(),e.layers) || after.used != before.used ||
        after.buffer[0..after.used] != scratch[0..before.used]) return 292;
    e.redo();
    if (!e.dirty() || !e.canUndo() || e.canRedo() ||
        !writePngAtSize(wide.ptr,e.scene(),stack.page,Page(400,200),ResizeAnchor.right) ||
        !e.dirty() || !e.canUndo() || e.layers != stack) return 293;
    return 0;
}

private int trimCases()
{
    LayerStack stack;
    stack.page = Page(64,48);
    auto shapes = doc.items[0..4];
    foreach (i, ref s; shapes)
    {
        s = Stroke.init;
        s.id = cast(uint)i+1;
        s.defaultName();
        s.style.paint.outline = false;
        s.style.paint.solid = true;
        s.style.paint.fill = i ? 0x184b92 : 0xffffff;
    }
    shapes[0].loop.box(Point(21,11),Point(29,19),false);
    // Quarter-pixel coverage at 1% opacity yields a single alpha step.
    shapes[1].loop.box(Point(8.75,6),Point(9,7),false);
    shapes[1].style.paint.fillOpacity = 1;
    shapes[2].loop.box(Point(51,36),Point(52,37),false);
    shapes[3].loop.box(Point(0,0),Point(64,48),false);
    shapes[3].hidden = true;
    e.load(shapes,stack);
    enum full = "phase048-full.png"w;
    enum trimmed = "phase048-trim.png"w;
    if (!writePng(full.ptr,e.scene(),stack.page) || !trimExport(trimmed.ptr,stack.page)) return 296;
    PngResult size;
    if (!writePngAtSize("phase048-one.png"w.ptr,shapes[2..3],stack.page,stack.page,
                        ResizeAnchor.center,PngMode.trimmed,&size) || size != PngResult(1,1,false,51,36)) return 297;

    // Empty and invisible drawings must not replace an existing destination.
    Block baseline;
    scope(exit) baseline.free();
    if (!readProject(trimmed.ptr,baseline)) return 298;
    shapes[2].style.paint.fillOpacity = 0;
    foreach (first; 2 .. 5)
    {
        if (writePngAtSize(trimmed.ptr,shapes[first..4],stack.page,stack.page,ResizeAnchor.center,
                           PngMode.trimmed,&size) || !size.empty || !unchanged(trimmed.ptr,baseline)) return 299;
    }
    shapes[3].hidden = false;
    if (!writePngAtSize("phase048-full-bleed.png"w.ptr,shapes[3..4],stack.page,stack.page,
                        ResizeAnchor.center,PngMode.trimmed,&size) || size != PngResult(64,48)) return 300;
    return 0;
}

private int combineChecks()
{
    LayerStack stack;
    stack.count = 6;
    auto paths = doc.items[0..stack.count];
    foreach (i,label; ["Open"w,"Blink"w,"Smile"w,"Rest"w,"Blue"w,"Grey"w])
    {
        const id = cast(uint)(i+1);
        auto layer = Layer(id,layerName(label));
        layer.folder = layerName(i < 2 ? "Eyes"w : i < 4 ? "Mouth"w : "Colors"w);
        layer.collapsed = i < 2;
        layer.folderHidden = i >= 2 && i < 4;
        layer.hidden = i == 1 || i == 5;
        stack.rows[i] = layer;
        auto s = &paths[i];
        *s = Stroke.init;
        s.id = id;
        s.defaultName();
        s.span(Point(20,50+i*15),Point(120,50+i*15));
        stack.bind(cast(int)i,*s);
    }
    const uint[2] choices = [2,3], conflict = [2,1], missing = [2,99];
    if (!stack.valid() || !stack.ordered(paths)) return 470;
    e.load(paths,stack);
    const before = e.revision();
    if (e.setVariants(null) != Placement.invalid || e.setVariants(conflict[]) != Placement.invalid ||
        e.setVariants(missing[]) != Placement.invalid || e.revision() != before ||
        e.canUndo() || e.layers != stack || e.scene() != paths) return 471;
    if (e.setVariants(choices[]) != Placement.ready || e.scene()[1].layerHidden || e.scene()[2].layerHidden ||
        !e.scene()[0].layerHidden || !e.scene()[3].layerHidden || !e.layers.rows[1].collapsed ||
        e.layers.rows[4..6] != stack.rows[4..6] || e.scene()[4..6] != paths[4..6]) return 472;
    auto saved = Writer(scratch[]);
    const rev = e.revision();
    if (!serialize(saved,e.scene(),e.layers) || !matchesDocument(scratch[0..saved.used],e.scene(),e.layers) ||
        e.setVariants(choices[]) != Placement.unchanged || e.revision() != rev) return 473;
    e.undo();
    if (e.canUndo() || e.dirty() || e.layers != stack || e.scene() != paths) return 474;
    e.redo();
    if (!matchesDocument(scratch[0..saved.used],e.scene(),e.layers)) return 475;
    stack.rows[3].locked = true;
    stack.bind(3,paths[3]);
    e.load(paths,stack);
    if (e.setVariants(choices[]) != Placement.locked || e.layers != stack || e.scene() != paths ||
        e.canUndo() || e.dirty()) return 476;
    return 0;
}

private int variantChecks()
{
    LayerStack stack;
    stack.page = Page(128,96);
    stack.count = 7;
    auto paths = doc.items[0..stack.count];
    foreach (i, label; ["Background"w,"Open"w,"Shape"w,"Light"w,"Closed"w,"Bypass"w,"Foreground"w])
    {
        const id = cast(uint)(i+1);
        auto layer = Layer(id,layerName(label));
        if (i == 1 || i == 3 || i == 4) layer.folder = layerName("Expression"w);
        if (i == 0) layer.locked = true;
        if (i == 2) layer.mask = Mask.reveal;
        if (i == 3) layer.clipped = true;
        if (i == 5) { layer.mask = Mask.hide; layer.hidden = true; }
        stack.rows[i] = layer;
        auto s = &paths[i];
        *s = Stroke.init;
        s.id = id;
        s.defaultName();
        s.style.paint.outline = false;
        s.style.paint.fill = i == 1 ? 0x2266bb : i == 3 ? 0x44cc55 : 0xcc4422;
        if (i == 0 || i == 6) s.loop.box(Point(4,4),Point(12,12),false);
        else s.loop.box(Point(20,20),Point(i == 2 ? 60 : 110,i == 3 ? 40 : 80),false);
    }
    foreach (i,ref s; paths) stack.bind(cast(int)i,s);
    if (!stack.valid() || !stack.ordered(paths) || stack.variantStatus(2,paths) != Placement.ready ||
        stack.variantStatus(1,paths) != Placement.invalid || stack.variantStatus(4,paths) != Placement.invalid ||
        stack.variantStatus(3,paths) != Placement.invalid) return 450;
    e.load(paths,stack);
    if (!e.chooseLayer(2) || !e.changeLayer(LayerOp.showOnly,2) ||
        e.layers.variantStatus(2,e.scene()) != Placement.unchanged ||
        e.layers.rows[0] != stack.rows[0] || e.layers.rows[6] != stack.rows[6] ||
        e.layers.rows[3] != stack.rows[3] || e.layers.rows[5] != stack.rows[5] ||
        !e.layers.rows[4].hidden || !e.layers.ordered(e.scene())) return 451;
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,e.scene(),false,stack.page) ||
        !map.read(Point(30,30),p) || p.rgb != 0x44cc55 ||
        !map.read(Point(30,55),p) || p.rgb != 0x2266bb ||
        !map.read(Point(95,55),p) || p.alpha) return 452;
    const first = e.layers;
    const rev = e.revision();
    e.changeLayer(LayerOp.showOnly,2);
    if (e.revision() != rev || !e.chooseLayer(5) || !e.changeLayer(LayerOp.showOnly,5) ||
        !e.layers.rows[1].hidden || e.layers.rows[4].hidden || e.layers.rows[3].hidden ||
        e.layers.effect(1) != Mask.reveal || e.layers.effect(4) != Mask.none) return 453;
    map.clear();
    if (!map.prepare(&renderPixels,e.scene(),false,stack.page) ||
        !map.read(Point(30,30),p) || p.rgb != 0xcc4422 ||
        !map.read(Point(95,55),p) || p.rgb != 0xcc4422) return 454;
    auto saved = Writer(scratch[]);
    if (!serialize(saved,e.scene(),e.layers) ||
        !matchesDocument(scratch[0..saved.used],e.scene(),e.layers)) return 455;
    e.undo();
    if (e.layers != first || !e.layers.ordered(e.scene())) return 456;
    e.redo();
    if (!matchesDocument(scratch[0..saved.used],e.scene(),e.layers)) return 457;
    e.undo(); e.undo();
    if (e.dirty() || e.canUndo() || e.layers != stack || e.scene() != paths) return 458;
    if (!e.changeLayer(LayerOp.hideFolder,2) || !e.changeLayer(LayerOp.showOnly,5) ||
        e.layers.hiddenFolders() || !e.layers.rows[1].hidden || e.layers.rows[4].hidden) return 459;
    foreach (i; 1 .. 6)
    {
        auto check = stack;
        check.rows[i].locked = true;
        if (check.variantStatus(2,paths) != Placement.locked || check.edit(paths,LayerOp.showOnly,2,ObjectName.init))
            return 460;
    }
    paths[3].locked = true;
    if (stack.variantStatus(5,paths) != Placement.locked) return 461;
    paths[3].locked = false;
    stack.rows[6].clipped = true;
    if (stack.variantStatus(2,paths) != Placement.clipping) return 462;
    stack.rows[6].clipped = false;
    stack.rows[1].clipped = true;
    if (stack.variantStatus(5,paths) != Placement.clipping) return 463;
    return 0;
}

private int exportCropChecks()
{
    import studio.ink : InkCrop;
    const page = Page(3200,3200);
    View view;
    view.page = page;
    view.resize(40,40,0,1);
    view.center = Point(220,220);
    view.zoom = 1;
    const crop = InkCrop(view);

    Stroke s;
    s.a = s.h1 = Point(50,205);
    s.b = s.h2 = Point(50,235);
    if (!crop.outside(s)) return 411;
    s.h1.x = s.h2.x = 275;
    if (crop.outside(s)) return 412;
    s.a.x = s.b.x = s.h1.x = s.h2.x = 180;
    s.style.width = maxWidth;
    if (crop.outside(s)) return 413;
    s.loop.box(Point(20,20),Point(80,80),false);
    s.style.paint.outline = false;
    if (!crop.outside(s)) return 414;
    s.loop.nodes[0].outgoing = Point(310,305);
    if (crop.outside(s)) return 415;

    // A wholly distant reveal mask makes this crop transparent, including
    // the layer clipped to that base. A hide mask leaves the base visible.
    auto rows = doc.items[0..3];
    foreach (i, ref row; rows)
    {
        row = Stroke.init;
        row.id = row.layer = cast(uint)(i+1);
        row.style.paint.outline = false;
        row.style.paint.fill = i ? 0x184b92 : 0xec7744;
        row.loop.box(Point(160,160),Point(270,270),false);
    }
    rows[0].layerMask = Mask.reveal;
    rows[1].maskFor = 1;
    rows[1].loop.box(Point(700,300),Point(850,450),false);
    rows[2].clipBase = 1;
    RasterFrame frame;
    Block blank, reveal, hide, expected;
    scope(exit) { blank.free(); reveal.free(); hide.free(); expected.free(); }
    if (!frame.crop(page,PageRegion(200,200,40,40),RegionScale(60,RegionScale.Unit.width)) ||
        !renderPng(blank,null,frame) || !renderPng(reveal,rows,frame) ||
        !sameBytes(blank,reveal)) return 416;
    rows[0].layerMask = Mask.hide;
    if (!renderPng(hide,rows,frame) || sameBytes(blank,hide)) return 417;
    rows[2].clipBase = 0;
    if (!renderPng(expected,rows[2..3],frame) || !sameBytes(expected,hide)) return 418;
    return 0;
}

private int viewSetChecks()
{
    import studio.platform.swatchfile : GuideLayout;
    import studio.platform.viewset : saveViewSet, PlaneScale;
    enum planes = "phase087-planes.zip"w;
    if (GetFileAttributesW(planes.ptr) != uint.max) return 408;
    enum path = "phase086-views.zip"w;
    if (GetFileAttributesW(path.ptr) != uint.max) return 403;
    LayerStack stack;
    stack.page = Page(103,67);
    auto shapes = doc.items[0..3];
    foreach (i, ref s; shapes)
    {
        s = Stroke.init;
        s.id = cast(uint)(i+1);
        s.style.paint.outline = false;
        s.style.paint.fill = i ? 0x184b92 : 0xec7744;
        s.defaultName();
    }
    shapes[0].loop.box(Point(32,20),Point(36,24),false);
    shapes[1].loop.box(Point(68,30),Point(70,34),false);
    shapes[2].loop.box(Point(0,0),Point(103,67),false);
    shapes[2].hidden = true;
    e.load(shapes,stack);
    if (!e.selectId(1)) return 404;
    const rev = e.revision();
    auto layout = GuideLayout(FigureGuides(3),Landmarks.init,true);
    const before = layout;
    if (saveViewSet(path.ptr,e.scene(),Page(2,67),layout) || GetFileAttributesW(path.ptr) != uint.max) return 405;
    if (!saveViewSet(path.ptr,e.scene(),stack.page,layout) || layout != before) return 406;
    Block bytes;
    scope(exit) bytes.free();
    if (!readProject(path.ptr,bytes) || saveViewSet(path.ptr,null,stack.page,layout) ||
        !unchanged(path.ptr,bytes) || e.dirty() || e.canUndo() || e.revision() != rev ||
        e.selected != 0 || e.layers != stack || e.scene() != shapes) return 407;
    layout.figures.columns = 4;
    layout.showFace = true;
    layout.face.percent = [42,68,85];
    foreach (bad; [""w,"0"w,"1000000"w,"17.25"w,"-1"w," +2"w,"1mm"w])
        if (PlaneScale.parse(bad).valid()) return 410;
    const scale = PlaneScale.parse("1725"w);
    if (!scale.valid() || scale.hundredths(15) != 146625 || !PlaneScale.parse("999999"w).valid() ||
        !PlaneScale.parse("1"w).valid() || PlaneScale.init.millimeters != 1000 ||
        saveViewSet(planes.ptr,e.scene(),stack.page,layout,true,PlaneScale(0)) ||
        GetFileAttributesW(planes.ptr) != uint.max) return 411;
    if (!saveViewSet(planes.ptr,e.scene(),stack.page,layout,true,scale) || e.dirty() ||
        e.revision() != rev || e.scene() != shapes || !unchanged(path.ptr,bytes)) return 409;
    return 0;
}

private int pastedPaths()
{
    static __gshared Stroke[2] art;
    foreach (i,ref s; art)
    {
        s.id = cast(uint)(100+i);
        s.defaultName();
        s.group = layerName("Curve set"w);
    }
    art[0].span(Point(60,220),Point(730,400));
    art[0].pressure.levels[4] = 45;
    art[1].loop.box(Point(120,170),Point(640,350),true);
    art[1].gradient = Gradient(FillKind.linear,0x443322,Point(125,200),Point(550,210));
    e.load(null);
    if (!e.pastePaths(art[],1) || e.count != 2 || e.selected != 1 ||
        e.strokes[0].pressure != art[0].pressure || e.strokes[1].gradient != art[1].gradient ||
        e.strokes[0].name != art[0].name || e.strokes[1].loop != art[1].loop) return 418;
    auto w = Writer(scratch[]);
    if (!serialize(w,e.scene(),e.layers) ||
        !matchesDocument(scratch[0..w.used],e.scene(),e.layers)) return 419;
    return 0;
}

extern(C) void documentTestEntry()
{
    int status = decimals();
    if (!status) status = roundTrip();
    if (!status) status = invalidFiles();
    if (!status) status = files();
    if (!status) status = sharedOpacity();
    if (!status) status = capacity();
    if (!status) status = erasedInk();
    if (!status) status = pressureInk();
    if (!status) status = layered();
    if (!status) status = blendModes();
    if (!status) status = clippingMasks();
    if (!status) status = layerMasks();
    if (!status) status = folderRules();
    if (!status) status = folderControls();
    if (!status) status = directOrdering();
    if (!status) status = copyLimits();
    if (!status) status = canvasSizes();
    if (!status) status = customSizes();
    if (!status) status = resizeArt();
    if (!status) status = sizedPng();
    if (!status) status = trimCases();
    if (!status) status = combineChecks();
    if (!status) status = variantChecks();
    if (!status) status = exportCropChecks();
    if (!status) status = viewSetChecks();
    if (!status) status = pastedPaths();
    ExitProcess(status);
}
