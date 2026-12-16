// SPDX-License-Identifier: 0BSD
module view_tests;

import studio.view;
import core.sys.windows.winbase : ExitProcess;

private bool near(double a, double b)
{
    return a - b < 1e-8 && b - a < 1e-8;
}

private bool same(Point a, Point b)
{
    return near(a.x, b.x) && near(a.y, b.y);
}

// Failure codes identify the broken invariant in the command-line build.
private int test()
{
    View v;
    const cursor = Point(173.25, 392.625);
    const landmark = Point(1277.375, 50.625);
    foreach (i; 0 .. 5)
    {
        const ratio = 1.0 + i * 0.25;
        v.fit();
        v.resize(1088, 700, 60, ratio);
        if (!same(v.screen(Sheet.middle), Point(544, 410))) return 10;
        if (!near(v.screen(Point()).y, 96) || !near(v.scale(), 0.628)) return 11;
        if (!v.contains(cursor) || v.contains(Point(20, 59)) || v.contains(Point(20, 760))) return 12;
        const anchor = v.document(cursor);
        const initial = v.zoom;
        foreach (j; 0 .. 4) v.wheel(cursor, 30);
        if (!near(v.zoom, initial * 1.2) || !same(anchor, v.document(cursor))) return 13;
        v.wheel(cursor, -120);
        if (!near(initial, v.zoom) || !same(v.center, Sheet.middle)) return 14;
        foreach (delta; [-32768, 32767, -120, 35, -1])
        {
            v.wheel(cursor, delta);
            if (!same(anchor, v.document(cursor))) return 15;
            if (delta == -32768 && v.zoom != View.minZoom) return 16;
            if (delta == 32767 && v.zoom != View.maxZoom) return 17;
            if (!same(landmark, v.document(v.screen(landmark)))) return 18;
            const step = v.gridSpacing() * v.scale();
            if (step < 24 || step > 72) return 19;
        }
        v.actualSize();
        if (v.zoom != 1 || !near(v.scale() * ratio, 1)) return 20;
        const before = v.screen(landmark);
        v.pan(-150, 73);
        if (!same(v.screen(landmark), Point(before.x - 150, before.y + 73))) return 21;
        const preserved = v.center;
        v.resize(430, 280, 60, 2);
        if (!same(v.document(v.midpoint()), preserved) || v.zoom != 1 || v.fitted) return 22;
        v.fit();
        if (!v.fitted || !same(v.center, Sheet.middle) || !near(v.screen(Point()).x, 48.6)) return 23;
        v.resize(372, 700, 60, 1);
        if (!near(v.screen(Point()).x, 36)) return 24;
        v.resize(0, 0, 0, 0);
        if (!near(v.width, 372) || !near(v.pixelRatio, 1)) return 25;
    }
    if (pageEdge("1"w) != 1 || pageEdge("0032"w) != 32 || pageEdge("3200"w) != 3200 ||
        pageEdge(""w) || pageEdge("0"w) || pageEdge("3201"w) || pageEdge("99999999999"w) ||
        pageEdge("90.5"w) || pageEdge("8px"w) || pageEdge("-1"w) || pageEdge(" 24"w)) return 28;
    if (pageNumber("0"w) != 0 || pageNumber("0000"w) != 0 ||
        pageNumber("0417"w) != 417 || pageNumber("3200"w) != 3200) return 32;
    foreach (bad; [""w," "w,"-1"w,"+0"w,"1.5"w,"0px"w,"1 "w,"3201"w,"9999999999999"w])
        if (pageNumber(bad) >= 0) return 33;
    if (!PageRegion(0,0,1,1).valid(Page(1,1)) ||
        !PageRegion(3199,3199,1,1).valid(Page(3200,3200)) ||
        PageRegion(1,0,int.max,1).valid(Page.init) ||
        PageRegion(0,int.max,1,1).valid(Page.init)) return 34;
    if (Page(0,200).valid() || Page(1,3201).valid() || Page(-1,500).valid() ||
        !Page(1,1).valid() || !Page(3200,3200).valid() || Page(1537,911).preset()) return 29;
    foreach (page; [Page(1,1),Page(1,3200),Page(3200,1),Page(1537,911),Page(3200,3200)])
    {
        View custom;
        custom.page = page;
        custom.resize(900,680,52,1.5);
        const pixel = Point(page.width-0.5,page.height-0.5);
        if (!same(custom.center,page.middle()) || !same(custom.document(custom.screen(pixel)),pixel)) return 30;
        const mark = custom.screen(pixel);
        custom.wheel(mark,120);
        if (!same(custom.document(mark),pixel)) return 31;
    }
    foreach (page; pagePresets)
    {
        View canvas;
        canvas.page = page;
        canvas.resize(900,680,52,1.5);
        const corner = canvas.screen(Point(page.width,page.height));
        if (!same(canvas.center,page.middle()) || corner.x > 900 || corner.y > 732) return 26;
        canvas.actualSize();
        canvas.pan(19,-35);
        const edge = Point(page.width-2,page.height-1);
        const edgeCursor = canvas.screen(edge);
        canvas.wheel(edgeCursor,120);
        if (!same(canvas.document(edgeCursor),edge)) return 27;
    }
    return 0;
}

extern(C) void viewTestEntry()
{
    ExitProcess(test());
}
