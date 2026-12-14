// SPDX-License-Identifier: CC0-1.0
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
    return changed == 7 ? 0 : 35;
}

extern(C) void eyeTestEntry()
{
    foreach (name; ["A.genart"w, "B.genart"w, "A.svg"w, "B.svg"w, "A.png"w, "B.png"w, "pair.png"w,
                   "Gradient.genart"w, "Gradient.svg"w, "Gradient.png"w,
                   "Prism.genart"w, "Prism.svg"w, "Prism.png"w])
        if (GetFileAttributesW(name.ptr) != uint.max) ExitProcess(19);
    int status = verify(a,"../../art/eye-001/Lagoon-A.genart"w,"A.genart"w,"A.svg"w,"A.png"w);
    if (!status) status = verify(b,"../../art/eye-001/Lagoon-B.genart"w,"B.genart"w,"B.svg"w,"B.png"w);
    if (!status) status = compare();
    if (!status) status = reflection();
    if (!status) status = prism();
    ExitProcess(status);
}
