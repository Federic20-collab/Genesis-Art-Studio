// SPDX-License-Identifier: 0BSD
module sample_tests;

import studio.curves;
import studio.document : Document, loadProject;
import studio.editor;
import studio.palette : Channel;
import studio.platform.png : renderPixels;
import studio.preview : PixelMap, Pixel;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Document artwork;
private __gshared Editor e;
private __gshared Stroke[3] shapes;

private int runTests()
{
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (map.read(Point(),p) || map.prepare(null,null,false)) return 1;
    foreach (i, ref s; shapes)
    {
        s.id = cast(uint)i+1;
        s.defaultName();
        s.loop.box(Point(20,20),Point(400,300),false);
        s.style.paint.outline = false;
    }
    shapes[0].style.paint.fill = 0xff0000;
    shapes[0].style.paint.fillOpacity = 50;
    shapes[1].loop.box(Point(220,20),Point(400,300),false);
    shapes[1].style.paint.fill = 0x1234ab;
    shapes[1].locked = true;
    shapes[2].style.paint.fill = 0x00ff00;
    shapes[2].hidden = true;
    if (!map.prepare(&renderPixels,shapes[],false)) return 2;
    if (!map.read(Point(100.99,60),p) || p.rgb != 0xff0000 || p.alpha < 127 || p.alpha > 128) return 3;
    if (!map.read(Point(260,60),p) || p.rgb != 0x1234ab || p.alpha != 255) return 4;
    if (!map.read(Point(1599.9,999.9),p) || p.alpha || p.rgb) return 5;
    foreach (bad; [Point(-0.1,0),Point(0,-1),Point(1600,0),Point(0,1000),Point(double.nan,5)])
        if (map.read(bad,p)) return 6;
    if (!map.prepare(&renderPixels,shapes[],true) || !map.paper() ||
        !map.read(Point(),p) || p.rgb != 0xffffff || p.alpha != 255) return 7;
    if (!map.read(Point(80,60),p) || p.alpha != 255 || (p.rgb != 0xff7f7f && p.rgb != 0xff8080)) return 8;
    map.clear();
    if (map.ready() || map.read(Point(),p)) return 9;

    e.load(shapes[]);
    if (!e.applySample(Channel.fill,0x765432) || e.pen.paint.fill != 0x765432 || e.dirty()) return 10;
    if (!e.selectId(2) || e.applySample(Channel.fill,0xabcdef)) return 11;
    if (!e.selectId(1) || !e.applySample(Channel.fill,0x1234ab) || !e.dirty() ||
        e.strokes[0].style.paint.fillOpacity != 50) return 12;
    if (!e.applySample(Channel.fill,0x1234ab)) return 13;
    e.undo();
    if (e.dirty() || e.strokes[0] != shapes[0]) return 14;
    if (!e.applySample(Channel.stroke,0x112233) || !e.strokes[0].style.paint.outline) return 15;
    if (e.applySample(Channel.stroke,0x1000000)) return 16;

    if (!loadProject("art\\eye-001\\Lagoon-Prism.genart"w.ptr,artwork) || artwork.count != 137) return 17;
    if (!map.prepare(&renderPixels,artwork.content(),false)) return 18;
    View view;
    view.resize(940,620,114,1.5);
    view.wheel(Point(430,370),240);
    view.pan(22,-12);
    auto cursor = view.screen(Point(800.5,500.5));
    if (!map.read(view.document(cursor),p) || p.alpha != 255) return 19;
    e.load(artwork.content());
    if (!e.selectId(25)) return 20;
    e.toggleGradient();
    if (!e.editingGradient()) return 21;
    foreach (i; 0 .. e.strokes[e.selected].gradient.count())
    {
        e.selectStop(i);
        auto before = e.strokes[e.selected];
        auto stop = e.currentStop();
        const rgb = stop.rgb ^ 0xffffff;
        if (!e.applySample(Channel.fill,rgb) || e.currentStop().rgb != rgb ||
            e.currentStop().opacity != stop.opacity || e.currentStop().position != stop.position) return 22;
        e.undo();
        if (e.strokes[e.selected] != before) return 23;
    }
    return 0;
}

extern(C) void sampleTestEntry()
{
    ExitProcess(runTests());
}
