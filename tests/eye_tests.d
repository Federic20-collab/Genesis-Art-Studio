// SPDX-License-Identifier: 0BSD
module eye_tests;

import studio.curves;
import studio.document;
import studio.editor;
import studio.svg;
import studio.platform.png;
import studio.view;
import studio.groups;
import studio.platform.files : Block, sameBytes;
import studio.preview : RasterFrame;
import core.sys.windows.winbase : ExitProcess, GetFileAttributesW;

private __gshared Document a, b, copy, shaded;
private __gshared Editor edit;

private int verify(ref Document original, wstring source, wstring restored, wstring svg, wstring png)
{
    if (!loadProject(source.ptr,original) || original.count < 10) return 1;
    edit.load(original.content());
    if (edit.dirty() || edit.canUndo()) return 2;
    if (!saveProject(restored.ptr,edit.strokes[0..edit.count])) return 3;
    if (!loadProject(restored.ptr,copy) || copy.count != original.count) return 4;
    foreach (i; 0 .. copy.count)
    {
        if (copy.items[i] != original.items[i]) return 5;
        foreach (j; 0 .. i) if (copy.items[i].name == copy.items[j].name) return 6;
    }
    if (!writeSvg(svg.ptr,copy.content())) return 7;
    if (!writePng(png.ptr,copy.content())) return 8;
    return 0;
}

private void rectangle(ref Stroke s, double x1, double x2, uint rgb)
{
    s = Stroke.init;
    s.style.paint.outline = false;
    s.style.paint.fill = rgb;
    s.loop.box(Point(x1,0),Point(x2,Sheet.height),false);
}

private int compare()
{
    if (a.count != b.count || a.count != 137) return 10;
    bool changed;
    foreach (i; 0 .. a.count)
    {
        if (a.items[i] == b.items[i]) continue;
        if (a.items[i].id != 100 || changed || a.items[i].loop.count != 8) return 11;
        auto expected = a.items[i];
        expected.loop.nodes[3].shift(Point(0,-90));
        if (expected != b.items[i]) return 12;
        changed = true;
    }
    if (!changed) return 13;
    edit.load(a.content());
    edit.selectId(31);
    edit.accept(b.content());
    if (edit.dirty() || !edit.canUndo() || edit.strokes[edit.selected].id != 31) return 14;
    edit.undo();
    foreach (i; 0 .. a.count) if (edit.strokes[i] != a.items[i]) return 15;
    edit.redo();
    foreach (i; 0 .. b.count) if (edit.strokes[i] != b.items[i]) return 16;

    // Grouping must leave every rendered pixel and stacking position intact.
    if (!edit.groupByPrefix()) return 20;
    GroupIndex index;
    index.rebuild(edit.strokes[0..edit.count],edit.selectedMask());
    const pupil = index.row(edit.find(31));
    if (index.total != 13 || pupil < 0 || index.rows[pupil].count != 7) return 21;
    foreach (i; 0 .. b.count)
    {
        auto check = edit.strokes[i];
        if (!check.group[0]) return 22;
        check.group[] = 0;
        if (check != b.items[i]) return 23;
    }
    Block grouped, plain;
    scope(exit) { grouped.free(); plain.free(); }
    RasterFrame area;
    if (!renderPng(grouped,edit.strokes[0..edit.count],area) ||
        !renderPng(plain,b.content(),area) || !sameBytes(grouped,plain)) return 24;
    edit.undo();
    if (edit.dirty()) return 25;

    // The pair is a viewing proof. Both original canvases stay transparent.
    if (a.count+b.count+2 > maxCurves) return 17;
    rectangle(copy.items[0],0,3200,0xfffaf5);
    rectangle(copy.items[1],1599,1601,0xecdcd5);
    copy.count = 2;
    foreach (ref s; a.content()) copy.items[copy.count++] = s;
    foreach (ref s; b.content())
    {
        auto shifted = &copy.items[copy.count++];
        *shifted = s;
        const d = Point(Sheet.width,0);
        if (s.closed())
            foreach (i; 0 .. s.loop.count) shifted.loop.nodes[i].shift(d);
        else
        {
            shifted.a.x += d.x; shifted.b.x += d.x;
            shifted.h1.x += d.x; shifted.h2.x += d.x;
        }
    }
    if (!writePng("pair.png"w.ptr,copy.content(),3200)) return 18;
    return 0;
}

