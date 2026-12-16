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
    View fixedView;
    fixedView.page = Page(443,329);
    fixedView.fixedGrid = 10;
    foreach (zoom; [View.minZoom,0.05,0.5,1.0,4.0,32.0])
    {
        fixedView.zoom = zoom;
        if (fixedView.gridPoint(Point(143,126)) != Point(140,130) ||
            fixedView.gridPoint(Point(442,328)) != Point(443,329) ||
            fixedView.visibleGridSpacing()*fixedView.scale() < 8 ||
            cast(int)fixedView.visibleGridSpacing()%10) return 82;
    }
    View small;
    small.page = Page(8192,8192);
    small.resize(360,300,0,1);
    small.fit();
    if (small.screen(Point()).y < 0 || small.screen(Point(8192,8192)).y > 300) return 83;
    View v;
    const cursor = Point(173.25, 392.625);
    const landmark = Point(1277.375, 50.625);
    foreach (i; 0 .. 5)
    {
        const ratio = 1.0 + i * 0.25;
        v.fit();
        v.resize(1088, 700, 60, ratio);
        foreach (pixel; -2048 .. 2049)
            if (v.clientPixel(pixel/ratio) != pixel) return 80;
        if (v.clientPixel(10.75/ratio) != 11 || v.clientPixel(-10.75/ratio) != -11) return 81;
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
    if (pageEdge("1"w) != 1 || pageEdge("0032"w) != 32 || pageEdge("8192"w) != 8192 ||
        pageEdge(""w) || pageEdge("0"w) || pageEdge("8193"w) || pageEdge("99999999999"w) ||
        pageEdge("90.5"w) || pageEdge("8px"w) || pageEdge("-1"w) || pageEdge(" 24"w)) return 28;
    if (pageNumber("0"w) != 0 || pageNumber("0000"w) != 0 ||
        pageNumber("0417"w) != 417 || pageNumber("8192"w) != 8192) return 32;
    foreach (bad; [""w," "w,"-1"w,"+0"w,"1.5"w,"0px"w,"1 "w,"8193"w,"9999999999999"w])
        if (pageNumber(bad) >= 0) return 33;
    if (!PageRegion(0,0,1,1).valid(Page(1,1)) ||
        !PageRegion(8191,8191,1,1).valid(Page(8192,8192)) ||
        PageRegion(1,0,int.max,1).valid(Page.init) ||
        PageRegion(0,int.max,1,1).valid(Page.init)) return 34;
    if (Page(0,200).valid() || Page(1,8193).valid() || Page(-1,500).valid() ||
        !Page(1,1).valid() || !Page(8192,8192).valid() || Page(1537,911).preset()) return 29;
    foreach (page; [Page(1,1),Page(1,8192),Page(8192,1),Page(1537,911),Page(8192,8192)])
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
    if (FigureGuides.readHeight("7.5"w) != 15 || FigureGuides.readHeight("6,5"w) != 13 ||
        FigureGuides.readHeight("12.0"w) != 24 || FigureGuides.readHeight("2"w) != 4) return 35;
    foreach (bad; [""w,"3,7"w,"8.55"w,".5"w,"-3"w,"1.5"w,"12.5"w,"8."w,"7 px"w])
        if (FigureGuides.readHeight(bad)) return 36;
    foreach (invalid; [FigureGuides(0),FigureGuides(5),FigureGuides(1,3),FigureGuides(2,25),
                      FigureGuides(2,12,-1),FigureGuides(2,12,26)])
        if (invalid.valid()) return 37;
    foreach (page; [Page.init,Page(1001,1599),Page(1,1),Page(8192,8192)])
    foreach (n; 1 .. 5)
    foreach (h; 4 .. 25)
    foreach (m; [0,6,25])
    {
        const g = FigureGuides(n,h,m);
        if (!g.valid() || !near(g.level(page,0),page.height*m/100.0) ||
            !near(g.level(page,h),page.height*(100-m)/100.0)) return 38;
        foreach (i; 0 .. n)
            if (!near(g.axis(page,i)+g.axis(page,n-1-i),page.width)) return 39;
        foreach (i; 0 .. h)
            if (!near(g.level(page,i+1)-g.level(page,i),page.height*(100-2*m)/(100.0*h))) return 40;
    }
    foreach (n; 1 .. 5)
    foreach (w; 1 .. maxPageEdge+1)
    {
        const g = FigureGuides(n);
        const page = Page(w,911);
        if (g.columnBounds(page,-1).valid(page) || g.columnBounds(page,n).valid(page)) return 46;
        int right;
        foreach (i; 0 .. n)
        {
            const b = g.columnBounds(page,i);
            if (w < n)
            {
                if (b.valid(page)) return 47;
                continue;
            }
            if (!b.valid(page) || b.x != right || b.y || b.height != page.height ||
                b.width < w/n || b.width > (w+n-1)/n) return 48;
            right = b.x+b.width;
            const error = right*n-w*(i+1);
            if (error*2 <= -n || error*2 > n) return 49;
        }
        if (w >= n && right != w) return 50;
    }
    foreach (page; [Page.init,Page(1,1),Page(1537,911),Page(3200,2000)])
    foreach (n; 2 .. 5)
    foreach (column; 0 .. n)
    foreach (fraction; [0.0,0.125,0.5,0.993])
    {
        const g = FigureGuides(n);
        View referenceView;
        referenceView.page = page;
        referenceView.center = Point((column+fraction)*page.width/n,page.height*0.41);
        referenceView.zoom = 3.75;
        const start = referenceView.center;
        if (g.columnAt(page,start.x) != column || g.columnAt(page,-1) != -1 ||
            g.columnAt(page,page.width) != -1) return 51;
        const next = (column+1)%n;
        if (referenceView.stepColumn(g,false) != next || !near(referenceView.center.x,(next+fraction)*page.width/n) ||
            referenceView.center.y != start.y || referenceView.zoom != 3.75 || referenceView.fitted) return 52;
        if (referenceView.stepColumn(g,true) != column || !same(start,referenceView.center)) return 53;
        foreach (repeat; 0 .. 10*n) referenceView.stepColumn(g,false);
        if (!same(start,referenceView.center)) return 54;
        referenceView.center.x = -12;
        if (referenceView.stepColumn(g,false) || !near(referenceView.center.x,g.axis(page,0))) return 55;
        referenceView.center.x = page.width+15;
        if (referenceView.stepColumn(g,true) != n-1 || !near(referenceView.center.x,g.axis(page,n-1))) return 56;
        const single = FigureGuides(1);
        const before = referenceView;
        if (referenceView.stepColumn(single,true) != -1 || referenceView != before) return 57;
    }
    FaceGuides face;
    if (!face.valid() || FaceGuides([0,44,55]).valid() || FaceGuides([1,50,100]).valid() ||
        FaceGuides([23,23,61]).valid() || FaceGuides([50,67,61]).valid()) return 58;
    foreach (n; 1 .. 5)
    foreach (halves; [4,15,24])
    {
        const profile = FigureGuides(n,halves,10,false);
        const sheet = Page(1603,1001);
        if (!near(face.level(sheet,profile,0),profile.level(sheet,1))) return 59;
        const custom = FaceGuides([46,65,84]);
        foreach (i,val; custom.percent)
            if (!near(custom.level(sheet,profile,cast(int)i),100.1+800.8*2*val/(100*halves))) return 60;
    }
    const narrow = Page(301,1001);
    const four = FigureGuides(4,4,0);
    foreach (gap; [1,37,50,99])
    {
        face.spacing = gap;
        if (!face.valid() || !near(face.eyeX(narrow,four,false),37.625-30.1*gap/100) ||
            !near(face.eyeX(narrow,four,true),37.625+30.1*gap/100) ||
            !near(face.level(narrow,four,0),four.level(narrow,1))) return 61;
    }
    foreach (gap; [-1,0,100,101])
    {
        face.spacing = gap;
        if (face.valid()) return 62;
    }
    Landmarks marks;
    if (!marks.valid()) return 41;
    static immutable int[4][4] invalidMarks = [[0,20,30,40],[1,20,30,100],[7,8,8,9],[7,6,9,10]];
    foreach (bad; invalidMarks)
        if (Landmarks(bad).valid()) return 42;
    const guide = FigureGuides(3,15,10);
    if (!near(marks.level(Page.init,guide,0),244) || !near(marks.level(Page.init,guide,3),700))
        return 43;
    marks.place(1,43);
    if (marks.percent != [18,43,51,75] || !near(marks.level(Page(800,2000),guide,1),888)) return 44;
    marks.place(0,-500);
    marks.place(1,98);
    marks.place(2,-1000);
    marks.place(3,700);
    marks.place(-1,15);
    marks.place(4,45);
    if (marks.percent != [1,50,51,99] || !marks.valid()) return 45;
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