private int reflection()
{
    const code = verify(shaded,"../../art/eye-001/Lagoon-Gradient.genart"w,
                        "Gradient.genart"w,"Gradient.svg"w,"Gradient.png"w);
    if (code) return code;
    if (shaded.count != b.count) return 26;
    bool found;
    foreach (i; 0 .. b.count)
    {
        auto expected = b.items[i];
        if (expected.id == 67)
        {
            expected.gradient = Gradient(FillKind.radial,0x75d8ff,Point(560,374),Point(640,402));
            found = true;
        }
        if (expected != shaded.items[i]) return 27;
    }
    return found ? 0 : 28;
}

private int prism()
{
    const code = verify(shaded,"../../art/eye-001/Lagoon-Prism.genart"w,
                        "Prism.genart"w,"Prism.svg"w,"Prism.png"w);
    if (code) return code;
    if (shaded.count != b.count) return 29;
    int changed;
    foreach (i; 0 .. b.count)
    {
        auto check = shaded.items[i];
        if (check.gradient.active())
        {
            switch (check.id)
            {
                case 22, 24, 25, 29, 31:
                    if (check.gradient.kind != FillKind.linear) return 30;
                    break;
                case 26, 67:
                    if (check.gradient.kind != FillKind.radial) return 31;
                    break;
                default: return 32;
            }
            if (check.gradient.count() != (check.id == 25 ? 6 : 5)) return 33;
            // Only the gradient and its first RGB value may differ from Lagoon B.
            check.gradient = Gradient.init;
            check.style.paint.fill = b.items[i].style.paint.fill;
            ++changed;
        }
        if (check != b.items[i]) return 34;
    }
    if (changed != 7) return 35;
    import studio.palette : Channel;
    immutable uint[9] white = [67,68,69,72,74,77,78,82,85];
    const rev = edit.revision();
    if (!edit.selectId(67) || !edit.selectColor(Channel.fill,0xffffff) ||
        edit.selectionCount() != white.length || edit.selected != edit.find(67)) return 42;
    foreach (id; white)
        if (!edit.selectedAt(edit.find(id))) return 43;
    if (edit.dirty() || edit.canUndo() || edit.revision() != rev || edit.scene() != shaded.content()) return 44;
    import studio.selection : ColorReplacement;
    if (!edit.beginPaintPreview() ||
        edit.previewReplacement(ColorReplacement(Channel.fill,0xffffff,0xadecfe)) != white.length ||
        !edit.finishPaintPreview(true) || edit.selectionCount() != white.length) return 45;
    foreach (i, ref s; edit.scene())
    {
        auto expected = shaded.items[i];
        if (edit.selectedAt(cast(int)i)) expected.style.paint.fill = 0xadecfe;
        if (s != expected) return 46;
    }
    edit.undo();
    if (edit.dirty() || edit.canUndo() || edit.revision() != rev || edit.scene() != shaded.content()) return 47;
    return 0;
}

// The public workshop drawing should behave exactly as the release guide describes.
private int amberOrbit()
{
    if (!loadProject("../../art/orbit-001/Amber-Orbit.genart"w.ptr,a) ||
        a.count != 110 || a.layers.count != 8 || !a.layers.ordered(a.content())) return 36;
    foreach (i; 3 .. 7)
        if (a.layers.rows[i].folderLabel() != "Planet light"w || a.layers.rows[i].collapsed ||
            a.layers.hiddenAt(i) || a.layers.clipBase(i) != (i == 3 ? 0 : 4)) return 37;
    if (a.layers.rows[5].blend != Blend.multiply || a.layers.rows[6].blend != Blend.screen ||
        !a.layers.rows[0].locked || !a.layers.rows[7].locked) return 38;
    edit.load(a.content(),a.layers);
    if (edit.activeLayer != 7 || !edit.duplicateLayer(true) || edit.count != 133 ||
        edit.layers.count != 12 || edit.activeLayer != 12 || edit.layers.clipBase(10) != 9) return 39;
    edit.undo();
    if (edit.dirty() || edit.layers != a.layers || edit.scene() != a.content()) return 40;
    if (!saveProject("Amber-Orbit.genart"w.ptr,edit.scene(),null,false,edit.layers) ||
        !loadProject("Amber-Orbit.genart"w.ptr,copy) || copy.layers != a.layers ||
        copy.content() != a.content()) return 41;
    return 0;
}

private int mira()
{
    import studio.layers : LayerOp, maxLayers;
    if (!loadProject("../../art/mira-001/Mira-Portrait.genart"w.ptr,b) ||
        b.count != 308 || b.layers.page != Page(1600,1920) ||
        !loadProject("../../art/mira-001/Mira.genart"w.ptr,a) ||
        a.count != 559 || a.layers.count != 16 || a.layers.page != Page(2400,3200)) return 42;
    edit.load(a.content(),a.layers);
    if (!edit.changeLayer(LayerOp.add,17,"Shadow"w) || !edit.changeLayer(LayerOp.mask,15) ||
        edit.layers.count != 18 || edit.layers.maskFor(edit.layers.find(18)) != 15) return 43;
    // Only the sleeve's mask binding may differ. Geometry, paint and order stay exact.
    b.count = a.count;
    foreach (i, ref path; a.content())
    {
        b.items[i] = path;
        if (path.layer == 15) b.items[i].layerMask = Mask.hide;
    }
    if (edit.resizeCanvas(Page(2400,8192),ResizeAnchor.top) != ResizeResult.resized ||
        edit.scene() != b.content()) return 44;
    for (int i = 0; i < 3; ++i) edit.undo();
    if (edit.dirty() || edit.layers != a.layers || edit.scene() != a.content()) return 45;
    for (int i = 0; i < 3; ++i) edit.redo();
    while (edit.layers.count < maxLayers)
    {
        const id = cast(uint)(edit.layers.count+1);
        wchar[4] name = ['L',cast(wchar)('0'+id/100),cast(wchar)('0'+id/10%10),cast(wchar)('0'+id%10)];
        if (!edit.changeLayer(LayerOp.add,id,name[])) return 46;
    }
    const rev = edit.revision();
    if (edit.changeLayer(LayerOp.add,129,"Extra"w) || edit.changeLayer(LayerOp.mask,16) ||
        edit.resizeCanvas(Page(2400,8193),ResizeAnchor.top) != ResizeResult.invalid ||
        edit.revision() != rev || edit.layers.page != Page(2400,8192) || edit.scene() != b.content()) return 47;
    enum file = "Extended.genart"w;
    if (!saveProject(file.ptr,edit.scene(),null,false,edit.layers) || !loadProject(file.ptr,copy) ||
        copy.layers != edit.layers || copy.content() != b.content()) return 48;
    return 0;
}

extern(C) void eyeTestEntry()
{
    foreach (name; ["A.genart"w, "B.genart"w, "A.svg"w, "B.svg"w, "A.png"w, "B.png"w, "pair.png"w,
                   "Gradient.genart"w, "Gradient.svg"w, "Gradient.png"w,
                   "Prism.genart"w, "Prism.svg"w, "Prism.png"w, "Amber-Orbit.genart"w, "Extended.genart"w])
        if (GetFileAttributesW(name.ptr) != uint.max) ExitProcess(19);
    int status = verify(a,"../../art/eye-001/Lagoon-A.genart"w,"A.genart"w,"A.svg"w,"A.png"w);
    if (!status) status = verify(b,"../../art/eye-001/Lagoon-B.genart"w,"B.genart"w,"B.svg"w,"B.png"w);
    if (!status) status = compare();
    if (!status) status = reflection();
    if (!status) status = prism();
    if (!status) status = amberOrbit();
    if (!status) status = mira();
    ExitProcess(status);
}
