// SPDX-License-Identifier: 0BSD
module workspace_tests;

import studio.workspace;
import studio.editor;
import studio.curves : Stroke;
import studio.platform.png : CanvasProbe;
import studio.platform.direct2d : Pixels;
import studio.curves : Blend, Mask;
import studio.layers : LayerOp, Placement, LayerStack;
import studio.preview : PixelMap, Pixel;
import studio.platform.png : renderPixels;
import studio.mirror;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

// Exercise the same hit regions and action dispatch as the interactive
// workspace. No window, pointer events or personal settings are required.
private __gshared Workspace ui;
private __gshared Renderer renderer;

private bool reachable(Action action)
{
    const b = ui.button(action);
    if (!ui.enabled(action) || b.right <= b.left || b.bottom <= b.top ||
        b.left < 0 || b.right > ui.windowWidth || b.bottom > ui.paintTop()+footer) return false;
    return ui.hit(Point((b.left+b.right)/2,(b.top+b.bottom)/2)) == action;
}

private int dragChecks(uint dpi, uint width)
{
    ui.editor.load(null);
    ui.resize(width*dpi/96,820*dpi/96,dpi);
    ui.showList(true);
    ui.activate(Action.layerTab);
    if (!ui.editor.changeLayer(LayerOp.add,2,"B"w) || !ui.editor.changeLayer(LayerOp.add,3,"C"w) ||
        !ui.editor.changeLayer(LayerOp.add,4,"D"w) || !ui.editor.changeLayer(LayerOp.mask,2)) return 100;
    ui.list.sync(ui.editor,ui.view.height,true);
    const x = ui.view.width+90, y = header+ui.list.firstY(ui.view.height);
    const top = Point(x,y+12), low = Point(x,y+4*34+23);
    const mask = Point(x,y+2*34+18);
    const before = ui.editor.layers;
    ui.editor.markSaved();
    if (ui.beginLayerDrag(Point(ui.windowWidth-57,y+15)) || ui.beginLayerDrag(Point(ui.windowWidth-29,y+15)) ||
        !ui.beginLayerDrag(mask)) return 101;
    ui.previewLayerDrag(top);
    if (ui.layerDrag.result != Placement.ready || ui.layerDrag.gap != 0 ||
        ui.editor.layers != before || ui.editor.dirty()) return 102;
    ui.finishLayerDrag(true);
    if (ui.layerDrag.index >= 0 || ui.editor.dirty() || ui.editor.layers != before ||
        !ui.beginLayerDrag(mask)) return 103;
    ui.previewLayerDrag(top);
    ui.previewLayerDrag(Point(x-150,y+19));
    ui.finishLayerDrag(false);
    if (ui.editor.dirty() || !ui.beginLayerDrag(mask)) return 104;
    ui.previewLayerDrag(top);
    ui.finishLayerDrag(false);
    if (ui.editor.layers.rows[3].id != 2 || ui.editor.layers.maskFor(4) != 2 ||
        !ui.editor.dirty() || ui.editor.activeLayer != 5) return 105;
    ui.editor.undo();
    if (ui.editor.dirty() || ui.editor.layers != before ||
        !ui.editor.changeLayer(LayerOp.folder,2,"Pair"w) ||
        !ui.editor.changeLayer(LayerOp.folder,3,"Pair"w)) return 106;
    ui.list.sync(ui.editor,ui.view.height);
    const label = Point(x,y+34+14);
    if (!ui.beginLayerDrag(label)) return 107;
    ui.previewLayerDrag(Point(x+2,label.y+1));
    ui.finishLayerDrag(false);
    ui.list.sync(ui.editor,ui.view.height);
    if (!ui.editor.layers.rows[1].collapsed || ui.list.count != 3 || !ui.beginLayerDrag(label)) return 108;
    ui.previewLayerDrag(low);
    if (ui.layerDrag.gap != 3 || ui.layerDrag.result != Placement.ready) return 109;
    ui.finishLayerDrag(false);
    if (ui.editor.layers.rows[0].id != 2 || ui.editor.layers.maskFor(1) != 2 ||
        ui.editor.layers.rows[2].id != 3 || !ui.editor.layers.rows[2].collapsed) return 110;
    ui.editor.undo();
    if (!ui.editor.changeLayer(LayerOp.lock,3)) return 111;
    ui.list.sync(ui.editor,ui.view.height);
    ui.editor.markSaved();
    if (!ui.beginLayerDrag(top)) return 112;
    ui.previewLayerDrag(low);
    if (ui.layerDrag.result != Placement.locked) return 113;
    ui.finishLayerDrag(false);
    if (ui.editor.dirty() || ui.editor.layers.rows[4].id != 4) return 114;
    ui.list.setQuery("Pair"w);
    ui.list.sync(ui.editor,ui.view.height);
    if (ui.beginLayerDrag(top)) return 115;
    ui.list.reset();
    ui.editor.load(null);
    ui.activate(Action.groupTab);
    return 0;
}

private int gridChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe, renderPng;
    import studio.preview : RasterFrame;
    import studio.platform.files : Block;
    import studio.document : Writer, serialize, matchesDocument;

    if (CoInitializeEx(null,2) < 0) return 120;
    scope(exit) CoUninitialize();
    // Cross both squares with 50% black on an otherwise empty part of the page.
    ui.editor.use(Tool.curve);
    ui.editor.pen.paint.stroke = 0;
    ui.editor.pen.paint.strokeOpacity = 50;
    ui.editor.pen.width = 16;
    if (!ui.editor.begin(ui.view,Point(100,100),false,true)) return 135;
    ui.editor.move(ui.view,Point(500,100));
    ui.editor.finish();
    ui.showList(false);
    ui.editor.use(Tool.pan);
    ui.editor.markSaved();
    const revision = ui.editor.revision();
    const selection = ui.editor.selected;
    char[8192] data;
    auto saved = Writer(data);
    RasterFrame frame;
    Block clear, white;
    scope(exit) { clear.free(); white.free(); }
    if (ui.transparency || !serialize(saved,ui.editor.scene(),ui.editor.layers) ||
        !frame.fitPage(ui.view.page,Page(160,100),ResizeAnchor.center) ||
        !renderPng(clear,ui.editor.scene(),frame)) return 121;
    frame.paper = true;
    if (!renderPng(white,ui.editor.scene(),frame)) return 122;

    // Check alternating cells on the page and the pasteboard outside it.
    foreach (uint dpi; [96u,144u,192u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(960*dpi/96,688*dpi/96);
        ui.resize(size.w,size.h,dpi);
        ui.view.fit();
        uint at(double x, double y)
        {
            const origin = ui.view.screen(Point());
            return probe.rgb(cast(uint)((origin.x+x)*dpi/96),cast(uint)((origin.y+y)*dpi/96));
        }
        bool checks()
        {
            return renderer.paint(null,size,ui) && renderer.hasGridBrush() &&
                   at(6,6) == 0xf3f4f6 && at(18,6) == 0xd4d7de && at(6,18) == 0xd4d7de &&
                   at(18,18) == 0xf3f4f6 && at(30,6) == 0xf3f4f6 && at(-6,6) < 0x404040;
        }
        if (!renderer.attachProbe(probe,size) || !renderer.paint(null,size,ui) ||
            at(6,6) != 0xffffff || at(18,6) != 0xffffff) return 123;
        const initial = ui.view;
        ui.toggleTransparency();
        if (!ui.transparency || ui.view != initial || !checks()) return 124;
        ui.view.zoomAt(ui.view.screen(Point()),1);
        ui.view.pan(23,16);
        if (!checks() || at(300*96.0/dpi,300*96.0/dpi) != 0x804000) return 125;
        if (dpi == 96)
        {
            const pale = at(270,100) >> 16, gray = at(282,100) >> 16;
            if (pale < 120 || pale > 123 || gray < 105 || gray > 107) return 136;
        }

        const editing = ui.view;
        ui.togglePreview();
        if (!ui.preview || !checks()) return 126;
        ui.toggleTransparency();
        if (!renderer.paint(null,size,ui) || at(18,6) != 0xffffff) return 127;
        ui.togglePreview();
        if (ui.preview || ui.transparency || ui.view != editing) return 128;
    }

    // The sample map remains active, with no background color in empty pixels.
    scope(exit) ui.dropper.clear();
    Pixel p;
    if (!ui.dropper.prepare(&renderPixels,ui.editor.scene(),false)) return 129;
    ui.activate(Action.grid);
    ui.toggleTransparency();
    if (!ui.grid || !ui.picking() || !ui.dropper.read(Point(18,6),p) || p.alpha ||
        !ui.dropper.read(Point(300,300),p) || p != Pixel(0x804000,255) ||
        !ui.dropper.prepare(&renderPixels,ui.editor.scene(),true) ||
        !ui.dropper.read(Point(18,6),p) || p != Pixel(0xffffff,255)) return 130;
    foreach (paper; [false,true])
    {
        frame.paper = paper;
        Block result;
        scope(exit) result.free();
        if (!renderPng(result,ui.editor.scene(),frame) ||
            result.bytes != (paper ? white.bytes : clear.bytes)) return 131;
    }
    if (ui.editor.dirty() || ui.editor.revision() != revision || ui.editor.selected != selection ||
        !matchesDocument(data[0..saved.used],ui.editor.scene(),ui.editor.layers)) return 132;
    ui.dropper.clear();
    ui.activate(Action.grid);
    ui.editor.undo();
    ui.toggleTransparency();
    if (!ui.editor.dirty() || !ui.editor.canRedo() || ui.grid || ui.transparency) return 133;
    ui.editor.redo();
    if (ui.editor.dirty() || ui.editor.revision() != revision) return 134;
    return 0;
}

private int regionChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe;

    if (CoInitializeEx(null,2) < 0) return 140;
    scope(exit) CoUninitialize();
    const revision = ui.editor.revision();
    const selection = ui.editor.selected;
    ui.showList(true);
    ui.grid = true;
    foreach (uint dpi; [96u,144u,192u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(960*dpi/96,688*dpi/96);
        ui.resize(size.w,size.h,dpi);
        ui.view.fit();
        const original = ui.view;
        ui.beginRegion();
        if (!ui.region.active || ui.region.ready() || ui.isPan() || ui.inList(Point(930,300)) ||
            ui.enabled(Action.exportRegion) || !ui.enabled(Action.cancelRegion)) return 141;
        if (ui.enabled(Action.reuseRegion) || ui.enabled(Action.regionSize)) return 164;
        if (ui.region.scale != RegionScale(100) || !reachable(Action.region1x) || !reachable(Action.region2x) ||
            !reachable(Action.region4x)) return 181;
        ui.activate(Action.reuseRegion);
        if (ui.region.ready()) return 165;
        const page = ui.view.page;
        if (!ui.enabled(Action.regionBounds) || ui.hit(Point(660,30)) != Action.regionBounds ||
            ui.initialBounds() != PageRegion(0,0,1600,1000)) return 155;
        ui.view.pan(9,-13);
        ui.view.zoomAt(ui.view.midpoint(),ui.view.zoom*1.15);
        void drag(Point a, Point b, bool cancel = false)
        {
            ui.region.begin(ui.view,ui.view.screen(a));
            ui.region.update(ui.view,ui.view.screen(b));
            ui.region.finish(cancel);
        }
        drag(Point(900,600),Point(900,600));
        if (ui.region.ready()) return 142;
        drag(Point(1050.2,649.9),Point(549.9,250.4));
        const first = PageRegion(550,250,500,400);
        if (ui.region.bounds != first || !ui.enabled(Action.exportRegion) ||
            ui.hit(Point(880,30)) != Action.exportRegion || ui.hit(Point(784,30)) != Action.cancelRegion) return 143;
        if (!renderer.attachProbe(probe,size) || !renderer.paint(null,size,ui)) return 144;
        uint sample(Point p)
        {
            const q = ui.view.screen(p);
            return probe.rgb(cast(uint)(q.x*dpi/96),cast(uint)(q.y*dpi/96));
        }
        if (sample(Point(800,500)) != 0xffffff || sample(Point(1250,500)) >= 0xaaaaaa) return 145;
        drag(Point(800,500),Point(1900,1200),true);
        if (ui.region.bounds != first) return 146;
        drag(Point(800,500),Point(1900,1200));
        if (ui.region.bounds != PageRegion(1100,600,500,400)) return 147;
        drag(Point(1100,600),Point(1200,780));
        if (ui.region.bounds != PageRegion(1200,780,400,220)) return 148;
        ui.region.nudge(ui.view.page,1,1,false);
        ui.region.nudge(ui.view.page,-1,-1,true);
        ui.region.nudge(ui.view.page,1,1,false);
        if (ui.region.bounds != PageRegion(1201,781,399,219)) return 149;
        drag(Point(200,100),Point(-100,-100));
        if (ui.region.bounds != PageRegion(0,0,200,100)) return 150;
        drag(Point(200,100),Point(1,1));
        ui.region.nudge(ui.view.page,-1,-1,true);
        if (ui.region.bounds != PageRegion(0,0,1,1)) return 151;

        const iris = PageRegion(417,185,640,640);
        const zoomed = ui.view;
        if (!ui.applyBounds(page,iris) || ui.initialBounds() != iris || ui.view != zoomed) return 156;
        foreach (invalid; [PageRegion(-1,0,1,1),PageRegion(0,-1,1,1),PageRegion(0,0,0,1),
                          PageRegion(0,0,1,0),PageRegion(961,185,640,640),PageRegion(417,361,640,640)])
            if (ui.applyBounds(page,invalid) || ui.region.bounds != iris || ui.view != zoomed) return 157;
        ui.view.fit();
        if (!ui.applyBounds(page,PageRegion(0,0,1600,1000)) || !ui.applyBounds(page,iris) ||
            ui.region.bounds != iris || !ui.view.fitted) return 158;
        ui.view.zoomAt(ui.view.midpoint(),8);
        const corner = PageRegion(1599,999,1,1);
        if (!ui.applyBounds(page,corner) || ui.region.bounds != corner ||
            ui.view.zoom != 8 || ui.view.center != Point(1599.5,999.5)) return 159;
        // A cancelled first frame cannot become reusable.
        ui.endRegion();
        if (ui.enabled(Action.regionBounds) || ui.applyBounds(page,iris)) return 160;
        ui.beginRegion();
        if (ui.enabled(Action.reuseRegion) || !ui.applyBounds(page,iris)) return 166;
        if (!reachable(Action.regionSize)) return 189;
        ui.region.scale = RegionScale(1024,RegionScale.Unit.width);
        if (!ui.enabled(Action.exportRegion) || ui.region.bounds.pixels(page,ui.region.scale) != Page(1024,1024) ||
            !renderer.paint(null,size,ui)) return 190;
        ui.applyBounds(page,PageRegion(0,0,200,100));
        if (ui.region.bounds.pixels(page,ui.region.scale) != Page(1024,512)) return 191;
        ui.applyBounds(page,PageRegion(0,0,10,100));
        if (ui.enabled(Action.exportRegion) || !ui.enabled(Action.regionSize)) return 192;
        ui.applyBounds(page,iris);
        const framing = ui.view;
        ui.activate(Action.region4x);
        if (ui.region.scale != RegionScale(400) || ui.region.bounds != iris || ui.view != framing ||
            !ui.enabled(Action.exportRegion) || !renderer.paint(null,size,ui)) return 182;
        // A 4x crop above the old 3200 edge is now valid. At a fixed height
        // of 8192 only the extra pixel of width puts it over budget.
        ui.applyBounds(page,PageRegion(0,0,801,800));
        if (!ui.enabled(Action.exportRegion)) return 183;
        ui.region.scale = RegionScale(8192,RegionScale.Unit.height);
        if (ui.enabled(Action.exportRegion) || !renderer.paint(null,size,ui)) return 183;
        ui.region.nudge(page,-1,0,true);
        if (!ui.enabled(Action.exportRegion) || ui.region.scale != RegionScale(8192,RegionScale.Unit.height)) return 184;
        ui.applyBounds(page,iris);
        ui.activate(Action.region2x);
        if (!ui.enabled(Action.exportRegion) || ui.region.scale != RegionScale(200) ||
            ui.region.bounds.pixels(page,ui.region.scale) != Page(1280,1280) || ui.view != framing) return 185;
        ui.regionExported();
        if (ui.region.active || ui.enabled(Action.reuseRegion) || ui.view != original) return 167;
        ui.beginRegion();
        if (ui.region.ready() || !reachable(Action.reuseRegion) || ui.region.scale != RegionScale(100)) return 168;
        ui.activate(Action.region4x);
        ui.inside = true;
        ui.pointer = Point(92,668);
        if (ui.hit(ui.pointer) != Action.reuseRegion || !renderer.paint(null,size,ui)) return 169;
        ui.inside = false;
        ui.view.actualSize();
        ui.activate(Action.reuseRegion);
        if (ui.region.bounds != iris || ui.view.zoom != 1 || !ui.enabled(Action.exportRegion)) return 170;
        if (ui.region.scale != RegionScale(400)) return 186;
        ui.activate(Action.region1x);
        if (ui.region.scale != RegionScale(100) || ui.region.bounds != iris) return 187;
        ui.region.nudge(page,7,9,false);
        ui.endRegion();
        ui.beginRegion();
        ui.activate(Action.reuseRegion);
        if (ui.region.bounds != iris) return 171;
        // A second successful export supersedes the first, even for one pixel.
        ui.applyBounds(page,corner);
        ui.regionExported();
        ui.beginRegion();
        ui.view.zoomAt(ui.view.midpoint(),8);
        ui.applyBounds(page,iris);
        ui.activate(Action.reuseRegion);
        if (ui.region.bounds != corner || ui.view.zoom != 8 || ui.view.center != Point(1599.5,999.5))
            return 172;
        ui.endRegion();
        if (ui.region.active || ui.region.ready() || ui.view != original || !ui.grid ||
            !ui.list.opened || ui.editor.revision() != revision || ui.editor.selected != selection ||
            ui.editor.dirty()) return 152;
        // This is the same reset used on New, Open and Recover with equal page sizes.
        ui.resetDrawingView();
    }
    // A replacement page from Live invalidates a frame selected on the old page.
    ui.beginRegion();
    if (ui.enabled(Action.reuseRegion)) return 173;
    ui.region.bounds = PageRegion(3,5,7,11);
    ui.regionExported();
    ui.beginRegion();
    ui.region.bounds = PageRegion(200,80,40,40);
    ui.resize(620,520,96);
    if (ui.hit(Point(324,30)) != Action.regionBounds || ui.hit(Point(425,30)) != Action.cancelRegion ||
        ui.hit(Point(545,30)) != Action.exportRegion) return 161;
    if (!reachable(Action.reuseRegion) || ui.hit(Point(92,500)) != Action.reuseRegion) return 174;
    if (!reachable(Action.region1x) || !reachable(Action.region2x) || !reachable(Action.region4x) ||
        !reachable(Action.regionSize)) return 188;
    ui.activate(Action.region2x);
    const oldPage = ui.view.page;
    ui.editor.layers.page = Page(31,53);
    if (ui.enabled(Action.reuseRegion)) return 175;
    if (ui.applyBounds(oldPage,PageRegion(0,0,2,2))) return 162;
    ui.syncPage();
    if (ui.region.ready() || !ui.region.active || ui.view.page != Page(31,53)) return 153;
    if (ui.enabled(Action.reuseRegion) || ui.region.scale != RegionScale(100)) return 176;
    if (ui.initialBounds() != PageRegion(0,0,31,53) || ui.applyBounds(oldPage,PageRegion(0,0,2,2)) ||
        ui.region.ready() || !ui.applyBounds(ui.view.page,PageRegion(30,52,1,1))) return 163;
    ui.endRegion();
    if (ui.view.page != Page(31,53) || !ui.view.fitted) return 154;
    ui.grid = false;
    ui.showList(false);
    return 0;
}

private int navigatorChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe, renderPng;
    import studio.preview : RasterFrame;
    import studio.platform.files : Block;

    if (CoInitializeEx(null,2) < 0) return 191;
    scope(exit) CoUninitialize();
    if (ui.navigatorOpen || ui.navigator().visible()) return 192;
    ui.showList(false);
    ui.toggleNavigator();
    foreach (uint dpi; [96u,144u,192u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        ui.editor.load(null);
        ui.syncPage();
        const size = Pixels(960*dpi/96,688*dpi/96);
        ui.resize(size.w,size.h,dpi);
        ui.view.fit();
        const n = ui.navigator();
        const middle = Point(n.paper.left+n.mini.width/2,n.paper.top+n.mini.height/2);
        const corner = Point(n.paper.left+n.mini.width/4,n.paper.top+n.mini.height/4);
        const close = Point(n.card.right-14,n.card.top+14);
        if (!n.visible() || !n.closeAt(close) || n.surface(close) || !n.surface(middle) ||
            n.position(middle) != Sheet.middle || n.contains(Point(n.card.right+1,middle.y)) ||
            n.locator(ui.view) != n.paper) return 193;
        uint sample(Point p)
        {
            return probe.rgb(cast(uint)(p.x*dpi/96),cast(uint)(p.y*dpi/96));
        }
        bool painted(uint rgb)
        {
            return renderer.paint(null,size,ui) && sample(middle) == rgb;
        }
        if (!renderer.attachProbe(probe,size) || !painted(0xffffff)) return 194;
        ui.editor.pen.paint.stroke = 0x1268a0;
        ui.editor.pen.width = 80;
        if (!ui.editor.begin(ui.view,ui.view.screen(Point(300,500)),false,true)) return 195;
        ui.editor.move(ui.view,ui.view.screen(Point(1300,500)));
        if (!painted(0x1268a0)) return 196;
        ui.toggleGrayscale();
        if (!painted(0x5a5a5a)) return 340;
        ui.toggleGrayscale();
        if (!painted(0x1268a0)) return 341;
        ui.editor.finish();
        ui.editor.markSaved();
        const revision = ui.editor.revision();
        const selected = ui.editor.selected;
        RasterFrame frame;
        Block before, after;
        scope(exit) { before.free(); after.free(); }
        if (!frame.fitPage(ui.view.page,Page(160,100),ResizeAnchor.center) ||
            !renderPng(before,ui.editor.scene(),frame)) return 197;
        ui.view.zoomAt(ui.view.midpoint(),2*ui.view.pixelRatio);
        const zoom = ui.view.zoom;
        const f = n.locator(ui.view);
        if (f.right-f.left < 62.39 || f.right-f.left > 62.41 ||
            f.bottom-f.top < 31.19 || f.bottom-f.top > 31.21 || !painted(0x1268a0) ||
            sample(corner) == 0xffffff) return 198;
        ui.navigate(corner);
        if (ui.view.zoom != zoom || ui.view.fitted || ui.view.center != Point(400,250)) return 199;
        if (!renderer.paint(null,size,ui) || sample(corner) != 0xffffff) return 211;
        ui.navigate(Point(-20,5000));
        if (ui.view.center != Point(0,1000)) return 200;
        ui.view.pan(-50000,50000);
        const outside = n.locator(ui.view);
        if (outside.left != outside.right || !renderer.paint(null,size,ui)) return 201;
        ui.navigate(middle,120);
        if (ui.view.center != Sheet.middle || ui.view.zoom <= zoom || !painted(0x1268a0)) return 202;
        const editing = ui.view;
        ui.togglePreview();
        if (ui.navigator().visible()) return 203;
        ui.togglePreview();
        ui.beginRegion();
        if (ui.navigator().visible()) return 204;
        ui.endRegion();
        if (editing != ui.view || !ui.navigator().visible() || ui.editor.revision() != revision ||
            ui.editor.selected != selected || ui.editor.dirty() || !renderPng(after,ui.editor.scene(),frame) ||
            before.bytes != after.bytes) return 205;
        ui.view.fit();
        ui.editor.undo();
        if (!painted(0xffffff) || !ui.editor.canRedo()) return 206;
        ui.editor.redo();
        if (!painted(0x1268a0) || ui.editor.dirty()) return 207;
        // A same-size document replacement must invalidate the cached artwork.
        ui.editor.load(null);
        if (!painted(0xffffff)) return 208;
    }
    ui.showList(true);
    ui.editor.layers.page = Page(1000,3200);
    ui.syncPage();
    const tall = ui.navigator();
    if (tall.card.right >= ui.view.width || tall.mini.width >= tall.mini.height ||
        tall.position(Point(tall.card.left,tall.card.top)) != Point()) return 209;
    ui.toggleNavigator();
    return ui.navigator().visible() ? 210 : 0;
}

private int figureChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe, renderPng;
    import studio.preview : RasterFrame;
    import studio.platform.files : Block;
    import studio.document : Writer, serialize, matchesDocument;

    if (CoInitializeEx(null,2) < 0) return 212;
    scope(exit) CoUninitialize();
    if (ui.showFigureGuides()) return 213;
    ui.showList(false);
    ui.editor.load(null);
    ui.syncPage();
    ui.view.fit();
    ui.editor.pen.paint.stroke = 0x673393;
    ui.editor.pen.width = 32;
    if (!ui.editor.begin(ui.view,ui.view.screen(Point(100,500)),false,true)) return 214;
    ui.editor.move(ui.view,ui.view.screen(Point(1500,500)));
    ui.editor.finish();
    ui.editor.use(Tool.pan);
    ui.editor.markSaved();
    const rev = ui.editor.revision();
    char[8192] data;
    auto saved = Writer(data);
    RasterFrame frame;
    Block before, after;
    scope(exit) { before.free(); after.free(); }
    if (!serialize(saved,ui.editor.scene(),ui.editor.layers) ||
        !frame.fitPage(ui.view.page,Page(160,100),ResizeAnchor.center) ||
        !renderPng(before,ui.editor.scene(),frame)) return 215;
    ui.figures = FigureGuides(4,16,10,true);
    ui.showFigures(true);
    foreach (uint dpi; [96u,144u,192u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(960*dpi/96,688*dpi/96);
        ui.resize(size.w,size.h,dpi);
        ui.view.fit();
        uint at(double x, double y)
        {
            const p = ui.view.screen(Point(x,y));
            return probe.rgb(cast(uint)(p.x*dpi/96),cast(uint)(p.y*dpi/96));
        }
        bool guide(double x, double y)
        {
            const rgb = at(x,y);
            return (rgb >> 16) < (rgb & 255) && ((rgb >> 8) & 255) < (rgb & 255);
        }
        if (!renderer.attachProbe(probe,size) || !ui.showFigureGuides() ||
            !renderer.paint(null,size,ui)) return 216;
        foreach (x; [200,600,1000,1400])
        {
            if (!guide(x,375) || !guide(x+88,400) || !guide(x+88,450) ||
                at(x+88,375) != 0xffffff || at(x,500) != 0x673393) return 217;
        }
        ui.face = FaceGuides([44,68,85],65);
        ui.displayFace(true);
        bool violet(double x, double y)
        {
            const rgb = at(x,y);
            return (rgb & 255) > (rgb >> 16) && (rgb >> 16) > ((rgb >> 8) & 255);
        }
        if (!ui.showFace() || !renderer.paint(null,size,ui)) return 420;
        foreach (x; [200,600,1000,1400])
        {
            foreach (y; [144,168,185]) if (!violet(x+10,y)) return 421;
            if (violet(x+24,168) || !violet(x+24,144) || violet(x+58,144)) return 422;
        }
        foreach (x; [174,226])
            if (!violet(x,139) || violet(x+400,139)) return 430;
        ui.showFigures(false);
        if (ui.showFace()) return 423;
        ui.showFigures(true);
        if (!ui.showFace()) return 424;
        ui.displayFace(false);
        ui.displayLandmarks(true);
        const initial = ui.landmarks;
        const layout = ui.landmarkLayout();
        const b = layout.tags[1];
        const press = Point(b.left+30,b.top+13);
        const shifted = Point(press.x,press.y+800*ui.view.scale()*0.06);
        bool orange(double x, double y)
        {
            const rgb = at(x,y);
            return (rgb >> 16) > ((rgb >> 8) & 255) && ((rgb >> 8) & 255) > (rgb & 255);
        }
        if (!renderer.paint(null,size,ui) || !orange(300,404) || !orange(1300,404) ||
            !ui.beginLandmark(press) || ui.movingLandmark != 1) return 225;
        ui.moveLandmark(shifted);
        if (ui.landmarks.percent != [18,44,51,75] || !renderer.paint(null,size,ui) ||
            !orange(300,452) || !orange(1300,452) || orange(300,404)) return 226;
        ui.moveLandmark(Point(press.x,5000));
        if (ui.landmarks.percent[1] != 50) return 227;
        const crowded = ui.landmarkLayout();
        foreach (i,tag; crowded.tags)
        {
            if (!crowded.shown[i] || ui.landmarkAt(Point(tag.left+5,tag.top+5)) != i ||
                (i && tag.top <= crowded.tags[i-1].bottom)) return 228;
        }
        ui.finishLandmark(true);
        if (ui.movingLandmark >= 0 || ui.landmarks != initial || !ui.beginLandmark(press)) return 229;
        ui.moveLandmark(shifted);
        ui.finishLandmark(false);
        if (ui.landmarks.percent[1] != 44 || ui.editor.revision() != rev || ui.editor.dirty()) return 230;
        ui.showFigures(false);
        if (ui.showLandmarks() || ui.landmarkAt(press) >= 0) return 231;
        ui.showFigures(true);
        if (!ui.showLandmarks()) return 232;
        ui.landmarks = initial;
        ui.displayLandmarks(false);
        ui.figures.subdivisions = false;
        if (!renderer.paint(null,size,ui) || !guide(688,400) || at(688,450) != 0xffffff) return 218;
        ui.figures.subdivisions = true;
        ui.view.zoomAt(ui.view.midpoint(),1.25*ui.view.pixelRatio);
        ui.view.pan(-7,13);
        const editing = ui.view;
        if (!renderer.paint(null,size,ui) || !guide(600,375) || !guide(688,400) ||
            at(600,500) != 0x673393) return 219;
        ui.displayFace(true);
        ui.togglePreview();
        ui.displayLandmarks(true);
        if (ui.showFace() || ui.showLandmarks() || ui.showFigureGuides() || !renderer.paint(null,size,ui) ||
            at(600,375) != 0xffffff) return 220;
        ui.togglePreview();
        ui.beginRegion();
        if (ui.showFace() || ui.showLandmarks() || ui.showFigureGuides() || !renderer.paint(null,size,ui) ||
            at(688,400) != 0xffffff) return 221;
        ui.endRegion();
        ui.showFigures(false);
        if (!renderer.paint(null,size,ui) || at(600,375) != 0xffffff || editing != ui.view) return 222;
        ui.showFigures(true);
        ui.displayLandmarks(false);
    }
    ui.displayLandmarks(true);
    if (!ui.dropper.prepare(&renderPixels,ui.editor.scene(),false) || ui.showFigureGuides() ||
        ui.showLandmarks() || ui.showFace()) return 223;
    ui.dropper.clear();
    if (!ui.showFigureGuides() || ui.editor.dirty() || ui.editor.revision() != rev ||
        !matchesDocument(data[0..saved.used],ui.editor.scene(),ui.editor.layers) ||
        !renderPng(after,ui.editor.scene(),frame) || before.bytes != after.bytes) return 224;
    ui.displayFace(false);
    ui.face = FaceGuides.init;
    return 0;
}

private int columnChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe;

    if (CoInitializeEx(null,2) < 0) return 234;
    scope(exit) CoUninitialize();
    ui.editor.load(null);
    const page = Page(1537,911);
    ui.editor.layers.page = page;
    ui.syncPage();
    ui.figures = FigureGuides(3);
    const revision = ui.editor.revision();
    foreach (uint dpi; [96u,144u,192u])
    foreach (uint width; [618u,960u,1264u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(width*dpi/96,688*dpi/96);
        ui.resize(size.w,size.h,dpi);
        ui.view.actualSize();
        ui.view.pan(-121,60);
        const edit = ui.view;
        ui.beginRegion();
        if (!reachable(Action.regionColumn) || !reachable(Action.regionBounds) ||
            !renderer.attachProbe(probe,size) || !renderer.paint(null,size,ui)) return 235;
        ui.activate(Action.region2x);
        if (!ui.frameColumn(page,1) || ui.framedColumn() != 1 || !ui.view.fitted ||
            ui.region.bounds != PageRegion(512,0,513,911) ||
            ui.region.bounds.pixels(page,ui.region.scale) != Page(1026,1822) ||
            !renderer.paint(null,size,ui)) return 236;
        if (ui.frameColumn(page,3) || ui.frameColumn(Page.init,1) || ui.framedColumn() != 1)
            return 237;
        ui.region.nudge(page,-1,0,false);
        if (ui.framedColumn() != -1 || !ui.frameColumn(page,2) ||
            ui.region.bounds != PageRegion(1025,0,512,911)) return 238;
        ui.endRegion();
        if (ui.view != edit || ui.editor.revision() != revision || ui.editor.dirty()) return 239;
    }
    ui.editor.layers.page = Page(2,30);
    ui.syncPage();
    ui.beginRegion();
    if (ui.enabled(Action.regionColumn) || ui.frameColumn(ui.view.page,0) || ui.region.ready()) return 240;
    ui.endRegion();
    return 0;
}

private int alignmentChecks()
{
    import studio.transform : FigureTarget;
    import studio.curves : Stroke, Gradient, FillKind;
    static __gshared Stroke[3] items;
    foreach (i, ref s; items)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
    }
    items[0].loop.box(Point(100,100),Point(200,200),false);
    items[0].gradient = Gradient(FillKind.linear,0x184b92,Point(140,120),Point(160,170));
    items[1].span(Point(300,120),Point(500,300));
    items[2].span(Point(1300,100),Point(1550,300));
    auto e = &ui.editor;
    e.load(items[]);
    ui.view.page = Page.init;
    ui.figures = FigureGuides(4);
    ui.landmarks = Landmarks.init;
    ui.landmarks.place(1,50);
    ui.displayLandmarks(false);
    ui.showFigures(false);
    import studio.transform : ObjectAlignment;
    if (ui.alignToPrimary(ObjectAlignment.center) || !e.toggleMember(0) || !e.toggleMember(1) ||
        e.selected != 1 || !ui.alignToPrimary(ObjectAlignment.center) ||
        e.strokes[0].gradient.start != Point(390,180) || e.strokes[1] != items[1] ||
        e.strokes[2] != items[2] || e.selectionCount() != 2 || ui.showFigureGuides()) return 460;
    e.undo();
    if (e.strokes[0..3] != items[] || e.dirty() || e.canUndo()) return 461;
    import studio.transform : SizeMatch;
    if (!ui.matchSize(SizeMatch.both) || e.strokes[0].gradient.start != Point(130,96) ||
        e.strokes[0].gradient.end != Point(170,186) || e.strokes[1] != items[1] ||
        e.strokes[2] != items[2] || e.selected != 1 || e.selectionCount() != 2) return 466;
    e.undo();
    if (e.strokes[0..3] != items[] || e.dirty() || e.canUndo()) return 467;
    import studio.transform : ObjectSpacing;
    if (ui.distribute(ObjectSpacing.horizontal) || !e.toggleMember(2) ||
        !ui.distribute(ObjectSpacing.horizontal) || e.strokes[0] != items[0] ||
        e.strokes[1].a != Point(687.5,120) || e.strokes[2] != items[2] || e.selected != 2) return 462;
    e.undo();
    if (e.strokes[0..3] != items[] || e.dirty() || e.canUndo()) return 463;
    if (!ui.distribute(ObjectSpacing.horizontalGaps) || e.strokes[1].a != Point(650,120) ||
        e.strokes[0] != items[0] || e.strokes[2] != items[2] || e.selected != 2) return 464;
    e.undo();
    if (e.strokes[0..3] != items[] || e.dirty() || e.canUndo()) return 465;
    e.load(items[]);
    if (ui.canAlign() || !e.toggleMember(0) || !e.toggleMember(1) ||
        !ui.alignToGuide(FigureTarget.side) || !ui.showFigureGuides() || ui.showLandmarks()) return 260;
    if (e.selectionBounds().center() != Point(600,200) || e.strokes[0].gradient.start != Point(440,120) ||
        e.strokes[1].a != Point(600,120) || e.strokes[2] != items[2] || e.selectionCount() != 2) return 261;
    const rev = e.revision();
    if (!ui.alignToGuide(FigureTarget.side) || e.revision() != rev) return 262;
    e.undo();
    if (e.dirty() || e.canUndo() || e.strokes[0..3] != items[] || !e.multiple()) return 263;
    e.redo();
    if (!ui.alignToGuide(FigureTarget.waist) || !ui.showLandmarks() ||
        e.strokes[0].gradient.end != Point(460,470) || e.strokes[1].b != Point(800,600)) return 264;
    e.undo();
    e.undo();
    import studio.curves : length, minus;
    ui.face = FaceGuides([60,68,85]);
    ui.displayFace(false);
    ui.showFigures(false);
    if (!ui.alignToGuide(FigureTarget.eyes) || !ui.showFace() ||
        length(minus(e.selectionBounds().center(),Point(300,130.4))) > 1e-8 || e.strokes[2] != items[2] ||
        length(minus(e.strokes[0].gradient.start,Point(140,50.4))) > 1e-8) return 427;
    const faceRevision = e.revision();
    if (!ui.alignToGuide(FigureTarget.eyes) || e.revision() != faceRevision) return 428;
    e.undo();
    if (e.dirty() || e.canUndo() || e.strokes[0..3] != items[] || !e.multiple()) return 429;
    ui.face.spacing = 75;
    foreach (right; [false,true])
    {
        const target = right ? FigureTarget.rightEye : FigureTarget.leftEye;
        if (!e.selectId(1) || !ui.alignToGuide(target) || !ui.showFace() ||
            length(minus(e.selectionBounds().center(),Point(ui.face.eyeX(ui.view.page,ui.figures,right),150))) > 1e-8 ||
            e.strokes[1] != items[1]) return 431;
        e.undo();
        if (e.dirty() || e.canUndo() || e.strokes[0..3] != items[]) return 432;
    }
    if (!e.toggleMember(1)) return 433;
    ui.displayFace(false);
    ui.face = FaceGuides.init;
    if (!e.toggleMember(2) || ui.alignToGuide(FigureTarget.front) || e.strokes[0..3] != items[] ||
        e.dirty() || e.canUndo()) return 265;
    e.strokes[0].locked = true;
    if (ui.alignToGuide(FigureTarget.top) || e.dirty()) return 266;
    e.load(items[]);
    if (!e.selectId(2) || !ui.alignToGuide(FigureTarget.ground) ||
        e.strokes[1].b != Point(500,940) || e.strokes[0] != items[0]) return 267;
    e.undo();
    ui.beginRegion();
    if (ui.alignToGuide(FigureTarget.top) || ui.copyToView(2) || e.dirty()) return 268;
    ui.endRegion();
    if (ui.copySource() >= 0 || ui.copyToView(1) || e.count != 3 || e.canUndo()) return 269;
    LayerStack odd;
    odd.page = Page(1601,997);
    e.load(items[],odd);
    ui.view.page = odd.page;
    ui.figures = FigureGuides.init;
    ui.showFigures(false);
    if (!e.selectAll() || ui.copyToView(2) || e.dirty() || !e.selectId(1) || ui.copySource() != 0 ||
        !ui.copyToView(2) || !ui.figuresVisible || e.count != 4 || e.selected != 1) return 270;
    const gx = e.strokes[1].gradient.start;
    if (gx.x != 140+3202.0/3 || gx.y != 120 || e.strokes[0] != items[0] ||
        ui.copySource() != 2 || ui.copyToView(2)) return 271;
    e.undo();
    ui.figures.columns = 1;
    if (ui.copySource() >= 0 || ui.copyToView(1) || e.count != 3 || e.canUndo() || e.dirty()) return 272;
    return 0;
}

private int matchedViewChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe, renderPng;
    import studio.preview : RasterFrame;
    import studio.platform.files : Block;
    if (CoInitializeEx(null,2) < 0) return 241;
    scope(exit) CoUninitialize();
    ui.editor.load(null);
    ui.syncPage();
    ui.editor.use(Tool.edit);
    ui.figures = FigureGuides(4,16,10,false);
    ui.displayLandmarks(false);
    ui.showFigures(false);
    const revision = ui.editor.revision();
    RasterFrame frame;
    Block before, after;
    scope(exit) { before.free(); after.free(); }
    if (!frame.fitPage(ui.view.page,Page(160,100),ResizeAnchor.center) ||
        !renderPng(before,ui.editor.scene(),frame)) return 242;
    foreach (uint dpi; [96u,144u,192u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(960*dpi/96,688*dpi/96);
        ui.resize(size.w,size.h,dpi);
        ui.view.fit();
        ui.inside = true;
        ui.pointer = ui.view.screen(Point(123,365));
        uint at(double x)
        {
            const p = ui.view.screen(Point(x,365));
            return probe.rgb(cast(uint)(p.x*dpi/96),cast(uint)(p.y*dpi/96));
        }
        if (!renderer.attachProbe(probe,size) || !renderer.paint(null,size,ui) ||
            ui.matching() || at(523) != 0xffffff) return 243;
        ui.toggleMatches();
        if (!ui.showMatches() || !renderer.paint(null,size,ui) || at(123) != 0xffffff ||
            at(523) >= 0xb00000 || at(923) >= 0xb00000 || at(1323) >= 0xb00000) return 244;
        ui.inside = false;
        if (ui.showMatches() || !renderer.paint(null,size,ui) || at(923) != 0xffffff) return 245;
        ui.inside = true;
        ui.view.zoomAt(ui.view.midpoint(),2*ui.view.pixelRatio);
        ui.view.center = Point(123,365);
        const start = ui.view;
        ui.visitColumn(-1,true);
        if (ui.view.center != Point(1323,365) || ui.view.zoom != start.zoom) return 246;
        ui.visitColumn(-1);
        if (ui.view != start) return 247;
        ui.visitColumn(1);
        if (ui.view.center != Point(600,365) || ui.view.zoom != start.zoom) return 248;
        const second = ui.view;
        ui.visitColumn(4);
        ui.togglePreview();
        ui.visitColumn(2);
        if (ui.showMatches()) return 249;
        ui.togglePreview();
        ui.beginRegion();
        if (ui.showMatches()) return 250;
        ui.endRegion();
        if (ui.view != second) return 251;
        ui.showFigures(false);
        if (ui.matching()) return 252;
        ui.showFigures(true);
        ui.toggleMatches();
    }
    if (ui.editor.dirty() || ui.editor.revision() != revision || ui.editor.count ||
        ui.editor.canUndo() || !renderPng(after,ui.editor.scene(),frame) || before.bytes != after.bytes) return 253;
    return 0;
}

private int comparisonChecks()
{
    import studio.document : Document;
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe, renderPng;
    import studio.curves : Stroke;
    import studio.preview : RasterFrame;
    import studio.platform.files : Block;
    if (CoInitializeEx(null,2) < 0) return 300;
    scope(exit) CoUninitialize();
    static __gshared Stroke[2] items;
    foreach (i, ref s; items)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.style.width = 44;
        s.span(Point(140+400*i,500),Point(260+400*i,500));
    }
    items[0].style.paint.stroke = 0xc36a27;
    ui.figures = FigureGuides(4);
    ui.showFigures(false);
    ui.showList(false);
    ui.inside = false;
    ui.transparency = false;
    foreach (uint dpi; [96u,144u,192u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(960*dpi/96,688*dpi/96);
        items[1].style.paint.stroke = 0x1268a0;
        ui.editor.load(items[]);
        ui.syncPage();
        ui.resize(size.w,size.h,dpi);
        ui.view.fit();
        const rev = ui.editor.revision();
        RasterFrame frame;
        Block before, after;
        scope(exit) { before.free(); after.free(); }
        if (!frame.fitPage(ui.view.page,Page(160,100),ResizeAnchor.center) ||
            !renderPng(before,ui.editor.scene(),frame)) return 301;
        ui.toggleReference();
        if (!ui.showReference() || ui.view.width != 480 || ui.view.center != Point(200,500) ||
            ui.referenceView().center != Point(600,500) || ui.referenceColumn() != 1) return 302;
        uint sample(bool right)
        {
            auto p = ui.view.screen(Point(200,500));
            if (right) p.x += ui.view.width;
            return probe.rgb(cast(uint)(p.x*dpi/96),cast(uint)(p.y*dpi/96));
        }
        if (!renderer.attachProbe(probe,size) || !renderer.paint(null,size,ui) ||
            sample(false) != 0xc36a27 || sample(true) != 0x1268a0) return 303;
        const beforeFace = ui.view;
        ui.face = FaceGuides([42,61,83]);
        ui.displayFace(true);
        ui.view.center.y = ui.figures.level(ui.view.page,1);
        ui.view.zoom = 1.8*ui.view.pixelRatio;
        if (!renderer.paint(null,size,ui)) return 425;
        foreach (i; 0 .. FaceGuides.count)
        foreach (pane; 0 .. 2)
        {
            auto p = ui.view.screen(Point(210,ui.face.level(ui.view.page,ui.figures,i)));
            p.x += pane*ui.view.width;
            const faceColor = probe.rgb(cast(uint)(p.x*dpi/96),cast(uint)(p.y*dpi/96));
            if ((faceColor & 255) <= (faceColor >> 16) ||
                (faceColor >> 16) <= ((faceColor >> 8) & 255)) return 426;
        }
        ui.view = beforeFace;
        ui.displayFace(false);
        ui.showFigures(false);
        ui.face = FaceGuides.init;
        import studio.selection : Tone, HueShift, Saturation;
        if (!ui.editor.selectId(2) || !ui.editor.beginPaintPreview() ||
            !ui.editor.previewSaturation(Saturation(-100,true,false)) || !renderer.paint(null,size,ui) ||
            sample(false) != 0xc36a27 || sample(true) != 0x595959 ||
            ui.editor.finishPaintPreview(false) || !renderer.paint(null,size,ui) ||
            sample(true) != 0x1268a0 || ui.editor.revision() != rev) return 459;
        if (!ui.editor.beginPaintPreview() ||
            !ui.editor.previewHue(HueShift(120,true,false)) || !renderer.paint(null,size,ui) ||
            sample(false) != 0xc36a27 || sample(true) != 0xa01268 ||
            ui.editor.finishPaintPreview(false) || !renderer.paint(null,size,ui) ||
            sample(true) != 0x1268a0 || ui.editor.revision() != rev) return 458;
        if (!ui.editor.beginPaintPreview() ||
            !ui.editor.previewTone(Tone(-50,true,false)) || !renderer.paint(null,size,ui) ||
            sample(false) != 0xc36a27 || sample(true) != 0x093450 ||
            ui.editor.finishPaintPreview(false) || !renderer.paint(null,size,ui) ||
            sample(true) != 0x1268a0 || ui.editor.revision() != rev) return 354;
        import studio.selection : ColorReplacement;
        import studio.palette : Channel;
        if (!ui.editor.beginPaintPreview() ||
            ui.editor.previewReplacement(ColorReplacement(Channel.stroke,0x1268a0,0xc41d97)) != 1 ||
            !renderer.paint(null,size,ui) || sample(false) != 0xc36a27 || sample(true) != 0xc41d97 ||
            ui.editor.finishPaintPreview(false) || !renderer.paint(null,size,ui) ||
            sample(true) != 0x1268a0 || ui.editor.revision() != rev) return 360;
        ui.editor.selected = -1;
        ui.view.zoomAt(ui.view.midpoint(),2*ui.view.pixelRatio);
        ui.view.pan(-32,14);
        const other = ui.referenceView();
        if (other.zoom != ui.view.zoom || other.center != Point(616,493) ||
            !renderer.paint(null,size,ui) || sample(true) != 0x1268a0) return 304;
        const fixed = ui.view;
        ui.toggleReference(true);
        if (!ui.compareValues || !ui.showReference() || ui.view != fixed ||
            ui.referenceView().center != fixed.center || ui.referenceView().zoom != fixed.zoom ||
            !reachable(Action.reference) || ui.chooseReference(1) ||
            !renderer.paint(null,size,ui) || sample(false) != 0xc36a27 || sample(true) != 0x787878) return 344;
        ui.toggleGrayscale();
        if (!renderer.paint(null,size,ui) || sample(false) != 0x787878 || sample(true) != 0xc36a27) return 345;
        ui.toggleGrayscale();
        ui.toggleReference();
        if (ui.compareValues || ui.view != fixed) return 346;
        if (!reachable(Action.reference) || !ui.chooseReference(2) || ui.referenceColumn() != 2 ||
            ui.referenceView().center != Point(1016,493) || ui.view != fixed ||
            !renderer.paint(null,size,ui) || sample(true) != 0xffffff) return 314;
        if (ui.chooseReference(-2) || ui.chooseReference(0) || ui.chooseReference(4) ||
            ui.pinnedReference != 2 || ui.view != fixed) return 315;
        ui.visitColumn(1);
        if (ui.referenceColumn() != 2 || ui.referenceView().center != Point(1000,493)) return 316;
        ui.visitColumn(2);
        if (ui.referenceColumn() != 3 || ui.pinnedReference != 2) return 317;
        ui.visitColumn(0);
        if (ui.referenceColumn() != 2 || !ui.chooseReference(-1) || ui.referenceColumn() != 1 ||
            !renderer.paint(null,size,ui) || sample(true) != 0x1268a0) return 318;
        if (!ui.chooseReference(3)) return 319;
        ui.figures.columns = 3;
        ui.syncReference();
        if (ui.pinnedReference != -1 || !ui.showReference()) return 320;
        ui.figures.columns = 4;
        ui.syncReference();
        ui.visitColumn(3);
        if (ui.referenceColumn() || ui.referenceView().center.x != 200) return 305;
        ui.visitColumn(0);
        ui.showList(true);
        const refPoint = Point(470,350);
        if (ui.view.width != 312 || ui.panelLeft() != 624 || ui.view.contains(refPoint) ||
            ui.inList(refPoint) || ui.rowAt(refPoint) != -1 || ui.hit(refPoint) != Action.none ||
            !ui.inList(Point(710,350)) || !reachable(Action.objectTab)) return 306;
        ui.resize(720*dpi/96,size.h,dpi);
        if (ui.showReference() || ui.view.width != 384 || ui.chooseReference(2)) return 307;
        ui.resize(size.w,size.h,dpi);
        ui.showList(false);
        const editing = ui.view;
        ui.togglePreview();
        if (ui.showReference() || ui.view.width != 960 || ui.chooseReference(1)) return 308;
        ui.togglePreview();
        ui.beginRegion();
        if (ui.showReference() || ui.view.width != 960 || ui.chooseReference(2)) return 309;
        ui.endRegion();
        if (!ui.showReference() || ui.view != editing || ui.editor.revision() != rev ||
            ui.editor.dirty() || ui.editor.canUndo() || !renderPng(after,ui.editor.scene(),frame) ||
            before.bytes != after.bytes) return 310;
        // A Live replacement invalidates the displayed scene, including blends.
        items[1].style.paint.stroke = 0x087d82;
        ui.editor.accept(items[]);
        if (!renderer.paint(null,size,ui) || sample(true) != 0x087d82) return 311;
        auto layers = ui.editor.layers;
        layers.rows[0].blend = Blend.multiply;
        foreach (ref s; items) s.layerBlend = Blend.multiply;
        ui.editor.accept(items[],false,&layers);
        if (!renderer.paint(null,size,ui) || sample(false) != 0xc36a27 ||
            sample(true) != 0x087d82) return 312;
        ui.toggleGrayscale();
        if (!renderer.paint(null,size,ui) || sample(false) != 0x787878 || sample(true) != 0x646464) return 342;
        ui.toggleGrayscale();
        if (!renderer.paint(null,size,ui) || sample(true) != 0x087d82) return 343;
        foreach (ref s; items) s.layerBlend = Blend.normal;
        if (!ui.chooseReference(2)) return 321;
        ui.toggleReference();
        if (ui.comparing || ui.pinnedReference != -1 || ui.chooseReference(1)) return 322;
        ui.toggleReference();
        if (!ui.chooseReference(3)) return 323;
        ui.resetDrawingView();
        if (ui.pinnedReference != -1) return 324;
        ui.figures.columns = 1;
        ui.syncReference();
        ui.toggleReference();
        if (ui.comparing || ui.view.width != 960) return 313;
        // A single column can still compare the entire scene, even after a Live update.
        ui.view.fit();
        ui.toggleReference(true);
        ui.syncReference();
        if (!ui.showReference() || ui.view.center != Sheet.middle ||
            ui.referenceView().center != Sheet.middle || !ui.view.fitted) return 347;
        ui.view.zoomAt(ui.view.midpoint(),ui.view.pixelRatio);
        ui.view.pan(600,-20);
        items[0].style.paint.stroke = 0x1268a0;
        layers.rows[0].blend = Blend.normal;
        ui.editor.accept(items[],false,&layers);
        if (!renderer.paint(null,size,ui) || sample(false) != 0x1268a0 ||
            sample(true) != 0x5a5a5a || ui.referenceView().center != ui.view.center ||
            ui.referenceView().zoom != ui.view.zoom) return 348;
        const split = ui.view;
        ui.togglePreview();
        if (ui.showReference()) return 349;
        ui.togglePreview();
        if (!ui.showReference() || ui.view != split) return 350;
        ui.toggleReference(true);
        if (ui.comparing || ui.compareValues || ui.view.width != 960) return 351;
        // A saved comparison is independent of edits even when IDs match.
        static __gshared Document saved;
        saved.count = 1;
        saved.layers = layers;
        saved.items[0] = items[0];
        saved.items[0].style.paint.stroke = 0xc36a27;
        const snapshot = saved.items[0];
        const drawingRev = ui.editor.revision();
        Block initial, current;
        scope(exit) { initial.free(); current.free(); }
        if (!renderPng(initial,ui.editor.scene(),frame) ||
            !ui.compareDrawing(&saved,"Earlier.genart"w) || !ui.showReference() ||
            ui.compareValues || ui.chooseReference(-1) || ui.referenceView().center != ui.view.center ||
            ui.referenceView().zoom != ui.view.zoom || ui.view.contains(Point(700,300)) ||
            !renderer.paint(null,size,ui) || sample(false) != 0x1268a0 || sample(true) != 0xc36a27 ||
            !renderPng(current,ui.editor.scene(),frame) || current.bytes != initial.bytes ||
            ui.editor.revision() != drawingRev) return 363;
        if (!reachable(Action.reference) || ui.enabled(Action.applyExpression) ||
            ui.hit(Point(ui.referenceBar().left+16,ui.referenceBar().top+16)) != Action.none) return 451;
        ui.view.pan(-16,14);
        ui.view.zoomAt(ui.view.midpoint(),2*ui.view.pixelRatio);
        if (ui.referenceView().center != ui.view.center || ui.referenceView().zoom != ui.view.zoom ||
            !renderer.paint(null,size,ui) || sample(true) != 0xc36a27) return 364;
        items[0].style.paint.stroke = 0x087d82;
        ui.editor.accept(items[],false,&layers);
        if (!renderer.paint(null,size,ui) || sample(false) != 0x087d82 || sample(true) != 0xc36a27 ||
            saved.items[0] != snapshot || ui.editor.count != 2 || !ui.editor.canUndo()) return 365;
        ui.toggleGrayscale();
        if (!renderer.paint(null,size,ui) || sample(false) != 0x646464 || sample(true) != 0x787878) return 366;
        ui.toggleGrayscale();
        ui.togglePreview();
        if (ui.showReference()) return 367;
        ui.togglePreview();
        if (!ui.showReference() || ui.savedReference !is &saved) return 368;
        ui.closeDrawingReference();
        if (ui.comparing || ui.savedReference || ui.view.width != 960 || saved.items[0] != snapshot) return 369;
        ui.editor.undo();
        if (ui.editor.strokes[0].style.paint.stroke != 0x1268a0 || !ui.editor.canRedo()) return 370;
        saved.layers.page = Page(800,800);
        if (!ui.compareDrawing(&saved,"Square.genart"w) || ui.referenceView().page != Page(800,800) ||
            ui.view.page != Page.init || ui.referenceView().center != ui.view.center) return 371;
        ui.toggleReference(true);
        if (ui.savedReference || !ui.compareValues || !ui.showReference()) return 372;
        if (!ui.compareDrawing(&saved,"Square.genart"w)) return 373;
        ui.resetDrawingView();
        if (ui.savedReference || ui.comparing || ui.view.width != 960) return 374;
        // Same geometry in two base layers. Preview changes only the right pane.
        import studio.layers : Layer, layerName;
        LayerStack options;
        options.count = 2;
        auto pair = items;
        foreach (i; 0 .. 2)
        {
            options.rows[i] = Layer(cast(uint)i+1,layerName(i ? "Violet"w : "Blue"w));
            options.rows[i].folder = layerName("Iris"w);
            options.rows[i].hidden = i == 1;
            pair[i] = items[0];
            pair[i].id = cast(uint)i+1;
            pair[i].style.paint.stroke = i ? 0x8054bb : 0x1268a0;
            options.bind(i,pair[i]);
        }
        ui.editor.load(pair[],options);
        const uint[1] pick = [2];
        const start = ui.editor.revision();
        if (saved.previewVariants(ui.editor.scene(),ui.editor.layers,pick[]) != Placement.ready ||
            !ui.compareDrawing(&saved,"Violet.gaslook"w,true) || !ui.expressionReference) return 427;
        ui.view.center = Point(200,500);
        if (!renderer.paint(null,size,ui) || sample(false) != 0x1268a0 || sample(true) != 0x8054bb ||
            ui.editor.revision() != start || ui.editor.dirty() || ui.editor.canUndo()) return 428;
        ui.stepChange(false);
        ui.restoreSelectedPaths();
        if (ui.editor.dirty() || ui.editor.scene() != pair[] ||
            ui.report != "Use Apply compared expression for layer choices"w) return 429;
        ui.toggleReference(true);
        if (ui.expressionReference || ui.savedReference || !ui.compareValues) return 430;
        ui.toggleReference(true);
        if (!ui.compareDrawing(&saved,"Violet.gaslook"w,true)) return 431;
        ui.resetDrawingView();
        if (ui.expressionReference || ui.savedReference || ui.comparing) return 432;
        if (!ui.canShowExpression() || !ui.compareDrawing(&saved,"Live proposal"w,true) ||
            ui.canShowExpression() || !ui.expressionReference || !ui.showReference()) return 433;
        ui.view.center = Point(200,500);
        if (!renderer.paint(null,size,ui) || sample(false) != 0x1268a0 || sample(true) != 0x8054bb ||
            ui.editor.revision() != start || ui.editor.dirty() || ui.editor.canUndo()) return 434;
        if (!reachable(Action.applyExpression) || !reachable(Action.reference)) return 452;
        ui.resize(500*dpi/96,size.h,dpi);
        const accept = ui.button(Action.applyExpression);
        const dismiss = ui.button(Action.reference);
        const bar = ui.referenceBar();
        const yBar = bar.top+16;
        if (!reachable(Action.applyExpression) || !reachable(Action.reference) ||
            bar.left < ui.view.width+8 || accept.left-bar.left < 100 || dismiss.left-accept.right < 6 ||
            dismiss.right > ui.panelLeft()-8 || ui.hit(Point(accept.right+2,yBar)) != Action.none ||
            ui.hit(Point(accept.left-12,yBar)) != Action.none ||
            ui.view.contains(Point(accept.left+3,yBar))) return 453;
        ui.focus = Action.applyExpression;
        const small = Pixels(500*dpi/96,size.h);
        CanvasProbe narrow;
        scope(exit) { renderer.discard(); narrow.close(); }
        if (renderer.paint(null,small,ui) || !renderer.attachProbe(narrow,small) ||
            !renderer.paint(null,small,ui) ||
            narrow.rgb(cast(uint)((accept.left+6)*dpi/96),cast(uint)((accept.top+6)*dpi/96)) != 0x275f57 ||
            narrow.rgb(cast(uint)((dismiss.left+6)*dpi/96),cast(uint)((dismiss.top+6)*dpi/96)) != 0x333640)
            return 454;
        ui.focus = Action.none;
        ui.resize(498*dpi/96,size.h,dpi);
        if (ui.enabled(Action.applyExpression) || ui.enabled(Action.reference) ||
            ui.hit(Point(accept.left+3,yBar)) != Action.none) return 455;
        ui.resize(size.w,size.h,dpi);
        if (!reachable(Action.applyExpression) || !reachable(Action.reference) ||
            ui.editor.revision() != start || ui.editor.canUndo()) return 456;
        ui.closeDrawingReference();
        ui.toggleReference(true);
        if (ui.canShowExpression()) return 435;
        ui.toggleReference(true);
        const priorWidth = ui.windowWidth;
        ui.windowWidth = 490;
        if (ui.canShowExpression()) return 436;
        ui.windowWidth = priorWidth;
        if (!ui.canShowExpression()) return 437;
        if (ui.enabled(Action.applyExpression) || ui.enabled(Action.reference)) return 457;
        const prior = ui.view;
        if (!ui.compareCorrection(&saved,77,PageRegion(140,450,120,100)) || ui.correctionId != 77 ||
            ui.expressionReference || !reachable(Action.applyExpression) || !reachable(Action.reference) ||
            ui.referenceView().zoom != ui.view.zoom || ui.referenceView().center != ui.view.center ||
            ui.editor.revision() != start || ui.editor.canUndo()) return 458;
        ui.restoreSelectedPaths();
        if (ui.report != "Apply or discard the complete proposal"w || ui.editor.scene() != pair[]) return 459;
        ui.resize(500*dpi/96,size.h,dpi);
        const applyBox = ui.button(Action.applyExpression), discardBox = ui.button(Action.reference);
        if (!reachable(Action.applyExpression) || !reachable(Action.reference) ||
            !renderer.paint(null,small,ui) ||
            narrow.rgb(cast(uint)((applyBox.left+6)*dpi/96),cast(uint)((applyBox.top+6)*dpi/96)) != 0x275f57 ||
            narrow.rgb(cast(uint)((discardBox.left+6)*dpi/96),cast(uint)((discardBox.top+6)*dpi/96)) != 0x333640)
            return 460;
        ui.resize(size.w,size.h,dpi);
        ui.closeDrawingReference();
        if (ui.correctionId || ui.view != prior || ui.savedReference || ui.editor.dirty()) return 461;
        items[0].style.paint.stroke = 0xc36a27;
        ui.figures.columns = 4;
    }
    return 0;
}

private int reviewChecks()
{
    import studio.document : Document;
    import studio.curves : Stroke;
    static __gshared Document saved;
    static __gshared Stroke[3] current;
    saved.count = 3;
    foreach (i, ref s; saved.items[0..3])
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.span(Point(100+i*400,350),Point(200+i*400,350));
        current[i] = s;
    }
    current[0].span(Point(150,250),Point(250,250));
    current[0].locked = true;
    current[2].id = 4;
    current[2].hidden = true;
    ui.editor.load(current[]);
    ui.syncPage();
    ui.resize(1100,800,96);
    if (!ui.editor.selectId(2) || !ui.compareDrawing(&saved,"Reference.genart"w)) return 375;
    const rev = ui.editor.revision();
    ui.stepChange(false);
    if (ui.view.center != Point(175,300) || ui.referenceView().center != ui.view.center ||
        ui.report != "1 / 3   Changed #1"w) return 376;
    const first = ui.view;
    ui.stepChange(false);
    if (ui.report != "2 / 3   Added #4   Hidden"w || ui.view != first) return 377;
    ui.stepChange(false);
    if (ui.report != "3 / 3   Removed #3"w || ui.view.center != Point(950,350)) return 378;
    ui.stepChange(false);
    if (ui.view != first) return 379;
    ui.stepChange(true);
    if (ui.view.center != Point(950,350) || ui.editor.revision() != rev || ui.editor.canUndo() ||
        ui.editor.dirty() || ui.editor.selected != 1 || ui.editor.scene() != current[] ||
        !ui.editor.strokes[0].locked || !ui.editor.strokes[2].hidden) return 380;
    ui.editor.accept(saved.content());
    ui.stepChange(false);
    if (ui.report != "No object changes"w || !ui.editor.canUndo()) return 381;
    ui.editor.undo();
    ui.stepChange(true);
    if (ui.report != "3 / 3   Removed #3"w || !ui.editor.canRedo()) return 382;
    ui.selectReviewed();
    if (ui.editor.selected != 1 || ui.report != "Removed in the working drawing"w) return 383;
    ui.stepChange(false);
    ui.selectReviewed();
    if (ui.editor.selected != 1 || ui.report != "This object is protected"w) return 384;
    current[0].locked = false;
    ui.editor.load(current[]);
    ui.selectReviewed();
    if (ui.editor.selected != 0 || ui.editor.multiple() || ui.editor.dirty()) return 385;
    ui.restoreSelectedPaths();
    if (ui.editor.strokes[0] != saved.items[0] || !ui.editor.dirty() ||
        ui.editor.strokes[1] != current[1] || ui.editor.strokes[2] != current[2]) return 386;
    ui.editor.undo();
    if (ui.editor.scene() != current[] || ui.editor.dirty()) return 387;
    ui.closeDrawingReference();
    return 0;
}

private int grayscaleChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe, renderPng;
    import studio.curves : Stroke;
    import studio.preview : RasterFrame;
    import studio.platform.files : Block;
    import studio.document : Writer, serialize, matchesDocument;
    if (CoInitializeEx(null,2) < 0) return 330;
    scope(exit) CoUninitialize();
    static __gshared Stroke[3] items;
    foreach (i, ref s; items)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.style.width = 80;
    }
    items[0].span(Point(400,500),Point(1200,500));
    items[0].style.paint.stroke = 0xff0000;
    items[1].span(Point(400,800),Point(1200,800));
    items[1].style.paint.stroke = 0x0000ff;
    items[1].style.paint.strokeOpacity = 50;
    items[2].span(Point(600,500),Point(1000,500));
    items[2].style.paint.stroke = 0x00ff00;
    items[2].layer = 2;
    LayerStack layers;
    layers.count = 2;
    layers.rows[1].id = 2;
    import studio.layers : layerName;
    layers.rows[1].name = layerName("Overlay"w);
    const size = Pixels(960,688);
    CanvasProbe probe;
    scope(exit) { renderer.discard(); probe.close(); }
    ui.resize(size.w,size.h,96);
    ui.view.fit();
    ui.showFigures(false);
    ui.showList(false);
    if (!renderer.attachProbe(probe,size) || ui.grayscale) return 331;
    uint sample(double x, double y)
    {
        const p = ui.view.screen(Point(x,y));
        return probe.rgb(cast(uint)p.x,cast(uint)p.y);
    }
    foreach (mode; [Blend.multiply,Blend.screen])
    {
        items[2].layerBlend = layers.rows[1].blend = mode;
        ui.editor.load(items[],layers);
        const revision = ui.editor.revision();
        const view = ui.view;
        const color = mode == Blend.multiply ? 0u : 0xffff00u;
        const gray = mode == Blend.multiply ? 0u : 0xedededu;
        RasterFrame frame;
        Block before, after;
        scope(exit) { before.free(); after.free(); }
        char[8192] data;
        auto saved = Writer(data);
        if (!serialize(saved,ui.editor.scene(),ui.editor.layers) ||
            !frame.fitPage(ui.view.page,Page(160,100),ResizeAnchor.center) ||
            !renderPng(before,ui.editor.scene(),frame)) return 332;
        if (!renderer.paint(null,size,ui) || sample(800,500) != color ||
            sample(500,500) != 0xff0000) return 333;
        ui.toggleReference(true);
        const mid = ui.view.midpoint();
        if (!renderer.paint(null,size,ui) || sample(800,500) != color ||
            probe.rgb(cast(uint)(mid.x+ui.view.width),cast(uint)mid.y) != gray) return 352;
        ui.toggleGrayscale();
        if (!renderer.paint(null,size,ui) || sample(800,500) != gray ||
            probe.rgb(cast(uint)(mid.x+ui.view.width),cast(uint)mid.y) != color) return 353;
        ui.toggleReference(true);
        if (!renderer.paint(null,size,ui) || sample(800,500) != gray ||
            sample(500,500) != 0x363636 || sample(800,200) != 0xffffff) return 334;
        const soft = sample(800,800);
        if (soft != 0x888888 && soft != 0x898989) return 335;
        ui.togglePreview();
        if (!renderer.paint(null,size,ui) || sample(800,500) != gray) return 336;
        ui.togglePreview();
        Pixel p;
        if (!ui.dropper.prepare(&renderPixels,ui.editor.scene(),false) ||
            !ui.dropper.read(Point(500,500),p) || p != Pixel(0xff0000,255)) return 337;
        ui.dropper.clear();
        if (!renderPng(after,ui.editor.scene(),frame) || before.bytes != after.bytes ||
            !matchesDocument(data[0..saved.used],ui.editor.scene(),ui.editor.layers) ||
            ui.editor.dirty() || ui.editor.revision() != revision || ui.editor.canUndo() ||
            ui.view != view) return 338;
        ui.toggleGrayscale();
        if (!renderer.paint(null,size,ui) || sample(800,500) != color ||
            sample(500,500) != 0xff0000) return 339;
    }
    return 0;
}

private int selectPaintChecks()
{
    import studio.curves : Stroke, Gradient, FillKind, ColorStop;
    import studio.palette : Channel;
    static __gshared Stroke[4] set;
    foreach (i, ref s; set)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.style.paint.fill = 0x113355;
        if (i < 3) s.loop.box(Point(20,40),Point(100,120),false);
        else s.span(Point(30,60),Point(360,300));
    }
    set[0].style.paint.fill = 0x441100;
    set[0].gradient = Gradient(FillKind.linear,0x112233,Point(25,60),Point(90,120));
    set[0].gradient.interior = 1;
    set[0].gradient.middle[0] = ColorStop(40,0x113355,25);
    set[2].style.paint.solid = false;
    ui.editor.load(set[]);
    if (!ui.editor.selectId(1)) return 355;
    ui.editor.toggleGradient();
    ui.editor.selectStop(1);
    ui.syncChannel();
    const rev = ui.editor.revision();
    ui.selectMatchingColor();
    if (ui.editor.selectionCount() != 2 || !ui.editor.selectedAt(1) || ui.editor.selected != 0 ||
        ui.editor.editingGradient() || ui.channel != Channel.fill || ui.report != "Fill #113355   × 2"w) return 356;
    if (ui.replacementSource() != 0x113355) return 361;
    ui.channel = Channel.stroke;
    if (ui.replacementSource() != set[0].style.paint.stroke) return 362;
    ui.channel = Channel.fill;
    if (!ui.editor.selectId(3) || ui.replacementSource() != ui.currentColor()) return 357;
    ui.channel = Channel.fill;
    ui.selectMatchingColor();
    if (ui.editor.selected != 2 || ui.editor.multiple()) return 358;
    ui.channel = Channel.stroke;
    ui.selectMatchingColor();
    if (ui.editor.selectionCount() != 4 || ui.editor.selected != 2 ||
        ui.editor.revision() != rev || ui.editor.dirty() || ui.editor.canUndo() || ui.editor.scene() != set[])
        return 359;
    return 0;
}

private int viewportChecks(ref Workspace scene, Stroke[] pieces, ref CanvasProbe probe, Pixels size)
{
    import studio.curves : Stroke, Gradient, FillKind;
    import studio.platform.files : Block, sameBytes;
    import studio.document : Writer;
    import core.sys.windows.winbase : QueryPerformanceCounter, QueryPerformanceFrequency,
        GetStdHandle, STD_OUTPUT_HANDLE, WriteFile;
    import core.sys.windows.winnt : LARGE_INTEGER;
    import core.sys.windows.windef : DWORD;
    const first = pieces[0];
    scope(exit) pieces[0] = first;
    foreach (i, ref s; pieces)
    {
        const a = s.loop.nodes[0].anchor;
        s.gradient = Gradient(FillKind.linear,0x68dda2,a,Point(a.x+36,a.y+20));
    }
    scene.editor.load(pieces);
    scene.view.fitted = false;
    scene.view.zoom = 6;
    scene.view.center = Point(800,500);
    scope(exit) renderer.fullPass = false;

    bool sameFrame()
    {
        Block full, visible;
        scope(exit) { full.free(); visible.free(); }
        renderer.clearSnapshots();
        renderer.fullPass = true;
        if (!renderer.paint(null,size,scene) || !probe.capture(full)) return false;
        renderer.clearSnapshots();
        renderer.fullPass = false;
        return renderer.paint(null,size,scene) && probe.capture(visible) && sameBytes(full,visible);
    }
    if (!sameFrame() || renderer.skippedRows() < 900 || renderer.skippedRows() == pieces.length)
        return 453;
    const skipped = renderer.skippedRows();

    // Compare whole software frames including workspace chrome. Use the
    // same alternating centers for both modes and exclude pixel readback.
    LARGE_INTEGER hz, start, end;
    if (!QueryPerformanceFrequency(&hz) || hz.QuadPart <= 0) return 454;
    char[160] line = void;
    auto w = Writer(line[]);
    w.add("Viewport  objects="); w.number(cast(uint)pieces.length);
    w.add(" skipped="); w.number(cast(uint)skipped);
    foreach (full; [true,false])
    {
        renderer.fullPass = full;
        long[5] times;
        foreach (batch; 0 .. 6)
        {
            if (!QueryPerformanceCounter(&start)) return 455;
            foreach (frame; 0 .. 6)
            {
                scene.view.center.x = frame%2 ? 800 : 820;
                if (!renderer.paint(null,size,scene)) return 456;
            }
            if (!QueryPerformanceCounter(&end)) return 457;
            if (!batch) continue;
            const elapsed = end.QuadPart-start.QuadPart;
            int k = batch-1;
            while (k && times[k-1] > elapsed) { times[k] = times[k-1]; --k; }
            times[k] = elapsed;
        }
        w.add(full ? " full=" : " visible=");
        w.number(cast(uint)(times[2]*1_000_000.0/hz.QuadPart/6+0.5));
        w.add(" us");
    }
    w.add("\n");
    DWORD wrote;
    if (w.failed || !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),line.ptr,cast(uint)w.used,&wrote,null) ||
        wrote != w.used) return 458;

    scene.editor.use(Tool.edit);
    scene.editor.selectAll();
    if (!scene.editor.multiple() || !sameFrame()) return 459;
    scene.view.center = Point(91,70);
    if (!sameFrame()) return 460;
    scene.toggleReference(true);
    if (!scene.showReference() || !sameFrame()) return 461;
    scene.view.center = Point(1460,900);
    if (!sameFrame()) return 462;
    scene.toggleReference(true);

    // Check an offscreen mask and a wide line crossing the view edge.
    auto rows = pieces[0..3];
    foreach (i,ref s; rows)
    {
        s = Stroke.init;
        s.id = cast(uint)(i+1);
        s.defaultName();
    }
    scene.view.center = Point(800,500);
    rows[0].loop.box(Point(620,380),Point(920,630),false);
    rows[0].style.paint.fill = 0xff0000;
    rows[1].span(Point(900,410),Point(900,590));
    rows[1].style.width = 96;
    rows[2].loop.box(Point(100,100),Point(160,160),false);
    rows[2].style.paint.outline = false;
    rows[2].layer = 2;
    rows[2].maskFor = 1;
    LayerStack stack;
    stack.count = 2;
    stack.rows[1].id = 2;
    import studio.layers : layerName;
    stack.rows[1].name = layerName("Matte"w);
    foreach (mode; [Mask.hide,Mask.reveal])
    {
        stack.rows[1].mask = rows[0].layerMask = rows[1].layerMask = mode;
        scene.editor.load(rows,stack);
        if (!sameFrame()) return 463;
    }
    return 0;
}

private int overlapChecks()
{
    import studio.curves : maxCurves;
    static __gshared Workspace desk;
    static __gshared Stroke[maxCurves] art;
    foreach (i, ref s; art)
    {
        s.id = uint.max-1-cast(uint)i;
        s.defaultName();
        s.loop.box(Point(620,300),Point(980,700),false);
        s.style.paint.fill = cast(uint)(0x110000+i);
    }
    desk.resize(1440,1000,144);
    desk.view.fit();
    desk.showList(true);
    desk.pointer = desk.view.screen(Point(800,500));
    desk.inside = true;
    auto e = &desk.editor;
    e.load(art[]);
    const menu = desk.drawingChoices();
    if (!menu.overlap || menu.selection || menu.paste || menu.place || menu.appearance) return 505;
    desk.pointer = Point(0,0);
    desk.inside = false;
    if (!desk.runDrawingAction(DrawingAction.next,menu) || e.selected != maxCurves-1 ||
        !desk.runDrawingAction(DrawingAction.previous,menu) || e.selected != 0 ||
        desk.pointer != Point(0,0) || desk.inside) return 506;
    desk.pointer = menu.target;
    desk.inside = true;
    e.load(art[]);
    if (e.pick(desk.view,desk.pointer) != maxCurves-1 ||
        !desk.pickUnder(false) || e.selected != maxCurves-1 || desk.report[0..9] != "1 of 2048"w ||
        !desk.pickUnder(false) || e.selected != maxCurves-2 ||
        !desk.pickUnder(true) || e.selected != maxCurves-1 ||
        !desk.pickUnder(true) || e.selected != 0 || desk.report[0..12] != "2048 of 2048"w ||
        e.style().paint.fill != art[0].style.paint.fill ||
        e.dirty() || e.canUndo() || e.scene() != art[]) return 464;
    art[1].locked = true;
    art[3].hidden = true;
    art[4].layerLocked = true;
    art[5].layerHidden = true;
    e.load(art[0..6]);
    if (!desk.pickUnder(true) || e.selected != 0 ||
        !desk.pickUnder(false) || e.selected != 2 || desk.report[0..6] != "1 of 2"w) return 465;
    desk.pointer = desk.view.screen(Point(200,100));
    if (desk.pickUnder(false) || e.selected != 2) return 466;
    desk.pointer = desk.view.screen(Point(800,500));
    desk.dragging = true;
    if (desk.pickUnder(false) || e.selected != 2) return 467;
    desk.dragging = false;
    desk.inside = false;
    if (desk.pickUnder(true)) return 468;
    desk.inside = true;
    e.use(Tool.pencil);
    if (desk.pickUnder(false) || e.selected != -1 || e.dirty() || e.canUndo()) return 469;
    e.use(Tool.edit);
    if (!e.press(desk.view,desk.pointer,false,false) || !e.movingOnAxis()) return 470;
    const before = e.strokes[e.selected].loop.nodes[0].anchor;
    const pos = desk.view.screen(Point(830,610));
    if (!e.shiftPreview(desk.view,pos,true) ||
        e.strokes[e.selected].loop.nodes[0].anchor.x != before.x ||
        e.strokes[e.selected].loop.nodes[0].anchor.y <= before.y) return 471;
    e.cancel();
    if (e.dirty() || e.strokes[e.selected].loop.nodes[0].anchor != before) return 472;
    return 0;
}

private int transferChecks()
{
    import studio.curves : Gradient, FillKind;
    static __gshared Workspace desk;
    static __gshared Stroke[3] src;
    scope(exit) desk.clearCopied();
    auto e = &desk.editor;
    foreach (i, ref s; src)
    {
        s.id = cast(uint)(i+10);
        s.defaultName();
    }
    src[0].span(Point(800,300),Point(840,340));
    src[1].loop.box(Point(20,25),Point(90,110),true);
    src[2].loop.box(Point(900,310),Point(1000,400),false);
    src[2].gradient = Gradient(FillKind.linear,0x1166cc,Point(910,320),Point(970,380));
    e.load(src[]);
    if (!e.toggleMember(0) || !e.toggleMember(2)) return 507;
    const cut = desk.drawingChoices();
    if (!cut.selection || !desk.runDrawingAction(DrawingAction.cut,cut) ||
        e.count != 1 || e.strokes[0] != src[1] || !e.dirty()) return 488;
    e.undo();
    if (e.scene() != src[] || e.dirty() || !e.multiple() || e.selected != 2) return 489;
    e.redo();
    if (e.count != 1 || !e.selectId(11)) return 490;
    e.strokes[0].locked = true;
    if (desk.drawingChoices().selection || desk.runDrawingAction(DrawingAction.cut,cut) ||
        desk.copyPaths(true) || e.count != 1) return 491;
    LayerStack target;
    target.page = Page(440,320);
    e.load(null,target);
    desk.resize(1200,820,144);
    desk.syncPage();
    desk.view.fit();
    if (desk.pastePaths() || desk.pastePaths(true) || e.dirty()) return 492;
    desk.inside = true;
    desk.pointer = desk.view.screen(Point(220,160));
    desk.toggleSnapping();
    if (!desk.grid || !e.snapGrid || e.dirty()) return 513;
    desk.activate(Action.grid);
    if (desk.grid || e.snapGrid) return 514;
    const gridMenu = desk.drawingChoices();
    if (!desk.runDrawingAction(DrawingAction.grid10,gridMenu) || desk.view.gridSpacing() != 10 ||
        !desk.grid || !desk.runDrawingAction(DrawingAction.gridSnap,gridMenu) || !e.snapGrid ||
        !desk.runDrawingAction(DrawingAction.gridAuto,gridMenu) || desk.view.fixedGrid ||
        !desk.runDrawingAction(DrawingAction.gridVisible,gridMenu) || desk.grid || e.snapGrid || e.dirty()) return 515;
    if (!desk.runDrawingAction(DrawingAction.star5,gridMenu) || e.polygonSides != 10 ||
        e.starDepth != 55 || desk.drawingChoices().shape != DrawingAction.star5) return 519;
    if (!desk.runDrawingAction(DrawingAction.poly6,gridMenu) || e.starDepth || e.polygonSides != 6 ||
        desk.drawingChoices().shape != DrawingAction.poly6) return 518;
    if (!desk.runDrawingAction(DrawingAction.round20,gridMenu) || e.polygonSides || e.tool != Tool.box ||
        desk.drawingChoices().shape != DrawingAction.round20 || e.cornerPercent != 20) return 516;
    desk.activate(Action.box);
    if (e.cornerPercent || desk.drawingChoices().shape != DrawingAction.rectangle) return 517;
    desk.activate(Action.edit);
    const zoom = desk.view.zoom;
    desk.pointer = desk.view.screen(Point(172.25,145.5));
    const camera = desk.drawingChoices();
    desk.pointer = Point(0,0);
    if (!camera.onPage || desk.drawingChoices().onPage ||
        !desk.runDrawingAction(DrawingAction.center,camera) || desk.view.fitted ||
        desk.view.zoom != zoom || desk.view.center != camera.documentPoint ||
        desk.view.screen(camera.documentPoint) != desk.view.midpoint() || e.dirty() || e.canUndo()) return 512;
    desk.view.fit();
    desk.pointer = desk.view.screen(Point(220,160));
    const placement = desk.drawingChoices();
    desk.pointer = Point(0,0);
    desk.inside = false;
    if (!placement.place || !placement.paste || placement.selection || desk.drawingChoices().place ||
        !desk.runDrawingAction(DrawingAction.place,placement) || desk.inside || desk.pointer != Point(0,0) ||
        e.count != 2 || !e.multiple() || e.selected != 1 ||
        e.strokes[0].a != Point(120,110) || e.strokes[1].loop.nodes[0].anchor != Point(220,120) ||
        e.strokes[1].gradient.start != Point(230,130)) return 493;
    e.undo();
    desk.inside = true;
    desk.pointer = desk.view.screen(Point(15,309));
    if (!desk.pastePaths(true) || e.strokes[0].a != Point(0,220) ||
        e.strokes[1].loop.nodes[0].anchor != Point(100,230) ||
        e.strokes[1].gradient.end != Point(170,300)) return 494;
    e.undo();
    if (e.count || e.dirty()) return 495;
    target.page = Page(199,180);
    e.load(null,target);
    desk.syncPage();
    desk.pointer = desk.view.screen(Point(100,80));
    if (desk.pastePaths(true) || e.dirty() || e.canUndo()) return 496;
    e.load(src[]);
    if (!desk.pastePaths() || e.strokes[3].a != src[0].a ||
        e.strokes[4].gradient != src[2].gradient) return 497;
    if (!e.selectId(11) || !desk.copyPaths(true) || e.count != 4) return 498;
    e.undo();
    if (e.count != 5 || e.strokes[1] != src[1]) return 499;
    return 0;
}

private int clipboardPaint()
{
    import studio.curves : Gradient, FillKind;
    static __gshared Workspace desk;
    static __gshared Stroke[4] src;
    scope(exit) desk.clearCopied();
    auto e = &desk.editor;
    foreach (i, ref row; src)
    {
        row.id = cast(uint)(i+1);
        row.defaultName();
        row.loop.box(Point(i*200+20,50),Point(i*200+120,150),false);
        row.style.paint.fill = cast(uint)(i+1000);
    }
    src[0].gradient = Gradient(FillKind.linear,0x638d82,Point(20,50),Point(120,150));
    e.load(src[]);
    if (desk.pasteAppearance() || !e.toggleMember(1) || !e.toggleMember(0)) return 500;
    const selection = desk.drawingChoices();
    if (!desk.runDrawingAction(DrawingAction.copy,selection)) return 508;
    const actions = desk.drawingChoices();
    desk.preview = true;
    if (desk.drawingChoices().selection || desk.drawingChoices().paste ||
        desk.runDrawingAction(DrawingAction.cut,actions) || e.dirty()) return 509;
    desk.preview = false;
    if (!desk.runDrawingAction(DrawingAction.paste,actions) || e.count != 6) return 510;
    e.load(src[2..4]);
    if (!e.selectAll()) return 511;
    const repeat = desk.drawingChoices();
    desk.view.fixedGrid = 10;
    if (!desk.runDrawingAction(DrawingAction.column3,repeat) || e.count != 6 ||
        e.strokes[4].loop.nodes[0].anchor != Point(420,270) || e.selectionCount() != 4) return 520;
    e.undo();
    if (!e.multiple() || e.count != 2 || e.dirty()) return 521;
    if (!desk.runDrawingAction(DrawingAction.tiles2,repeat) || e.count != 8 ||
        e.strokes[6].loop.nodes[0].anchor != Point(730,160)) return 522;
    e.undo();
    if (!desk.runDrawingAction(DrawingAction.tilesFit,repeat) || e.count != 48 ||
        e.strokes[46].loop.nodes[0].anchor != Point(1040,820)) return 523;
    e.undo();
    desk.resize(1600,1208,96);
    desk.view.actualSize();
    desk.inside = true;
    desk.pointer = desk.view.screen(Point(502,403));
    desk.toggleSnapping();
    const ring = desk.drawingChoices();
    desk.pointer = Point(0,0);
    if (!desk.runDrawingAction(DrawingAction.ring4,ring) || e.count != 8 ||
        e.strokes[2].loop.nodes[0].anchor != Point(850,320)) return 524;
    e.undo();
    desk.toggleSnapping();
    const paint = desk.drawingChoices();
    if (!paint.appearance || !desk.runDrawingAction(DrawingAction.appearance,paint) || e.count != 2 ||
        e.strokes[0].gradient.start != Point(420,50) || e.strokes[1].gradient.start != Point(620,50) ||
        e.strokes[0].style != src[0].style || e.strokes[1].style != src[0].style ||
        e.strokes[1].loop != src[3].loop || e.strokes[0].id != 3) return 501;
    const rev = e.revision();
    if (!desk.pasteAppearance() || e.revision() != rev) return 502;
    e.undo();
    if (e.scene() != src[2..4] || !e.multiple() || e.canUndo() || e.dirty()) return 503;
    e.strokes[1].locked = true;
    if (desk.pasteAppearance() || e.strokes[0] != src[2] || e.dirty()) return 504;
    return 0;
}

private int clipboardChecks()
{
    import studio.curves : maxCurves;
    import studio.layers : layerName;
    static __gshared Workspace desk;
    static __gshared Stroke[maxCurves] rows;
    auto e = &desk.editor;
    scope(exit) desk.clearCopied();
    desk.resize(1180,800,96);
    desk.showList(true);
    foreach (i, ref row; rows)
    {
        row.id = cast(uint)(i+1);
        row.defaultName();
        row.span(Point(180,120),Point(420,240));
    }
    rows[0].coat = rows[1].coat = 1;
    rows[0].group = rows[1].group = layerName("Lashes"w);
    if (desk.pastePaths() || desk.copyPaths()) return 476;
    e.load(rows[0..3]);
    if (!e.toggleMember(1) || !e.toggleMember(0) || !desk.copyPaths() ||
        e.canUndo() || e.dirty() || e.selected != 0) return 477;
    e.strokes[0].a = Point(25,70);
    e.strokes[1].locked = true;
    if (desk.copyPaths()) return 478;
    LayerStack target;
    target.count = 2;
    target.rows[1].id = 2;
    target.rows[1].name = layerName("Upper"w);
    rows[2].layer = 2;
    rows[2].id = uint.max-1;
    e.load(rows[0..3],target);
    if (!e.chooseLayer(1) || !desk.pastePaths() || e.count != 5 || e.selected != 2 ||
        e.selectionCount() != 2 || !e.selectedAt(3) || e.strokes[4] != rows[2] ||
        e.strokes[2].a != rows[0].a || e.strokes[2].coat == 1 || !e.strokes[2].coat ||
        e.strokes[2].coat != e.strokes[3].coat || e.strokes[2].group == rows[0].group ||
        e.strokes[2].group != e.strokes[3].group || e.strokes[2].id != 3 ||
        e.strokes[3].id != 4 || !e.dirty()) return 479;
    e.undo();
    if (e.scene() != rows[0..3] || e.dirty() || !e.canRedo() || e.selected != -1) return 480;
    e.redo();
    if (e.selected != 2 || !e.chooseLayer(2) || !desk.pastePaths() ||
        e.strokes[5].layer != 2 || e.strokes[5].group == e.strokes[2].group ||
        e.strokes[5].coat == e.strokes[2].coat) return 481;
    target.rows[1].locked = true;
    e.load(null,target);
    if (!e.chooseLayer(2) || desk.pastePaths() || e.count || e.canUndo()) return 482;
    target.page = Page(340,200);
    e.load(null,target);
    const seed = e.copySeed();
    if (desk.pastePaths() || e.copySeed() != seed || e.dirty() || e.canUndo()) return 483;
    rows[2].layer = 1;
    rows[2].id = 3;
    e.load(rows[0..maxCurves-1]);
    if (desk.pastePaths() || e.count != maxCurves-1 || e.dirty() || e.canUndo()) return 484;
    e.load(rows[]);
    if (!e.selectAll() || !desk.copyPaths()) return 485;
    e.load(null);
    if (!desk.pastePaths() || e.count != maxCurves || e.selectionCount() != maxCurves) return 486;
    e.undo();
    desk.clearCopied();
    if (desk.pastePaths() || e.count || e.dirty()) return 487;
    return 0;
}

private int storageChecks()
{
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    import studio.platform.direct2d : Pixels;
    import studio.platform.png : CanvasProbe;
    import studio.curves : Stroke, maxCurves;
    import studio.ink : RenderRows;

    RenderRows!uint tiny;
    scope(exit) tiny.reset();
    if (!tiny.reserve(1)) return 443;
    tiny.data[0] = 45;
    if (tiny.reserve(maxCurves+1) || !tiny.reserve(maxCurves) ||
        tiny.data[0] != 45 || tiny.data.length != maxCurves) return 444;

    if (CoInitializeEx(null,2) < 0) return 445;
    scope(exit) CoUninitialize();
    CanvasProbe probe;
    scope(exit) { renderer.discard(); probe.close(); }
    const size = Pixels(960,688);
    static __gshared Workspace scene;
    static __gshared Stroke[maxCurves] pieces;
    foreach (i, ref s; pieces)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        const x = 56+(i%32)*48, y = 52+(i/32)*14;
        s.loop.box(Point(x,y),Point(x+36,y+10),false);
        s.style.paint.outline = false;
        s.style.paint.solid = true;
        s.style.paint.fill = i ? 0x1166cc : 0xff0000;
    }
    scene.resize(size.w,size.h,96);
    scene.showList(false);
    scene.view.fit();
    scene.editor.use(Tool.pan);
    if (!renderer.attachProbe(probe,size) || renderer.pathRows() ||
        renderer.blendRows() || renderer.otherRows()) return 446;
    uint sample(size_t i)
    {
        const p = scene.view.screen(Point(74+(i%32)*48,57+(i/32)*14));
        return probe.rgb(cast(uint)p.x,cast(uint)p.y);
    }
    foreach (n; [1,16,17,65,maxCurves])
    {
        scene.editor.load(pieces[0..n]);
        if (!renderer.paint(null,size,scene) || renderer.pathRows() < n ||
            renderer.pathRows() > (n <= 16 ? 16 : 2*n) || renderer.blendRows() ||
            renderer.otherRows() || sample(0) != 0xff0000 ||
            (n > 1 && sample(n-1) != 0x1166cc)) return 447;
    }
    scene.toggleGrayscale();
    if (!renderer.paint(null,size,scene) || renderer.blendRows() != maxCurves ||
        sample(0) == 0xff0000 || renderer.otherRows()) return 448;
    scene.toggleGrayscale();
    if (const code = viewportChecks(scene,pieces[],probe,size)) return code;
    scene.view.fit();
    scene.editor.use(Tool.pan);
    scene.editor.load(pieces[0..1]);
    if (!renderer.paint(null,size,scene) || renderer.blendRows() ||
        sample(0) != 0xff0000 || sample(maxCurves-1) != 0xffffff) return 449;
    scene.editor.load(null);
    if (!renderer.paint(null,size,scene) || renderer.pathRows() || renderer.otherRows()) return 450;
    scene.editor.load(pieces[0..1]);
    if (!renderer.paint(null,size,scene) || renderer.pathRows() != 16) return 451;
    scene.editor.load(null);
    scene.editor.use(Tool.ellipse);
    scene.editor.pen.paint.fill = 0xfe2020;
    scene.editor.pen.paint.solid = true;
    const center = scene.view.midpoint();
    if (!scene.editor.toggleOrigin(scene.view,center,false) || !scene.editor.begin(scene.view,center))
        return 473;
    scene.editor.move(scene.view,Point(center.x+120,center.y+80),true);
    if (!renderer.paint(null,size,scene)) return 474;
    const marker = probe.rgb(cast(uint)center.x,cast(uint)center.y);
    scene.editor.finish();
    if (!renderer.paint(null,size,scene) || marker == 0xfe2020 ||
        probe.rgb(cast(uint)center.x,cast(uint)center.y) != 0xfe2020) return 475;
    renderer.discard();
    if (renderer.pathRows() || renderer.blendRows() || renderer.otherRows()) return 452;
    return 0;
}

private int bindingChecks()
{
    import studio.pose : Joint, JointPoint, Pose;
    import studio.curves : Gradient, FillKind, length, minus;
    import studio.transform : Mapping, rigidLimb, LimbMode, LimbWarp, LimbReference, Members, limbScope;
    import studio.curves : plus, times;
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    if (CoInitializeEx(null,2) < 0) return 690;
    scope(exit) CoUninitialize();
    static __gshared Workspace desk;
    static __gshared Stroke[3] items, applied;
    scope(exit) { desk.releaseBinding(); desk.editor.releaseHistory(); }
    const page = Page(1000,2000);
    const parent = Point(420,800), start = Point(620,800), end = Point(420,1000);
    foreach (i, ref s; items)
    {
        s.id = cast(uint)(i+11);
        s.defaultName();
    }
    items[0].loop.box(Point(416,750),Point(610,850),false);
    items[0].style.paint.solid = true;
    items[0].gradient = Gradient(FillKind.linear,0x184b92,Point(440,780),Point(560,820));
    items[1].span(Point(440,770),Point(590,780));
    items[1].h1 = Point(514,774);
    items[1].h2 = Point(536,788);
    items[2].span(Point(770,790),Point(840,850));
    items[2].locked = true;
    LimbWarp warp;
    if (warp.configure(page,parent,start,parent,Point(421,800),LimbMode.fit,50) ||
        warp.configure(page,parent,start,parent,Point(220,800),LimbMode.bend,50) ||
        !warp.configure(page,parent,start,parent,Point(420,1100),LimbMode.fit,50) ||
        warp.map(Point(520,815)) != Point(405,950) || warp.map(start) != Point(420,1100)) return 721;
    if (!warp.configure(page,parent,start,parent,end,LimbMode.bend,50) ||
        warp.map(Point(370,800)) != Point(370,800) || warp.map(Point(470,800)) != Point(420,850) ||
        warp.map(Point(420,810)) != Point(415,805)) return 722;
    const a = items[1].a, v = minus(items[1].h1,a);
    const tangent = times(minus(warp.map(plus(a,times(v,1e-5))),warp.map(minus(a,times(v,1e-5)))),5e4);
    if (length(minus(tangent,minus(warp.control(a,items[1].h1),warp.map(a)))) > 1e-5 ||
        !warp.apply(items[0],applied[0]) || applied[0].gradient.start!=warp.map(items[0].gradient.start) ||
        applied[0].gradient.end!=warp.map(items[0].gradient.end)) return 723;
    foreach (useMask; [false,true])
    {
        applied[]=items[];
        applied[0].layer=3;
        applied[1].layer=4;
        if (useMask) applied[0].maskFor=4;
        else applied[0].clipBase=4;
        Members scopeSet;
        scopeSet.add(1);
        if (limbScope(applied[],scopeSet)) return 724;
        scopeSet.add(0);
        if (!limbScope(applied[],scopeSet)) return 725;
        applied[1].locked=true;
        if (limbScope(applied[],scopeSet)) return 726;
    }
    Mapping forward, back;
    if (rigidLimb(page,parent,parent,parent,end,forward) ||
        rigidLimb(page,parent,start,parent,parent,forward)) return 691;
    foreach (target; [Point(420,840),Point(220,800),Point(482,652),Point(261,919)])
    {
        const to = Point(440,790);
        if (!rigidLimb(page,parent,start,to,target,forward) || !rigidLimb(page,to,target,parent,start,back)) return 692;
        foreach (p; [items[1].a,items[1].h1,items[1].h2,items[1].b])
        {
            const moved = forward.map(p);
            if (length(minus(back.map(moved),p)) > 1e-8 ||
                length(minus(moved,to)) > length(minus(p,parent))+1e-8 ||
                length(minus(p,parent)) > length(minus(moved,to))+1e-8) return 693;
        }
    }
    foreach (uint dpi; [96u,144u,192u]) foreach (uint width; [618u,1080u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(width*dpi/96,640*dpi/96);
        desk.editor.load(items[]);
        desk.editor.layers.page = page;
        desk.resize(size.w,size.h,dpi);
        desk.syncPage();
        auto source = Pose.standing(page,desk.figures,desk.landmarks);
        const j = Joint.leftWrist;
        source.joints[j-1] = JointPoint.fromPage(page,parent);
        source.joints[j] = JointPoint.fromPage(page,start);
        desk.pose.load(source);
        if (!desk.startPose() || !renderer.attachProbe(probe,size)) return 694;
        desk.pose.selected = j;
        desk.view.center = Point(515,900);
        desk.view.fitted = false;
        desk.view.zoom = 1.15;
        if (desk.beginBinding() || !desk.editor.selectId(13) || desk.beginBinding() ||
            !desk.editor.selectId(12)) return 695;
        const bind = desk.poseButton(PoseAction.bindLimb);
        if (desk.poseHit(Point(bind.left+6,bind.top+10)) != PoseAction.bindLimb || !desk.beginBinding()) return 696;
        desk.previewBinding();
        if (desk.bindingReady || desk.applyBinding() || !desk.pose.move(j,page,end,false)) return 697;
        desk.previewBinding();
        const curve = desk.bindingScene()[1];
        if (!desk.bindingReady || curve.a != Point(450,820) || curve.b != Point(440,970) ||
            curve.h1 != Point(446,894) || curve.h2 != Point(432,916) ||
            desk.bindingScene()[0] != items[0] || desk.editor.scene() != items[] || desk.editor.dirty()) return 698;
        if (!desk.pose.history(false) || desk.bindingReady || desk.applyBinding() || !desk.pose.history(true)) return 699;
        desk.previewBinding();
        if (!desk.bindingReady || desk.bindingScene()[1] != curve || !desk.editor.selectId(11) ||
            desk.applyBinding() || desk.bindingScene() != items[]) return 700;
        desk.releaseBinding();
        if (!desk.pose.history(false) || !desk.editor.toggleMember(1) ||
            desk.editor.selectionCount()!=2 || !desk.beginBinding()) return 701;
        if (!desk.pose.move(j,page,parent,false)) return 702;
        desk.previewBinding();
        if (desk.bindingReady || desk.applyBinding() || desk.editor.scene() != items[] ||
            !desk.pose.history(false) || !desk.pose.move(j-1,page,Point(420,1980),false)) return 703;
        desk.previewBinding();
        if (desk.bindingReady || desk.applyBinding() || desk.bindingScene()!=items[] ||
            !desk.pose.history(false) || !desk.pose.move(j,page,end,false)) return 704;
        desk.previewBinding();
        const apply = desk.poseButton(PoseAction.bindApply);
        if (!desk.bindingReady || desk.poseHit(Point(apply.left+4,apply.top+5)) != PoseAction.bindApply ||
            !renderer.paint(null,size,desk) || desk.editor.canUndo() || desk.editor.scene()!=items[]) return 705;
        const sample = desk.view.screen(Point(390,925));
        if (probe.rgb(cast(uint)(sample.x*dpi/96),cast(uint)(sample.y*dpi/96)) == 0xffffff) return 706;
        desk.limbAction(PoseAction.bindMode,false);
        desk.limbAction(PoseAction.bindMode,false);
        desk.limbAction(PoseAction.bindBand,false);
        LimbReference frame;
        if (!desk.captureLimb(frame) || frame.mode != LimbMode.bend || frame.transition!=60) return 727;
        desk.releaseBinding();
        if (!desk.editor.selectId(12) || !desk.recallLimb(frame) || desk.editor.selectionCount()!=2 ||
            desk.limbBand!=60 || !desk.bindingReady || desk.bindingScene()[1]==curve) return 728;
        foreach (action; [PoseAction.bindMode,PoseAction.bindBand,PoseAction.bindCompare,PoseAction.bindSave])
        {
            const box = desk.poseButton(action);
            if (desk.poseHit(Point(box.left+4,box.top+6))!=action) return 729;
        }
        desk.limbAction(PoseAction.bindCompare,false);
        if (desk.bindingReady || desk.applyBinding() || desk.bindingScene()!=items[] ||
            !renderer.paint(null,size,desk)) return 730;
        desk.limbAction(PoseAction.bindCompare,false);
        if (!desk.bindingReady || !renderer.paint(null,size,desk)) return 731;
        desk.limbAction(PoseAction.bindMode,false);
        applied[] = desk.bindingScene()[];
        if (applied[0].gradient.start!=Point(440,820) || applied[0].gradient.end!=Point(400,940) ||
            applied[0].id!=11 || applied[1] != curve || applied[2]!=items[2] ||
            !desk.applyBinding() || desk.binding || desk.pose.editing || !desk.editor.dirty() ||
            desk.editor.scene()!=applied[] || desk.editor.selectionCount()!=2) return 707;
        desk.editor.undo();
        if (desk.editor.scene()!=items[] || desk.editor.dirty() || desk.editor.canUndo()) return 708;
        desk.editor.redo();
        if (desk.editor.scene()!=applied[] || !desk.editor.dirty()) return 709;
        desk.editor.undo();
        desk.pose.load(source);
        if (!desk.startPose()) return 710;
        desk.pose.selected = j;
        if (!desk.beginBinding() || !desk.pose.move(j,page,end,false)) return 711;
        desk.previewBinding();
        desk.endPose(false);
        if (desk.binding || desk.editor.scene()!=items[] || desk.editor.canUndo()) return 712;
        desk.pose.load(source);
        if (!desk.startPose() || !desk.editor.selectId(12)) return 713;
        desk.pose.selected = j;
        if (!desk.beginBinding() || !desk.pose.move(j,page,end,false)) return 714;
        desk.previewBinding();
        if (!desk.applyBinding() || desk.editor.scene()[1] != curve ||
            desk.editor.scene()[0] != items[0] || desk.editor.scene()[2] != items[2]) return 715;
        desk.editor.undo();
        if (desk.editor.scene()!=items[] || desk.editor.canUndo()) return 716;
        desk.pose.load(source);
        if (!desk.startPose() || !desk.editor.selectId(12)) return 717;
        desk.pose.selected = j;
        if (!desk.beginBinding() || !desk.pose.move(j,page,end,false)) return 718;
        desk.previewBinding();
        if (!desk.editor.nudge(Point(1,0)) || desk.applyBinding() || desk.bindingReady) return 719;
        desk.resetDrawingView();
        if (desk.binding) return 720;
        desk.editor.load(items[]);
        if (!desk.editor.selectId(12)) return 732;
        desk.pressureOpen = false;
        foreach (pageIndex; 1 .. 8)
        {
            desk.nextInk();
            if (desk.inkPage!=pageIndex || !desk.editor.beginPressure()) return 733;
            const graph = desk.button(Action.graph);
            desk.updatePressure(Point((graph.left+graph.right)/2,91));
            if (pageIndex==1)
                desk.updatePressure(Point(graph.left+7+0.58*(graph.right-graph.left-14),90));
            desk.editor.finish();
            if (!renderer.paint(null,size,desk) || desk.editor.profilePoints()!=items[1].pressure) return 734;
        }
        const ink = desk.editor.profileInk();
        if (ink.stops[1]!=58 || ink.levels[2]!=41 || ink.seed!=50 || ink.exit!=50 || ink.variation!=50) return 735;
        desk.editor.resetInk();
        if (desk.editor.profileInk().active()) return 736;
        desk.editor.undo();
        if (desk.editor.profileInk()!=ink) return 737;
        desk.activate(Action.pressure);
    }
    return 0;
}

private int poseWorkspace()
{
    import studio.pose : Joint, bendSide, Bend, Pose, jointCount, floorHandle, Contact, Measure, FaceMarks, HeadField;
    import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
    if (CoInitializeEx(null,2) < 0) return 480;
    scope(exit) CoUninitialize();
    static __gshared Workspace desk;
    desk.editor.load(null);
    const original = desk.editor.revision();
    foreach (uint dpi; [96u,144u,192u])
    foreach (uint width; [618u,1080u])
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(width*dpi/96,640*dpi/96);
        desk.resize(size.w,size.h,dpi);
        desk.view.fit();
        const prior = desk.view;
        if (!desk.startPose() || desk.startPose() || desk.tracePose()) return 481;
        const source = desk.pose.pose;
        float last = 0;
        foreach (n; 1 .. cast(int)PoseAction.hide+1)
        {
            const a = cast(PoseAction)n;
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 48 ||
                desk.poseHit(Point((b.left+b.right)/2,32)) != a) return 482;
            last = b.right;
        }
        const index = Joint.leftElbow;
        const p = desk.view.screen(source.joints[index].pixels(desk.view.page));
        const q = Point(p.x-17,p.y-12);
        uint pixel(Point at)
        {
            return probe.rgb(cast(uint)(at.x*dpi/96),cast(uint)(at.y*dpi/96));
        }
        if (!renderer.attachProbe(probe,size) || !renderer.paint(null,size,desk) ||
            desk.pose.hit(desk.view,p) != index || !desk.pose.grabJoint(desk.view,p,false)) return 483;
        desk.pose.slide(desk.view,q);
        if (!renderer.paint(null,size,desk) || pixel(q) != 0xffbe88 ||
            desk.pose.pose.joints[Joint.leftWrist] == source.joints[Joint.leftWrist]) return 484;
        desk.pose.finish(true);
        if (desk.pose.pose != source || desk.pose.undoCount() || !desk.pose.grabJoint(desk.view,p,true)) return 485;
        desk.pose.slide(desk.view,q);
        desk.pose.finish(false);
        if (desk.pose.pose.joints[Joint.leftWrist] != source.joints[Joint.leftWrist] ||
            desk.pose.pose.joints[index] == source.joints[index] || !desk.canPose(PoseAction.undo) ||
            !desk.pose.history(false) || desk.pose.pose != source) return 486;
        // Pivot previews are always relative to the original, even after
        // a rejected sample or a change in direction during one gesture.
        if (!desk.pose.configure(true,3) || !desk.pose.grabJoint(desk.view,p,false)) return 492;
        desk.pose.slide(desk.view,Point(-10000,-10000));
        if (!desk.pose.rejected || desk.pose.configure(false,0)) return 493;
        desk.pose.slide(desk.view,q);
        if (desk.pose.rejected) return 494;
        const rotated = desk.pose.pose;
        desk.pose.finish(false);
        if (desk.pose.undoCount() != 1 || rotated == source ||
            !desk.pose.history(false) || desk.pose.pose != source) return 495;
        if (!desk.pose.grabJoint(desk.view,p,false)) return 496;
        desk.pose.slide(desk.view,q);
        if (desk.pose.pose != rotated) return 497;
        desk.pose.finish(true);
        if (desk.pose.pose != source || desk.pose.undoCount() || !desk.pose.redoCount()) return 498;
        const ankle = desk.view.screen(source.joints[Joint.rightAnkle].pixels(desk.view.page));
        const pelvis = desk.view.screen(source.joints[Joint.pelvis].pixels(desk.view.page));
        if (!desk.pose.grabJoint(desk.view,pelvis,false)) return 499;
        desk.pose.slide(desk.view,Point(pelvis.x,pelvis.y+12));
        if (desk.pose.rejected || desk.pose.pose.joints[Joint.leftKnee] == source.joints[Joint.leftKnee] ||
            desk.pose.pose.joints[Joint.rightAnkle] != source.joints[Joint.rightAnkle] ||
            !renderer.paint(null,size,desk) || pixel(ankle) != 0x67d9b4) return 500;
        desk.pose.slide(desk.view,Point(pelvis.x,pelvis.y-40));
        if (!desk.pose.rejected) return 501;
        desk.pose.finish(false);
        if (desk.pose.pose != source || desk.pose.undoCount() || !desk.pose.redoCount() ||
            !desk.pose.configure(false,0) || !renderer.paint(null,size,desk) ||
            pixel(ankle) == 0x67d9b4) return 502;
        if (desk.poseHit(Point(desk.windowWidth-35,desk.view.top+desk.view.height+15)) != PoseAction.feet)
            return 503;
        desk.pose.selected = index;
        last = 0;
        foreach (n; cast(int)PoseAction.side .. cast(int)PoseAction.feet+1)
        {
            const a = cast(PoseAction)n;
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 72 ||
                desk.poseHit(Point((b.left+b.right)/2,(b.top+b.bottom)/2)) != a) return 504;
            last = b.right;
        }
        desk.bendAction(PoseAction.cap,true);
        if (desk.pose.bend(0).maximum != 165) return 505;
        desk.bendAction(PoseAction.cap,false);
        const dir = bendSide(source,0);
        desk.bendAction(PoseAction.side,dir > 0);
        const box = desk.poseButton(PoseAction.side);
        const here = Point(box.left+7,box.top+12);
        if (!desk.canPose(PoseAction.applyBend) || !renderer.paint(null,size,desk) ||
            pixel(here) != 0x67d9b4 || desk.pose.pose != source) return 506;
        desk.bendAction(PoseAction.applyBend,false);
        if (desk.pose.pose == source || desk.pose.pose.joints[Joint.leftWrist] != source.joints[Joint.leftWrist] ||
            bendSide(desk.pose.pose,0) != -dir || !desk.pose.history(false) || desk.pose.pose != source) return 507;
        desk.bendAction(PoseAction.side,dir < 0);
        if (desk.pose.hasBends || !renderer.paint(null,size,desk) || pixel(here) == 0x67d9b4) return 508;
        const contactButton = desk.poseButton(PoseAction.contact);
        if (desk.poseHit(Point(contactButton.left+8,contactButton.top+10)) != PoseAction.contact) return 671;
        desk.contactAction(PoseAction.contact,false);
        if (!desk.contactPanel || !desk.needsContactGuide || desk.canPose(PoseAction.palms)) return 672;
        last = 0;
        foreach (n; cast(int)PoseAction.contact .. cast(int)PoseAction.neutral+1)
        {
            const a = cast(PoseAction)n;
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 30 ||
                desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a || !desk.canPose(a)) return 673;
            last = b.right;
        }
        desk.contactAction(PoseAction.cardTab,false);
        desk.contactAction(PoseAction.neutral,false);
        if (desk.needsContactGuide || !desk.pose.pose.palms.bases.fingers.thumbs.shape.present) return 674;
        foreach (order; [1,2])
        {
            desk.contactAction(PoseAction.contactMore,false);
            if (desk.contactValue != order || desk.pose.pose.projectPalm(desk.contactSide,desk.view.page).card.order != order ||
                !renderer.paint(null,size,desk)) return 675;
        }
        desk.contactAction(PoseAction.contactField,false);
        desk.contactAction(PoseAction.contactLess,true);
        if (desk.contactValue != -10) return 676;
        desk.contactAction(PoseAction.neutral,false);
        desk.contactAction(PoseAction.shoeTab,false);
        desk.contactAction(PoseAction.neutral,false);
        desk.contactAction(PoseAction.contactMore,false);
        if (desk.contactValue != 52 || !renderer.paint(null,size,desk)) return 677;
        desk.contactAction(PoseAction.contactSide,false);
        desk.contactAction(PoseAction.depthTab,false);
        desk.contactAction(PoseAction.contactLess,true);
        if (desk.contactValue != -10 || desk.pose.pose.ground.support.feet[desk.contactSide] != Contact.below ||
            !renderer.paint(null,size,desk)) return 678;
        desk.contactAction(PoseAction.rollTab,false);
        const snapshot = desk.pose.pose;
        desk.contactAction(PoseAction.contactMore,true);
        if (desk.pose.pose != snapshot || !desk.report.length || !renderer.paint(null,size,desk)) return 679;
        desk.contactAction(PoseAction.contact,false);
        while (desk.pose.undoCount()) if (!desk.pose.history(false)) return 680;
        if (desk.contactPanel || desk.pose.pose != source || desk.editor.revision() != original) return 681;
        desk.footAction(PoseAction.feet);
        const grounded = desk.pose.pose;
        if (!grounded.ground.present || !desk.footSelected || desk.pose.undoCount() != 1) return 511;
        foreach (a; [PoseAction.plant,PoseAction.lift,PoseAction.feet])
        {
            const b = desk.poseButton(a);
            if (desk.poseHit(Point(b.left+9,b.top+10)) != a || !desk.canPose(a)) return 512;
        }
        const toe = desk.view.screen(grounded.handle(jointCount+1).pixels(desk.view.page));
        const floor = desk.view.screen(grounded.handle(floorHandle).pixels(desk.view.page));
        const heel = desk.view.screen(grounded.handle(jointCount).pixels(desk.view.page));
        const bar = Point((pelvis.x+heel.x)/2,floor.y);
        if (!renderer.paint(null,size,desk) || pixel(toe) != 0xffbe88) return 513;
        if (pixel(floor) != 0xadd6ff) return 524;
        if (pixel(bar) != 0x16916d) return 525;
        if (desk.canPose(PoseAction.larger) || desk.bodyMeasure != -1) return 526;
        foreach (axis; [Measure.shoulders,Measure.torso,Measure.hips])
        {
            desk.sizeAction(PoseAction.dimension,false);
            if (desk.bodyMeasure != axis || desk.pose.pose != grounded) return 527;
            last = 0;
            foreach (a; [PoseAction.smaller,PoseAction.dimension,PoseAction.larger,PoseAction.feet])
            {
                const b = desk.poseButton(a);
                if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 38 ||
                    !desk.canPose(a) || desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a) return 528;
                last = b.right;
            }
            const m = desk.poseButton(PoseAction.dimension);
            const before = grounded.measure(axis,desk.view.page);
            desk.sizeAction(PoseAction.larger,true);
            const delta = desk.pose.pose.measure(axis,desk.view.page)-before;
            if (delta < 9.98 || delta > 10.02 || !renderer.paint(null,size,desk) ||
                pixel(Point(m.left+7,m.top+15)) != 0xadd6ff || pixel(bar) != 0x16916d ||
                desk.pose.pose.ground != grounded.ground || !desk.pose.history(false) || desk.pose.pose != grounded)
                return 529;
            desk.sizeAction(PoseAction.smaller,false);
            const small = before-desk.pose.pose.measure(axis,desk.view.page);
            if (small < 0.98 || small > 1.02 || !desk.pose.history(false) || desk.pose.pose != grounded) return 530;
        }
        desk.pose.selected = jointCount+1;
        const formKey = desk.poseButton(PoseAction.forms);
        if (desk.poseHit(Point(formKey.left+8,formKey.top+15)) != PoseAction.forms) return 531;
        desk.formAction(PoseAction.forms,false);
        if (!desk.adjustingForms || !desk.canPose(PoseAction.setting) || desk.canPose(PoseAction.lift) ||
            desk.pose.pose.joints != grounded.joints || desk.pose.pose.ground != grounded.ground) return 532;
        last = 0;
        foreach (n; cast(int)PoseAction.forms .. cast(int)PoseAction.clearForms+1)
        {
            const a = cast(PoseAction)n;
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 38 ||
                !desk.canPose(a) || desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a) return 533;
            last = b.right;
        }
        desk.formAction(PoseAction.more,false);
        desk.formAction(PoseAction.setting,true);
        desk.formAction(PoseAction.more,true);
        desk.formAction(PoseAction.pelvis,false);
        desk.formAction(PoseAction.less,true);
        const volumes = desk.pose.pose;
        if (volumes.forms.settings[0] != [90,52,65,10] || volumes.forms.settings[1] != [125,32,70,-10] ||
            desk.pose.undoCount() != 5 || !renderer.paint(null,size,desk) || pixel(bar) != 0x16916d) return 534;
        Point[2] sample;
        uint[2] marked;
        foreach (part; 0 .. 2)
        {
            const f = volumes.projectForm(part,desk.view.page);
            // Sample the lower-right rib rim and the upper-right pelvic
            // rim. The lower pelvic arc passes under the hip handle.
            const rise = part ? -0.5 : 0.5;
            sample[part] = desk.view.screen(Point(f.center.x+f.rimX.x*0.8660254+f.rimY.x*rise,
                                                 f.center.y+f.rimX.y*0.8660254+f.rimY.y*rise));
            marked[part] = pixel(sample[part]);
        }
        // Check the separate viewpoint row without moving any guide joints.
        desk.formAction(PoseAction.camera,false);
        if (!desk.adjustingView || desk.canPose(PoseAction.clearForms)) return 542;
        last = 0;
        foreach (a; [PoseAction.forms,PoseAction.highView,PoseAction.levelView,PoseAction.lowView,
                     PoseAction.less,PoseAction.setting,PoseAction.more,PoseAction.backForms])
        {
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 38 ||
                !desk.canPose(a) || desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a) return 543;
            last = b.right;
        }
        desk.formAction(PoseAction.highView,false);
        const high = desk.pose.pose;
        const eye = high.formCamera(desk.view.page);
        const nearRibs = high.projectForm(0,desk.view.page);
        const rim = desk.view.screen(nearRibs.sample(0,0.8660254,0.5));
        const levelSample = desk.view.screen(Point(desk.view.page.width*0.15,eye.focus.y));
        if (high.forms.view.pitch != 30 || high.forms.view.perspective != 60 ||
            !renderer.paint(null,size,desk) || pixel(bar) != 0x16916d) return 544;
        const highColor = pixel(rim), clearColor = pixel(levelSample);
        desk.formAction(PoseAction.levelView,false);
        if (desk.pose.pose.forms.view.pitch || !renderer.paint(null,size,desk) ||
            pixel(levelSample) == clearColor) return 545;
        desk.formAction(PoseAction.lowView,false);
        const low = desk.pose.pose;
        if (low.forms.view.pitch != -30 || low.forms.view.perspective != 60 ||
            !renderer.paint(null,size,desk) || pixel(bar) != 0x16916d ||
            pixel(levelSample) != clearColor || low.ground != volumes.ground || low.joints != volumes.joints)
            return 546;
        if (pixel(rim) == highColor) return 547;
        desk.formAction(PoseAction.setting,false);
        desk.formAction(PoseAction.more,true);
        desk.formAction(PoseAction.setting,false);
        desk.formAction(PoseAction.less,false);
        if (desk.pose.pose.forms.view.pitch != -35 || desk.pose.pose.forms.view.perspective != 70 ||
            desk.pose.pose.forms.settings != volumes.forms.settings || desk.pose.undoCount() != 10)
            return 548;
        foreach (i; 0 .. 5) if (!desk.pose.history(false)) return 549;
        desk.formAction(PoseAction.backForms,false);
        if (desk.adjustingView || !desk.adjustingForms || desk.pose.pose != volumes) return 550;
        desk.formAction(PoseAction.forms,false);
        if (desk.adjustingForms || desk.pose.pose != volumes || !desk.canPose(PoseAction.lift)) return 535;
        desk.headAction(PoseAction.head,false);
        if (!desk.adjustingHead || desk.adjustingForms || desk.canPose(PoseAction.camera) ||
            desk.canPose(PoseAction.plant) || !renderer.paint(null,size,desk)) return 551;
        last = 0;
        foreach (n; cast(int)PoseAction.front .. cast(int)PoseAction.headRemove+1)
        {
            const a = cast(PoseAction)n;
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 38 ||
                !desk.canPose(a) || desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a) return 552;
            last = b.right;
        }
        const front = desk.pose.pose.projectHead(desk.view.page);
        foreach (right; [false,true])
            if (pixel(desk.view.screen(front.eye(right))) != 0x00536b) return 553;
        foreach (k; 0 .. 3) desk.headAction(PoseAction.headMore,true);
        desk.headAction(PoseAction.headValue,false);
        desk.headAction(PoseAction.headLess,true);
        desk.headAction(PoseAction.headLevel,false);
        desk.headAction(PoseAction.headLess,false);
        desk.headAction(PoseAction.headSpacing,false);
        desk.headAction(PoseAction.headMore,true);
        const angled = desk.pose.pose;
        const frame = angled.projectHead(desk.view.page);
        if (angled.headGuide.settings != [30,-10,0,47,60] || !renderer.paint(null,size,desk) ||
            angled.forms != volumes.forms || angled.joints != volumes.joints || angled.ground != volumes.ground ||
            pixel(bar) != 0x16916d) return 554;
        foreach (right; [false,true])
            if (pixel(desk.view.screen(frame.eye(right))) != 0x00536b) return 555;
        const beforeMarks = desk.pose.undoCount();
        desk.headAction(PoseAction.headFace,false);
        if (!desk.adjustingFeatures || desk.canPose(PoseAction.front) ||
            !desk.canPose(PoseAction.faceNose) || !renderer.paint(null,size,desk)) return 561;
        last = 0;
        foreach (a; [PoseAction.faceNose,PoseAction.faceMouth,PoseAction.faceWidth,PoseAction.faceEars,
                     PoseAction.faceHeight,PoseAction.headLess,PoseAction.headValue,PoseAction.headMore,
                     PoseAction.headFace,PoseAction.headRemove])
        {
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 38 ||
                !desk.canPose(a) || desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a) return 562;
            last = b.right;
        }
        desk.headAction(PoseAction.headLess,true);
        desk.headAction(PoseAction.headLess,true);
        if (desk.pose.pose.headGuide.features.settings[0] != 51 || desk.canPose(PoseAction.headLess)) return 563;
        desk.headAction(PoseAction.headMore,true);
        desk.headAction(PoseAction.headValue,false);
        desk.headAction(PoseAction.headMore,false);
        desk.headAction(PoseAction.faceWidth,false);
        desk.headAction(PoseAction.headMore,true);
        desk.headAction(PoseAction.faceEars,false);
        desk.headAction(PoseAction.headMore,false);
        desk.headAction(PoseAction.faceHeight,false);
        desk.headAction(PoseAction.headMore,true);
        const withMarks = desk.pose.pose;
        if (withMarks.headGuide.features.settings != [61,84,42,60,32] || withMarks.joints != angled.joints ||
            withMarks.ground != angled.ground || withMarks.forms != angled.forms ||
            withMarks.headGuide.settings != angled.headGuide.settings) return 564;
        desk.headAction(PoseAction.headFace,false);
        if (desk.adjustingFeatures || !desk.adjustingHead || desk.canPose(PoseAction.faceWidth)) return 565;
        desk.headAction(PoseAction.headLevel,false);
        desk.headAction(PoseAction.headMore,true);
        if (desk.pose.pose.headGuide.settings[HeadField.eyeLevel] != 57 || desk.canPose(PoseAction.headMore) ||
            !desk.pose.history(false) || desk.pose.pose != withMarks) return 566;
        // Check pitch in both directions without changing the existing turn,
        // tilt, face proportions, torso camera or support.
        const levelCount = desk.pose.undoCount();
        foreach (up; [true,false])
        {
            desk.headAction(PoseAction.headPitch,false);
            const action = up ? PoseAction.headMore : PoseAction.headLess;
            desk.headAction(action,false);
            if (desk.pose.pose.headGuide.pitch != (up ? 1 : -1)) return 574;
            foreach (i; 0 .. 4) desk.headAction(action,true);
            const pitched = desk.pose.pose;
            if (pitched.headGuide.pitch != (up ? 40 : -40) || desk.canPose(action) ||
                pitched.headGuide.features != withMarks.headGuide.features ||
                pitched.forms != withMarks.forms || pitched.joints != withMarks.joints ||
                pitched.ground != withMarks.ground) return 575;
            const h = pitched.projectHead(desk.view.page);
            const control = desk.poseButton(PoseAction.headPitch);
            if (!renderer.paint(null,size,desk) || pixel(bar) != 0x16916d ||
                pixel(Point(control.left+6,control.top+15)) != 0xadd6ff ||
                pixel(desk.view.screen(h.nose)) != 0xb14b10) return 576;
            foreach (right; [false,true])
                if (pixel(desk.view.screen(h.eye(right))) != 0x00536b) return 577;
            desk.headAction(PoseAction.front,false);
            if (desk.pose.pose.headGuide.settings != [0,0,0,47,60] ||
                desk.pose.pose.headGuide.features != withMarks.headGuide.features ||
                !desk.pose.history(false) || desk.pose.pose != pitched) return 578;
            while (desk.pose.undoCount() > levelCount) if (!desk.pose.history(false)) return 579;
            if (desk.pose.pose != withMarks) return 580;
        }
        foreach (neutral; [false,true])
        {
            if (neutral) desk.headAction(PoseAction.front,false);
            const h = desk.pose.pose.projectHead(desk.view.page);
            if (!renderer.paint(null,size,desk) || pixel(bar) != 0x16916d ||
                pixel(desk.view.screen(h.nose)) != 0xb14b10 ||
                pixel(desk.view.screen(h.mouth)) != 0x92345e) return 567;
            foreach (right; [false,true])
            {
                if (!h.farEar(right) && pixel(desk.view.screen(h.ear(right))) != 0x12634f) return 568;
                if (pixel(desk.view.screen(h.eye(right))) != 0x00536b) return 569;
            }
        }
        if (!desk.pose.history(false) || desk.pose.pose != withMarks) return 570;
        desk.headAction(PoseAction.headFace,false);
        desk.headAction(PoseAction.headRemove,false);
        if (desk.adjustingFeatures || !desk.adjustingHead || desk.pose.pose != angled ||
            !desk.pose.history(false) || desk.pose.pose != withMarks) return 571;
        while (desk.pose.undoCount() > beforeMarks) if (!desk.pose.history(false)) return 572;
        if (desk.pose.pose != angled || desk.adjustingFeatures || !desk.adjustingHead) return 573;
        desk.headAction(PoseAction.front,false);
        if (desk.pose.pose.headGuide.settings != [0,0,0,47,60] ||
            !desk.pose.history(false) || desk.pose.pose != angled) return 556;
        desk.headAction(PoseAction.head,false);
        if (desk.adjustingHead || desk.pose.pose != angled || !desk.canPose(PoseAction.forms)) return 557;
        desk.headAction(PoseAction.head,false);
        desk.headAction(PoseAction.headRemove,false);
        if (desk.adjustingHead || desk.pose.pose != volumes || !desk.pose.history(false) ||
            desk.pose.pose != angled) return 558;
        foreach (i; 0 .. 7) if (!desk.pose.history(false)) return 559;
        if (desk.pose.pose != volumes || desk.pose.undoCount() != 5) return 560;
        const palmKey = desk.poseButton(PoseAction.palms);
        if (formKey.right > palmKey.left || desk.poseHit(Point(palmKey.left+8,palmKey.top+15)) != PoseAction.palms)
            return 581;
        desk.palmAction(PoseAction.palms,false);
        if (!desk.adjustingPalms || desk.pose.undoCount() != 6) return 582;
        const baselinePalms = desk.pose.pose;
        const originalHandView = desk.view;
        desk.palmAction(PoseAction.palmDetail,false);
        if (!desk.adjustingShape || desk.shapeAxes || desk.palmSetting!=14 || desk.pose.undoCount()!=7) return 650;
        desk.palmAction(PoseAction.palmLeft,false);
        desk.palmAction(PoseAction.palmMore,true);
        desk.palmAction(PoseAction.palmValue,false);
        desk.palmAction(PoseAction.palmLess,true);
        desk.palmAction(PoseAction.palmTips,false);
        desk.palmAction(PoseAction.palmMore,false);
        desk.palmAction(PoseAction.palmRight,false);
        desk.palmAction(PoseAction.palmWrist,false);
        desk.palmAction(PoseAction.palmLess,false);
        const shaped = desk.pose.pose;
        if (shaped.palms.bases.fingers.thumbs.shape.settings[0] != [24,58,24,24,20,22,19,16] ||
            shaped.palms.bases.fingers.thumbs.shape.settings[1] != [14,68,24,24,20,21,19,15]) return 651;
        foreach (side; 0 .. 2)
        {
            const hand = shaped.projectPalm(side,desk.view.page);
            desk.view.fitted = false;
            // Sample the middle of a physical pixel. A tip exactly on
            // the corner of four pixels is antialiased at 96 DPI.
            desk.view.zoom = 3*desk.view.pixelRatio;
            const mid = desk.view.midpoint();
            double shift(double value)
            {
                const px = value*desk.view.pixelRatio;
                return (px-cast(int)px-0.5)/desk.view.zoom;
            }
            desk.view.center = Point(hand.tips[0].x+shift(mid.x),hand.tips[0].y+shift(mid.y));
            if (!hand.hasShape || !renderer.paint(null,size,desk)) return 652;
            if (pixel(desk.view.screen(hand.tips[0])) != (side ? 0x3256a3 : 0x9c4920)) return 653;
        }
        desk.view = originalHandView;
        desk.palmAction(PoseAction.palmDetail,false);
        if (!desk.shapeAxes || !renderer.paint(null,size,desk) || desk.pose.pose!=shaped) return 654;
        desk.palmAction(PoseAction.palmBases,false);
        desk.palmAction(PoseAction.palmRemove,false);
        if (desk.adjustingShape || !desk.adjustingPalms || !desk.pose.pose.palms.bases.fingers.thumbs.present ||
            !desk.pose.history(false) || desk.pose.pose != shaped) return 655;
        while (desk.pose.undoCount()>6) if (!desk.pose.history(false)) return 656;
        if (desk.pose.pose!=baselinePalms) return 657;
        desk.palmAction(PoseAction.quickThumb,false);
        if (!desk.adjustingThumb || !desk.pose.history(false) || desk.pose.pose!=baselinePalms) return 658;
        desk.palmAction(PoseAction.palms,false);
        desk.palmAction(PoseAction.palms,false);
        last = 0;
        foreach (n; cast(int)PoseAction.palmDone .. cast(int)desk.lastPalmButton+1)
        {
            const a = cast(PoseAction)n;
            const b = desk.poseButton(a);
            if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 38 ||
                !desk.canPose(a) || desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a) return 583;
            last = b.right;
        }
        desk.palmAction(PoseAction.palmLeft,false);
        desk.palmAction(PoseAction.palmMore,true);
        desk.palmAction(PoseAction.palmValue,false);
        desk.palmAction(PoseAction.palmLess,false);
        desk.palmAction(PoseAction.palmRight,false);
        desk.palmAction(PoseAction.palmLength,false);
        desk.palmAction(PoseAction.palmMore,false);
        desk.palmAction(PoseAction.palmWrist,false);
        desk.palmAction(PoseAction.palmLess,true);
        const hands = desk.pose.pose;
        if (hands.palms.settings[0] != [10,33,42,64] || hands.palms.settings[1] != [0,34,43,54] ||
            desk.pose.selected != Joint.rightWrist || hands.joints != volumes.joints ||
            hands.forms != volumes.forms || hands.ground != volumes.ground ||
            !renderer.paint(null,size,desk) || pixel(bar) != 0x16916d) return 584;
        foreach (side; 0 .. 2)
        {
            const pHand = hands.projectPalm(side,desk.view.page);
            if (!pHand.present || pixel(desk.view.screen(pHand.knuckles)) != (side ? 0x3256a3 : 0x9c4920))
                return 585;
        }
        desk.palmAction(PoseAction.palmBases,false);
        if (!desk.adjustingBases || desk.baseField || desk.palmSetting != 12 ||
            desk.pose.undoCount() != 11 || !renderer.paint(null,size,desk)) return 601;
        const withBases = desk.pose.pose;
        const fitHands = desk.view;
        foreach (side; 0 .. 2)
        {
            const hand = withBases.projectPalm(side,desk.view.page);
            desk.view.center = hand.knuckles;
            desk.view.fitted = false;
            desk.view.zoom = 2*desk.view.pixelRatio;
            if (!hand.hasBases || !renderer.paint(null,size,desk)) return 602;
            foreach (i,base; hand.bases)
                if (pixel(desk.view.screen(base)) != (i ? 0x00536b : 0xb14b10)) return 603;
        }
        desk.view = fitHands;
        desk.palmAction(PoseAction.palmMore,true);
        desk.palmAction(PoseAction.palmMore,true);
        if (desk.palmSetting != 28 || desk.canPose(PoseAction.palmMore)) return 604;
        desk.palmAction(PoseAction.palmValue,false);
        if (desk.palmSetting != 38 || desk.canPose(PoseAction.palmLess)) return 605;
        desk.palmAction(PoseAction.palmLeft,false);
        desk.palmAction(PoseAction.palmLess,false);
        desk.palmAction(PoseAction.palmBases,false);
        desk.palmAction(PoseAction.palmWrist,false);
        desk.palmAction(PoseAction.palmMore,true);
        const spaced = desk.pose.pose;
        if (spaced.palms.bases.settings[0] != [12,37,64,95,1] ||
            spaced.palms.bases.settings[1] != [28,38,64,88,0] ||
            spaced.palms.settings != hands.palms.settings || spaced.joints != hands.joints ||
            spaced.forms != hands.forms || spaced.ground != hands.ground) return 606;
        desk.palmAction(PoseAction.palmDone,false);
        if (!desk.adjustingPalms || desk.adjustingBases || desk.pose.pose != spaced) return 607;
        desk.palmAction(PoseAction.palmBases,false);
        if (!desk.adjustingBases || desk.pose.pose != spaced) return 608;
        const beforeTips = desk.pose.undoCount();
        desk.palmAction(PoseAction.palmTips,false);
        if (!desk.adjustingTips || desk.spreadField || desk.palmSetting != 82 ||
            desk.pose.undoCount() != beforeTips+1) return 614;
        desk.palmAction(PoseAction.palmMore,true);
        desk.palmAction(PoseAction.palmTips,false);
        if (!desk.spreadField || desk.palmSetting != -7) return 615;
        desk.palmAction(PoseAction.palmLess,true);
        desk.palmAction(PoseAction.palmRight,false);
        desk.palmAction(PoseAction.palmMore,true);
        // At +4 degrees both lines stay apart. At +5 the index passes
        // the middle tip. The second large step must stop at +4.
        desk.palmAction(PoseAction.palmMore,true);
        if (desk.palmSetting != 4 || desk.canPose(PoseAction.palmMore)) return 616;
        desk.palmAction(PoseAction.palmBases,false);
        desk.palmAction(PoseAction.palmValue,false);
        desk.palmAction(PoseAction.palmMore,false);
        const extended = desk.pose.pose;
        if (extended.palms.bases.fingers.settings[0] != [92,92,85,66,-17,-1,4,12] ||
            extended.palms.bases.fingers.settings[1] != [82,93,85,66,4,-1,4,12] ||
            extended.palms.bases.settings != spaced.palms.bases.settings ||
            extended.palms.settings != spaced.palms.settings || extended.joints != spaced.joints ||
            extended.forms != spaced.forms || extended.ground != spaced.ground) return 617;
        foreach (side; 0 .. 2)
        {
            const hand = extended.projectPalm(side,desk.view.page);
            desk.view.center = hand.knuckles;
            desk.view.fitted = false;
            desk.view.zoom = 2*desk.view.pixelRatio;
            if (!hand.hasFingers || !renderer.paint(null,size,desk)) return 618;
            foreach (i,tip; hand.tips)
            {
                const b = hand.bases[i];
                const mid = Point((b.x+tip.x)/2,(b.y+tip.y)/2);
                if (pixel(desk.view.screen(mid)) == 0xffffff) return 619;
            }
        }
        desk.view = fitHands;
        const beforeBends = desk.pose.undoCount();
        foreach (panel; 0 .. 2)
        {
            last = 0;
            foreach (n; cast(int)PoseAction.palmDone .. cast(int)desk.lastPalmButton+1)
            {
                const a = cast(PoseAction)n;
                const b = desk.poseButton(a);
                if (b.left < last || b.right > desk.windowWidth || b.right-b.left < 24 ||
                    desk.poseHit(Point((b.left+b.right)/2,b.top+15)) != a) return 627;
                last = b.right;
            }
            if (!panel) desk.palmAction(PoseAction.palmDetail,false);
        }
        if (!desk.adjustingBends || desk.farField || desk.palmSetting ||
            desk.pose.undoCount() != beforeBends+1) return 628;
        desk.palmAction(PoseAction.palmLeft,false);
        desk.palmAction(PoseAction.palmAngle,false);
        desk.palmAction(PoseAction.palmLess,true);
        desk.palmAction(PoseAction.palmTips,false);
        desk.palmAction(PoseAction.palmLess,true);
        desk.palmAction(PoseAction.palmRight,false);
        desk.palmAction(PoseAction.palmWrist,false);
        desk.palmAction(PoseAction.palmMore,true);
        desk.palmAction(PoseAction.palmBases,false);
        desk.palmAction(PoseAction.palmMore,true);
        const articulated = desk.pose.pose;
        if (articulated.palms.bases.fingers.bends.settings[0] != [-10,0,0,0,-10,0,0,0] ||
            articulated.palms.bases.fingers.bends.settings[1] != [0,0,0,10,0,0,0,10] ||
            articulated.palms.bases.fingers.settings != extended.palms.bases.fingers.settings ||
            articulated.palms.bases.settings != extended.palms.bases.settings ||
            articulated.joints != extended.joints || articulated.forms != extended.forms ||
            articulated.ground != extended.ground) return 629;
        foreach (side; 0 .. 2)
        {
            const hand = articulated.projectPalm(side,desk.view.page);
            desk.view.center = hand.nearJoint[1];
            desk.view.fitted = false;
            desk.view.zoom = 3*desk.view.pixelRatio;
            if (!hand.hasBends || !renderer.paint(null,size,desk)) return 630;
            foreach (i; 0 .. 4)
            {
                if (pixel(desk.view.screen(hand.nearJoint[i])) != 0x12634f) return 631;
                if (pixel(desk.view.screen(hand.farJoint[i])) != 0x70409d) return 632;
            }
        }
        desk.view = fitHands;
        desk.palmAction(PoseAction.palmDone,false);
        if (!desk.adjustingTips || desk.adjustingBends || desk.pose.pose != articulated) return 633;
        desk.palmAction(PoseAction.palmDetail,false);
        desk.palmAction(PoseAction.palmRemove,false);
        if (!desk.adjustingTips || desk.adjustingBends || desk.pose.pose != extended ||
            !desk.pose.history(false) || desk.pose.pose != articulated) return 634;
        while (desk.pose.undoCount() > beforeBends) if (!desk.pose.history(false)) return 635;
        if (desk.pose.pose != extended) return 636;
        desk.view = fitHands;
        desk.palmAction(PoseAction.palmDone,false);
        if (!desk.adjustingBases || desk.adjustingTips || desk.pose.pose != extended) return 620;
        const beforeThumb = desk.pose.undoCount();
        const extra = desk.poseButton(PoseAction.palmDetail);
        if (extra.right > desk.windowWidth || extra.left < desk.poseButton(PoseAction.palmRemove).right ||
            desk.poseHit(Point((extra.left+extra.right)/2,extra.top+15)) != PoseAction.palmDetail) return 640;
        desk.palmAction(PoseAction.palmDetail,false);
        if (!desk.adjustingThumb || desk.palmSetting != 45) return 641;
        desk.palmAction(PoseAction.palmLeft,false);
        desk.palmAction(PoseAction.palmMore,true);
        desk.palmAction(PoseAction.palmValue,false);
        desk.palmAction(PoseAction.palmMore,true);
        desk.palmAction(PoseAction.palmLength,false);
        desk.palmAction(PoseAction.palmLess,true);
        desk.palmAction(PoseAction.palmRight,false);
        desk.palmAction(PoseAction.palmWrist,false);
        desk.palmAction(PoseAction.palmMore,true);
        const freeThumb = desk.pose.pose;
        if (freeThumb.palms.bases.fingers.thumbs.settings[0] != [55,115,-65,30,0] ||
            freeThumb.palms.bases.fingers.thumbs.settings[1] != [45,105,-55,40,0]) return 642;
        foreach (side; 0 .. 2)
        {
            const hand = freeThumb.projectPalm(side,desk.view.page);
            desk.view.center = hand.thumb.joint;
            desk.view.fitted = false;
            desk.view.zoom = 3*desk.view.pixelRatio;
            if (!hand.thumb.present || !renderer.paint(null,size,desk) ||
                pixel(desk.view.screen(hand.thumb.joint)) != 0x9b2861) return 643;
        }
        desk.view = fitHands;
        desk.palmAction(PoseAction.palmTips,false);
        if (desk.canPose(PoseAction.palmMore) || !desk.pose.pose.projectPalm(1,desk.view.page).thumb.pinching ||
            !renderer.paint(null,size,desk)) return 644;
        desk.palmAction(PoseAction.palmBases,false);
        if (desk.pose.pose != freeThumb) return 645;
        desk.palmAction(PoseAction.palmDone,false);
        if (desk.adjustingThumb || !desk.adjustingBases) return 646;
        desk.palmAction(PoseAction.palmDetail,false);
        desk.palmAction(PoseAction.palmRemove,false);
        if (desk.adjustingThumb || desk.pose.pose != extended || !desk.pose.history(false) || desk.pose.pose != freeThumb) return 647;
        while (desk.pose.undoCount() > beforeThumb) if (!desk.pose.history(false)) return 648;
        if (desk.pose.pose != extended) return 649;
        desk.palmAction(PoseAction.palmTips,false);
        desk.palmAction(PoseAction.palmRemove,false);
        if (desk.adjustingTips || !desk.adjustingBases || desk.pose.pose != spaced ||
            !desk.pose.history(false) || desk.pose.pose != extended) return 621;
        while (desk.pose.undoCount() > beforeTips) if (!desk.pose.history(false)) return 622;
        if (desk.pose.pose != spaced) return 623;
        desk.palmAction(PoseAction.palmRemove,false);
        if (!desk.adjustingPalms || desk.adjustingBases || desk.pose.pose != hands ||
            !desk.pose.history(false) || desk.pose.pose != spaced) return 609;
        while (desk.pose.undoCount() > 10) if (!desk.pose.history(false)) return 610;
        desk.palmAction(PoseAction.palmDone,false);
        if (desk.adjustingPalms || desk.pose.pose != hands || desk.pose.undoCount() != 10) return 586;
        desk.palmAction(PoseAction.palms,false);
        desk.palmAction(PoseAction.palmRemove,false);
        if (desk.adjustingPalms || desk.pose.pose != volumes ||
            !desk.pose.history(false) || desk.pose.pose != hands) return 587;
        while (desk.pose.undoCount() > 5) if (!desk.pose.history(false)) return 588;
        if (desk.pose.pose != volumes) return 589;
        desk.pose.selected = jointCount+1;
        desk.formAction(PoseAction.forms,false);
        desk.formAction(PoseAction.clearForms,false);
        if (desk.adjustingForms || desk.pose.pose != grounded || !renderer.paint(null,size,desk)) return 536;
        if (pixel(sample[0]) == marked[0]) return 539;
        if (pixel(sample[1]) == marked[1]) return 540;
        if (!desk.pose.history(false) || desk.pose.pose != volumes) return 541;
        foreach (i; 0 .. 4) if (!desk.pose.history(false)) return 537;
        if (desk.pose.pose != grounded || desk.pose.undoCount() != 1) return 538;
        desk.footAction(PoseAction.lift);
        if (!renderer.paint(null,size,desk) || pixel(bar) == 0x16916d ||
            desk.pose.pose.ground.support.feet[0] != Contact.air) return 514;
        desk.footAction(PoseAction.plant);
        if (desk.pose.pose != grounded || !desk.pose.grabJoint(desk.view,toe,true)) return 515;
        desk.pose.slide(desk.view,Point(toe.x,toe.y-12));
        if (desk.pose.rejected || desk.pose.pose.ground.support.feet[0] != Contact.air ||
            desk.pose.pose.joints != source.joints) return 516;
        desk.pose.finish(true);
        if (desk.pose.pose != grounded || !desk.pose.grabJoint(desk.view,toe,false)) return 517;
        desk.pose.slide(desk.view,Point(toe.x,toe.y-12));
        if (desk.pose.pose.ground.support.feet[0] != Contact.heel) return 518;
        desk.pose.slide(desk.view,Point(toe.x,toe.y-2));
        desk.pose.finish(false);
        if (desk.pose.pose != grounded || !desk.pose.grabJoint(desk.view,floor,false)) return 519;
        desk.pose.slide(desk.view,Point(floor.x-20,floor.y-8));
        if (desk.pose.rejected || desk.pose.pose.ground.support.feet[0] != Contact.below ||
            desk.pose.pose.ground.marks != grounded.ground.marks) return 520;
        desk.pose.finish(false);
        if (desk.pose.undoCount() != 4 || !desk.pose.history(false) || desk.pose.pose != grounded) return 521;
        foreach (i; 0 .. 3) if (!desk.pose.history(false)) return 522;
        if (desk.pose.pose != source || desk.footSelected || !renderer.paint(null,size,desk) ||
            pixel(bar) == 0x16916d) return 523;
        desk.view.pan(35,21);
        desk.endPose(true);
        if (desk.view != prior || !desk.tracePose() || !renderer.paint(null,size,desk)) return 487;
        const old = desk.view.screen(source.joints[index].pixels(desk.view.page));
        if (pixel(old) == 0xffffff) return 488;
        if (!desk.startPose()) return 489;
        desk.endPose(false);
        if (desk.tracePose() || !renderer.paint(null,size,desk) || pixel(old) != 0xffffff ||
            desk.editor.revision() != original || desk.editor.dirty() || desk.editor.canUndo()) return 490;
        // Compare a trace with and without the marks at identical zoom.
        // On this pitched head the left ear is visible, the right is behind.
        Pose trial = source;
        trial.headGuide.present = true;
        trial.headGuide.settings = [0,35,20,48,50];
        trial.headGuide.features.present = true;
        const h = trial.projectHead(desk.view.page);
        if (!h.earMark(false).visible || h.earMark(true).visible) return 581;
        desk.view.center = h.center;
        desk.view.fitted = false;
        desk.view.zoom = 2*desk.view.pixelRatio;
        const nearPoint = desk.view.screen(h.ear(false));
        const farPoint = desk.view.screen(h.ear(true));
        desk.pose.load(trial);
        if (!desk.tracePose() || !renderer.paint(null,size,desk)) return 582;
        const onNear = pixel(nearPoint), onFar = pixel(farPoint);
        trial.headGuide.features = FaceMarks.init;
        desk.pose.load(trial);
        if (!renderer.paint(null,size,desk) || onNear == pixel(nearPoint) || onFar != pixel(farPoint)) return 583;
        foreach (side; 0 .. 2)
        {
            const hand = withBases.projectPalm(side,desk.view.page);
            desk.view.center = hand.knuckles;
            desk.pose.load(withBases);
            if (!desk.tracePose() || !renderer.paint(null,size,desk)) return 611;
            uint[4] traced;
            foreach (i,base; hand.bases) traced[i] = pixel(desk.view.screen(base));
            desk.pose.load(hands);
            if (!renderer.paint(null,size,desk)) return 612;
            foreach (i,base; hand.bases)
                if (traced[i] == pixel(desk.view.screen(base))) return 613;
            const fingers = extended.projectPalm(side,desk.view.page);
            desk.view.center = fingers.knuckles;
            desk.pose.load(extended);
            if (!renderer.paint(null,size,desk)) return 624;
            foreach (i,tip; fingers.tips) traced[i] = pixel(desk.view.screen(tip));
            desk.pose.load(spaced);
            if (!renderer.paint(null,size,desk)) return 625;
            foreach (i,tip; fingers.tips)
                if (traced[i] == pixel(desk.view.screen(tip))) return 626;
            const bent = articulated.projectPalm(side,desk.view.page);
            desk.view.center = bent.nearJoint[1];
            desk.view.zoom = 3*desk.view.pixelRatio;
            desk.pose.load(articulated);
            if (!renderer.paint(null,size,desk)) return 637;
            uint[4] farPixels;
            foreach (i; 0 .. 4)
            {
                traced[i] = pixel(desk.view.screen(bent.nearJoint[i]));
                farPixels[i] = pixel(desk.view.screen(bent.farJoint[i]));
            }
            desk.pose.load(extended);
            if (!renderer.paint(null,size,desk)) return 638;
            foreach (i; 0 .. 4)
                if (traced[i] == pixel(desk.view.screen(bent.nearJoint[i])) ||
                    farPixels[i] == pixel(desk.view.screen(bent.farJoint[i]))) return 639;
        }
        desk.view = prior;
        desk.pose.load(source);
        desk.pose.close(false);
    }
    // Longest warning on a fully folded right arm must fit the label.
    {
        CanvasProbe probe;
        scope(exit) { renderer.discard(); probe.close(); }
        const size = Pixels(618,640);
        desk.resize(size.w,size.h,96);
        Pose folded = desk.pose.pose;
        folded.joints[Joint.rightWrist] = folded.joints[Joint.rightShoulder];
        desk.pose.load(folded);
        if (!desk.startPose() || !desk.pose.setBend(1,Bend(1,15))) return 509;
        desk.pose.selected = Joint.rightElbow;
        if (!renderer.attachProbe(probe,size) || !renderer.paint(null,size,desk)) return 510;
        desk.endPose(false);
    }
    desk.resetDrawingView();
    if (desk.pose.pose.present) return 491;
    return 0;
}

private int runTests()
{
    scope(exit) renderer.close();
    if (!renderer.initialize()) return 20;
    if (const result = poseWorkspace()) return result;
    if (const result = bindingChecks()) return result;
    if (const result = storageChecks()) return result;
    if (const result = overlapChecks()) return result;
    if (const result = clipboardChecks()) return result;
    if (const result = transferChecks()) return result;
    if (const result = clipboardPaint()) return result;
    ui.editor.load(null);
    ui.resize(1264,820,96);
    if (ui.enabled(Action.symmetry) || ui.enabled(Action.symmetryGuide)) return 1;
    ui.activate(Action.pencil);
    foreach (uint dpi; [96u,144u,192u])
    foreach (uint width; [618u,790u,900u,1190u,1264u])
    {
        ui.resize(width*dpi/96,510*dpi/96,dpi);
        foreach (pass; 0 .. 2)
        {
            if (!reachable(Action.symmetry) || !reachable(Action.symmetryGuide)) return 2;
            ui.activate(Action.symmetryGuide);
            if (!ui.placingAxis || !ui.mirroring || ui.showSymmetry() || ui.enabled(Action.symmetry) ||
                ui.enabled(Action.pencil) || !ui.enabled(Action.fit)) return 3;
            foreach (action; [Action.verticalAxis,Action.horizontalAxis,Action.centerAxis,
                             Action.applyMirror,Action.cancelMirror])
                if (!reachable(action)) return 4;
            if (!reachable(Action.radialAxis) || ui.enabled(Action.fewerSectors)) return 21;
            if (!reachable(Action.kaleidoscopeAxis)) return 36;
            auto edge = ui.button(Action.verticalAxis).right;
            foreach (action; [Action.horizontalAxis,Action.radialAxis,Action.kaleidoscopeAxis,
                             Action.centerAxis,Action.cancelMirror,Action.applyMirror])
            {
                const b = ui.button(action);
                if (b.left < edge) return 37;
                edge = b.right;
            }
            ui.activate(Action.kaleidoscopeAxis);
            if (!ui.kaleidoscope || ui.sectors != 8 || !reachable(Action.moreSectors) ||
                !reachable(Action.fewerSectors) || !ui.stagedGuide().valid()) return 38;
            foreach (i; 0 .. 10) ui.activate(Action.moreSectors);
            if (ui.sectors != 16 || ui.enabled(Action.moreSectors)) return 39;
            foreach (i; 0 .. 10) ui.activate(Action.fewerSectors);
            if (ui.sectors != 4 || ui.enabled(Action.fewerSectors)) return 40;
            ui.activate(Action.verticalAxis);
            if (ui.kaleidoscope || ui.placingRadial()) return 41;
            ui.activate(Action.radialAxis);
            if (!ui.placingRadial() || ui.sectors != 6 || !reachable(Action.fewerSectors) ||
                !reachable(Action.moreSectors) || !reachable(Action.centerAxis) ||
                !reachable(Action.cancelMirror) || !reachable(Action.applyMirror)) return 22;
            ui.moveGuide(Point(350.3,224.7));
            ui.nudgeGuide(10);
            ui.nudgeGuide(-1,true);
            if (ui.radialCenter != Point(360,224)) return 23;
            ui.moveGuide(Point(-7,1100));
            if (ui.radialCenter != Point(0,1000)) return 24;
            ui.activate(Action.centerAxis);
            if (ui.radialCenter != Sheet.middle) return 25;
            foreach (i; 0 .. 20) ui.activate(Action.moreSectors);
            if (ui.sectors != 16 || ui.enabled(Action.moreSectors)) return 26;
            foreach (i; 0 .. 20) ui.activate(Action.fewerSectors);
            if (ui.sectors != 2 || ui.enabled(Action.fewerSectors)) return 27;
            ui.activate(Action.kaleidoscopeAxis);
            if (!ui.kaleidoscope || ui.sectors != 4) return 42;
            ui.activate(Action.radialAxis);
            if (ui.kaleidoscope || ui.sectors != 4) return 43;
            ui.activate(Action.horizontalAxis);
            if (ui.placingRadial() || ui.enabled(Action.moreSectors)) return 28;
            ui.moveGuide(Point(128,327.6));
            ui.nudgeGuide(10);
            if (ui.guide != MirrorAxis(true,338)) return 5;
            ui.activate(Action.centerAxis);
            if (ui.guide != MirrorAxis(true,500)) return 6;
            ui.activate(Action.cancelMirror);
            if (ui.placingAxis || ui.mirroring || ui.editor.symmetryOn() ||
                ui.editor.symmetryAxis() != MirrorAxis.init || ui.editor.dirty()) return 7;
            ui.toggleLibrary();
        }
    }

    ui.resize(1264,820,96);
    ui.activate(Action.symmetry);
    if (!ui.editor.symmetryOn() || ui.editor.canUndo()) return 8;
    ui.activate(Action.symmetryGuide);
    ui.activate(Action.horizontalAxis);
    ui.moveGuide(Point(790,480));
    ui.activate(Action.applyMirror);
    if (ui.editor.symmetryAxis() != MirrorAxis(true,480) || !ui.editor.symmetryOn() ||
        ui.mirroring || ui.placingAxis || ui.editor.canUndo()) return 9;
    ui.togglePreview();
    if (ui.showSymmetry() || ui.enabled(Action.symmetryGuide)) return 10;
    ui.togglePreview();
    if (!ui.showSymmetry() || !ui.editor.symmetryOn()) return 11;
    auto v = ui.view;
    if (!ui.editor.begin(v,v.screen(Point(380,200))) || ui.enabled(Action.symmetry)) return 12;
    ui.editor.move(v,v.screen(Point(635,295)));
    if (ui.editor.scene().length != 2 || ui.editor.count) return 13;
    ui.editor.finish();
    if (ui.editor.count != 2 || ui.editor.symmetryAxis() != MirrorAxis(true,480)) return 14;
    ui.activate(Action.symmetry);
    ui.activate(Action.edit);
    if (ui.showSymmetry() || ui.editor.symmetryOn() || !ui.editor.selectId(1)) return 15;
    // The existing mirror-copy dialog must keep its own independent guide.
    ui.startMirror(false);
    if (!ui.mirroring || ui.placingAxis || !ui.fitsMirror || ui.guide != MirrorAxis.init) return 16;
    ui.finishMirror(true);
    if (ui.editor.count != 3 || ui.mirroring || ui.editor.symmetryAxis() != MirrorAxis(true,480)) return 17;
    ui.activate(Action.undo);
    if (ui.editor.count != 2) return 18;
    ui.activate(Action.undo);
    if (ui.editor.count || ui.editor.dirty()) return 19;
    ui.activate(Action.pencil);
    ui.activate(Action.symmetryGuide);
    ui.activate(Action.radialAxis);
    ui.activate(Action.moreSectors);
    ui.moveGuide(Point(725,425));
    ui.activate(Action.applyMirror);
    const chosen = ui.editor.symmetryGuide();
    if (!ui.editor.symmetryOn() || chosen.sectors != 7 || chosen.pivot != Point(725,425) ||
        ui.placingAxis || ui.mirroring || ui.editor.dirty()) return 29;
    ui.activate(Action.symmetryGuide);
    ui.moveGuide(Point(600,600));
    ui.activate(Action.fewerSectors);
    ui.activate(Action.cancelMirror);
    ui.activate(Action.symmetry);
    if (ui.editor.symmetryOn()) return 30;
    ui.activate(Action.symmetry);
    if (!ui.editor.symmetryOn() || ui.editor.symmetryGuide() != chosen) return 31;
    if (!ui.editor.begin(v,v.screen(Point(725,425)))) return 32;
    ui.editor.move(v,v.screen(Point(745,225)));
    ui.editor.finish();
    if (ui.editor.count != 7) return 33;
    ui.activate(Action.edit);
    if (!ui.editor.selectId(ui.editor.strokes[0].id)) return 34;
    ui.startMirror(false);
    if (ui.placingRadial() || ui.enabled(Action.radialAxis) || ui.enabled(Action.moreSectors) ||
        !reachable(Action.centerAxis)) return 35;
    if (ui.enabled(Action.kaleidoscopeAxis) || ui.button(Action.kaleidoscopeAxis).right) return 44;
    ui.finishMirror(false);
    ui.activate(Action.pencil);
    ui.activate(Action.symmetryGuide);
    ui.activate(Action.kaleidoscopeAxis);
    if (!ui.kaleidoscope || ui.sectors != 8 || ui.radialCenter != chosen.pivot) return 45;
    ui.activate(Action.moreSectors);
    ui.moveGuide(Point(640,390));
    ui.activate(Action.applyMirror);
    const folded = ui.editor.symmetryGuide();
    if (!folded.kaleidoscope || folded.sectors != 10 || folded.pivot != Point(640,390)) return 46;
    ui.activate(Action.symmetryGuide);
    if (!ui.kaleidoscope || ui.stagedGuide() != folded) return 47;
    ui.activate(Action.radialAxis);
    ui.activate(Action.cancelMirror);
    ui.activate(Action.symmetry);
    ui.activate(Action.symmetry);
    if (!ui.editor.symmetryOn() || ui.editor.symmetryGuide() != folded) return 48;
    ui.editor.load(null);
    if (ui.editor.symmetryOn() || ui.editor.symmetryGuide().kaleidoscope) return 49;
    ui.showList(true);
    foreach (uint dpi; [96u,144u,192u])
    foreach (uint width; [618u,790u,900u,1190u,1264u])
    {
        const drag = dragChecks(dpi,width);
        if (drag) return drag;
        ui.resize(width*dpi/96,640*dpi/96,dpi);
        if (!reachable(Action.layerTab) || !reachable(Action.groupTab) || !reachable(Action.objectTab)) return 50;
        ui.activate(Action.layerTab);
        if (!ui.list.layers || !reachable(Action.layerAdd) || !reachable(Action.layerRename) ||
            ui.enabled(Action.layerRemove) || ui.enabled(Action.layerMove)) return 51;
        ui.activate(Action.layerAdd);
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 2 || ui.editor.activeLayer != 2 || ui.list.visible(0) != 1 ||
            !reachable(Action.layerRemove) || !reachable(Action.layerLower)) return 52;
        if (!reachable(Action.blendNormal) || !reachable(Action.blendMultiply) || !reachable(Action.blendScreen) ||
            ui.enabled(Action.cycleBlend) || ui.button(Action.blendScreen).bottom >= ui.button(Action.layerOpacity).top)
            return 63;
        if (!reachable(Action.layerMask) || ui.button(Action.layerMask).right >= ui.button(Action.layerClip).left ||
            ui.button(Action.search).right >= ui.button(Action.layerMask).left) return 76;
        ui.activate(Action.layerMask);
        if (!ui.editor.onMask() || !reachable(Action.maskHide) || !reachable(Action.maskReveal) ||
            !reachable(Action.maskBypass) || ui.enabled(Action.blendScreen) || ui.enabled(Action.layerRaise) ||
            !reachable(Action.releaseMask)) return 77;
        ui.activate(Action.maskReveal);
        if (ui.editor.layers.effect(1) != Mask.reveal) return 78;
        ui.activate(Action.maskBypass);
        if (ui.editor.layers.effect(1) != Mask.none) return 79;
        ui.activate(Action.maskBypass);
        ui.activate(Action.maskHide);
        ui.activate(Action.layerMask);
        if (ui.editor.activeLayer != 2 || ui.editor.layers.effect(1) != Mask.hide) return 80;
        if (!reachable(Action.folders) || !ui.editor.changeLayer(LayerOp.folder,2,"Study"w) ||
            !ui.editor.includeNeighbor(false) || ui.editor.includeNeighbor(true) ||
            ui.editor.includeNeighbor(false)) return 86;
        ui.list.sync(ui.editor,ui.view.height,true);
        const folder = ui.list.visible(0);
        const rowPoint = Point(ui.windowWidth-30,header+ui.list.firstY(ui.view.height)+17);
        if (!ui.list.isFolder(folder) || ui.rowAt(rowPoint) != folder || ui.stateColumn(rowPoint) != Column.name ||
            ui.list.count != 4 || !ui.list.choose(ui.editor,folder)) return 87;
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 1 || ui.list.visible(0) != folder || ui.editor.activeLayer != 2 ||
            !ui.list.step(ui.editor,1) || !ui.editor.layers.rows[1].collapsed) return 88;
        const eyePoint = Point(ui.windowWidth-57,rowPoint.y);
        if (ui.stateColumn(eyePoint) != Column.visibility || !ui.editor.toggleFolderEye(0) ||
            ui.editor.layers.writable(2) || ui.editor.layers.writable(3) ||
            !ui.editor.layers.rows[1].collapsed || !ui.editor.toggleFolderEye(2) ||
            !ui.editor.layers.writable(3)) return 94;
        if (!ui.editor.changeLayer(LayerOp.add,4,"Above"w) || !ui.editor.chooseLayer(3)) return 95;
        ui.list.sync(ui.editor,ui.view.height,true);
        if (ui.list.count != 2 || !ui.list.foldedActive(ui.editor) || !reachable(Action.layerRaise) ||
            ui.enabled(Action.layerLower)) return 96;
        if (!reachable(Action.layerDuplicate)) return 119;
        ui.activate(Action.layerDuplicate);
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 3 || ui.editor.activeLayer != 7 || ui.editor.layers.maskFor(5) != 6 ||
            !ui.list.foldedActive(ui.editor) || ui.editor.layers.rows[4].folderLabel() != "Study copy"w) return 120;
        ui.editor.undo();
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 2 || ui.editor.activeLayer != 3) return 121;
        ui.activate(Action.layerRaise);
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.editor.layers.rows[0].id != 4 || ui.editor.layers.maskFor(3) != 2 ||
            ui.editor.activeLayer != 3 || ui.enabled(Action.layerRaise) || !reachable(Action.layerLower)) return 97;
        ui.activate(Action.layerLower);
        if (ui.editor.layers.rows[3].id != 4 || ui.editor.layers.maskFor(2) != 2 ||
            !ui.editor.changeLayer(LayerOp.remove,4) || !ui.editor.chooseLayer(2)) return 98;
        ui.list.setQuery("study"w);
        if (ui.list.foldedActive(ui.editor)) return 99;
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 3 || ui.list.visible(0) != 2 || !ui.list.choose(ui.editor,2) ||
            ui.editor.folderOwner() != 1 || !ui.editor.onMask()) return 89;
        ui.list.setQuery("layer 1"w);
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 1 || ui.list.visible(0) != 0) return 90;
        ui.list.reset();
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 1 || !ui.list.choose(ui.editor,folder)) return 91;
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 4 || !ui.list.step(ui.editor,-1) || ui.editor.activeLayer != 1 ||
            !ui.editor.changeLayer(LayerOp.dissolve,1) || !ui.editor.chooseLayer(2)) return 92;
        ui.activate(Action.layerMask);
        ui.activate(Action.layerRemove);
        if (ui.editor.layers.masked() || ui.editor.activeLayer != 2) return 81;
        ui.activate(Action.blendScreen);
        if (ui.editor.layerMode() != Blend.screen) return 64;
        ui.activate(Action.blendMultiply);
        ui.editor.undo();
        if (ui.editor.layerMode() != Blend.screen) return 65;
        ui.activate(Action.blendNormal);
        if (ui.editor.layerMode() != Blend.normal || !ui.editor.changeLayer(LayerOp.lock,2) ||
            ui.enabled(Action.blendScreen) || !ui.editor.changeLayer(LayerOp.lock,2)) return 66;
        if (!reachable(Action.layerClip) || ui.button(Action.layerClip).left <= ui.button(Action.search).right) return 70;
        ui.activate(Action.layerClip);
        if (!ui.editor.layers.clipping() || ui.enabled(Action.layerLower) || !reachable(Action.layerClip)) return 71;
        ui.activate(Action.layerClip);
        if (ui.editor.layers.clipping()) return 72;
        if (!reachable(Action.layerOpacity)) return 57;
        const slider = ui.layerOpacityTrack();
        if (ui.rowAt(Point(slider.left,slider.top)) >= 0 ||
            ui.button(Action.layerOpacity).bottom >= ui.button(Action.layerAdd).top ||
            !ui.editor.beginLayerOpacity()) return 58;
        ui.updateLayerOpacity(slider.left);
        if (ui.editor.shownLayerOpacity()) return 59;
        ui.updateLayerOpacity((slider.left+slider.right)/2);
        ui.editor.finish();
        if (ui.editor.shownLayerOpacity() != 50 || ui.editor.layers.rows[0].opacity != 100) return 60;
        ui.editor.undo();
        if (ui.editor.shownLayerOpacity() != 100) return 61;
        ui.activate(Action.layerLower);
        if (!reachable(Action.layerRaise) || ui.editor.layers.rows[0].id != 2) return 53;
        ui.toggleLibrary();
        foreach (uint h; [440u,510u,559u,560u,599u,600u])
        {
            ui.resize(width*dpi/96,h*dpi/96,dpi);
            ui.list.sync(ui.editor,ui.view.height,true);
            const first = header+ui.list.firstY(ui.view.height);
            const finish = first+ui.list.rows*34;
            if (ui.list.rows == 1)
            {
                ui.list.scrollTo(0);
                const x = ui.view.width+65;
                const end = Point(x,finish-3);
                if (!ui.beginLayerDrag(Point(x,first+12))) return 116;
                ui.previewLayerDrag(end);
                if (!ui.scrollLayerDrag(end) || ui.list.first != 1 || ui.layerDrag.result != Placement.ready ||
                    ui.layerDrag.gap != 2) return 117;
                ui.finishLayerDrag(true);
                if (ui.list.first || ui.editor.layers.rows[0].id != 2) return 118;
            }
            if (!reachable(Action.folders) || !reachable(Action.objectTab) || !reachable(Action.layerTab) ||
                !reachable(Action.groupTab) || ui.button(Action.folders).left <= ui.button(Action.layerTab).right ||
                (ui.list.tight(ui.view.height) && ui.button(Action.folders).right >= ui.button(Action.cycleBlend).left))
                return 93;
            if (ui.list.tight(ui.view.height))
            {
                if (!reachable(Action.cycleBlend) || ui.enabled(Action.blendNormal)) return 67;
                if (!reachable(Action.layerMask) || ui.button(Action.layerMask).right >= ui.button(Action.layerOpacity).left)
                    return 82;
                ui.activate(Action.layerMask);
                if (!reachable(Action.cycleMask) || ui.enabled(Action.cycleBlend) || !reachable(Action.releaseMask))
                    return 83;
                ui.activate(Action.cycleMask);
                if (ui.editor.layers.effect(0) != Mask.reveal) return 84;
                ui.editor.undo();
                ui.editor.undo();
                if (ui.editor.activeLayer != 2 || ui.editor.layers.masked()) return 85;
                // The window host refreshes the list after an Undo.
                ui.list.sync(ui.editor,ui.view.height);
                foreach (mode; [Blend.multiply, Blend.screen, Blend.normal])
                {
                    ui.activate(Action.cycleBlend);
                    if (ui.editor.layerMode() != mode) return 68;
                }
            }
            else if (!reachable(Action.blendMultiply) || ui.button(Action.blendNormal).top < finish) return 69;
            if (ui.enabled(Action.layerClip) || !ui.editor.chooseLayer(1) || !reachable(Action.layerClip)) return 73;
            ui.activate(Action.layerClip);
            if (ui.editor.layers.clipBase(1) != 2 || !reachable(Action.layerClip)) return 74;
            ui.activate(Action.layerClip);
            if (!ui.editor.chooseLayer(2) || ui.editor.layers.clipping()) return 75;
            if (!reachable(Action.layerDuplicate) || ui.button(Action.layerDuplicate).left <= ui.button(Action.layerAdd).right ||
                ui.button(Action.layerDuplicate).right >= ui.button(Action.layerRename).left) return 122;
            const knob = ui.button(Action.layerOpacity);
            if (!reachable(Action.layerOpacity) || !reachable(Action.search) || !reachable(Action.layerRaise) ||
                !reachable(Action.layerRemove) || ui.button(Action.layerAdd).top < finish ||
                (knob.top < finish && knob.bottom > first) ||
                (ui.list.tight(ui.view.height) && ui.button(Action.search).right >= knob.left) ||
                ui.rowAt(Point(ui.view.width+55,first+15)) < 0) return 62;
        }
        ui.toggleLibrary();
        ui.resize(width*dpi/96,640*dpi/96,dpi);
        ui.list.setQuery("layer 2"w);
        ui.list.sync(ui.editor,ui.view.height);
        if (ui.list.count != 1 || ui.list.visible(0) != 0) return 54;
        ui.activate(Action.clearQuery);
        ui.activate(Action.layerRemove);
        if (ui.editor.activeLayer != 1 || ui.editor.layers.count != 1) return 55;
        ui.activate(Action.groupTab);
        if (ui.list.layers || !ui.list.groups || ui.enabled(Action.layerAdd) || ui.enabled(Action.layerOpacity)) return 56;
    }
    // Drive the sampler through the same layer controls as the canvas.
    ui.editor.load(null);
    ui.showList(true);
    ui.activate(Action.layerTab);
    ui.view.resize(1600,1000,0,1);
    ui.view.actualSize();
    foreach (rgb; [0x808080u,0xff8000u])
    {
        if (ui.editor.count) ui.activate(Action.layerAdd);
        ui.editor.use(Tool.curve);
        ui.editor.pen.paint.stroke = rgb;
        if (!ui.editor.begin(ui.view,Point(100,300),false,true)) return 70;
        ui.editor.move(ui.view,Point(500,300));
        ui.editor.finish();
    }
    ui.activate(Action.blendMultiply);
    PixelMap map;
    scope(exit) map.clear();
    Pixel p;
    if (!map.prepare(&renderPixels,ui.editor.scene(),false) || !map.read(Point(300,300),p) ||
        p.rgb != 0x804000 || p.alpha != 255) return 71;
    const gridResult = gridChecks();
    if (gridResult) return gridResult;
    const regionResult = regionChecks();
    if (regionResult) return regionResult;

    // Clearing the last region is independent of Undo and Redo history.
    ui.editor.load(null);
    ui.syncPage();
    ui.beginRegion();
    ui.applyBounds(ui.view.page,PageRegion(10,20,30,40));
    ui.regionExported();
    if (ui.editor.resizeCanvas(Page(1800,1200),ResizeAnchor.topLeft) != ResizeResult.resized) return 177;
    ui.syncPage();
    ui.editor.undo();
    ui.syncPage();
    ui.beginRegion();
    if (ui.enabled(Action.reuseRegion) || !ui.editor.canRedo()) return 178;
    ui.applyBounds(ui.view.page,PageRegion(10,20,30,40));
    ui.regionExported();
    ui.beginRegion();
    ui.activate(Action.reuseRegion);
    if (ui.region.bounds != PageRegion(10,20,30,40) || !ui.editor.canRedo()) return 179;
    ui.endRegion();
    ui.editor.redo();
    ui.syncPage();
    ui.beginRegion();
    if (ui.enabled(Action.reuseRegion) || ui.view.page != Page(1800,1200)) return 180;
    ui.endRegion();
    ui.togglePreview();
    ui.editor.load(null);
    ui.editor.layers.page = Page(2000,3200);
    ui.syncPage();
    if (!ui.preview || ui.view.page != ui.editor.layers.page || ui.view.center != Point(1000,1600)) return 72;
    ui.togglePreview();
    if (ui.preview || !ui.view.fitted || ui.view.page != ui.editor.layers.page || ui.view.center != Point(1000,1600)) return 73;
    LayerStack odd;
    odd.page = Page(1537,911);
    ui.editor.load(null,odd);
    ui.syncPage();
    ui.editor.use(Tool.pencil);
    ui.editSymmetryAxis();
    if (ui.guide.position != 768.5 || ui.view.center != Point(768.5,455.5)) return 74;
    ui.nudgeGuide(1);
    if (ui.guide.position != 769.5) return 75;
    ui.activate(Action.horizontalAxis);
    if (ui.guide.position != 455.5) return 76;
    ui.activate(Action.radialAxis);
    ui.activate(Action.centerAxis);
    ui.nudgeGuide(-1,true);
    if (ui.radialCenter != Point(768.5,454.5)) return 77;
    ui.activate(Action.cancelMirror);
    if (const result = navigatorChecks()) return result;
    if (const result = figureChecks()) return result;
    if (const result = columnChecks()) return result;
    if (const result = matchedViewChecks()) return result;
    if (const result = comparisonChecks()) return result;
    if (const result = reviewChecks()) return result;
    if (const result = grayscaleChecks()) return result;
    if (const result = selectPaintChecks()) return result;
    if (const result = alignmentChecks()) return result;
    return variantSteps();
}

private int variantSteps()
{
    import studio.layers : Layer, layerName;
    auto e = &ui.editor;
    LayerStack stack;
    stack.count = 7;
    foreach (i,name; ["Outside"w,"Open"w,"Mask"w,"Light"w,"Half"w,"Closed"w,"Above"w])
    {
        auto layer = Layer(cast(uint)i+1,layerName(name));
        if (i == 2) layer.mask = Mask.reveal;
        else if (i >= 1 && i <= 5)
        {
            layer.folder = layerName("Expression"w);
            layer.collapsed = true;
        }
        if (i == 3) layer.clipped = true;
        stack.rows[i] = layer;
    }
    if (!stack.valid()) return 435;
    e.load(null,stack);
    ui.syncPage();
    ui.resize(1080,800,96);
    ui.showList(true);
    ui.activate(Action.layerTab);
    if (!e.chooseLayer(3) || !ui.stepVariant(false) || e.activeLayer != 6 ||
        !ui.list.foldedActive(*e) || e.layers.rows[5].hidden || !e.layers.rows[4].hidden ||
        !e.layers.rows[1].hidden || ui.report != "Variant   Closed"w) return 436;
    const first = e.layers;
    e.undo();
    if (e.activeLayer != 3 || e.layers != stack || e.dirty()) return 437;
    e.redo();
    if (e.activeLayer != 6 || e.layers != first || !ui.stepVariant(false) || e.activeLayer != 5) return 438;
    if (!e.chooseLayer(4) || !ui.stepVariant(false) || e.activeLayer != 2 || !ui.stepVariant(true) ||
        e.activeLayer != 5 || !ui.stepVariant(true) || e.activeLayer != 6 ||
        !ui.stepVariant(true) || e.activeLayer != 2 || e.layers.rows[3].hidden ||
        e.layers.maskFor(2) != 2 || e.layers.clipBase(3) != 2) return 439;
    if (!e.changeLayer(LayerOp.expand,2) || !e.changeLayer(LayerOp.hideFolder,2) ||
        !ui.stepVariant(false) || e.activeLayer != 6 || ui.list.foldedActive(*e) ||
        e.layers.hiddenFolders()) return 440;
    if (!e.changeLayer(LayerOp.lock,3)) return 441;
    const locked = e.layers;
    const rev = e.revision();
    if (ui.stepVariant(true) || e.layers != locked || e.revision() != rev || e.activeLayer != 6 ||
        !e.chooseLayer(1) || ui.stepVariant(false) || e.revision() != rev) return 442;
    return 0;
}

private int compactNavigation()
{
    import studio.layers : maxLayers;
    ui.editor.load(null);
    ui.resize(640,440,96);
    ui.showList(true);
    ui.activate(Action.layerTab);
    foreach (id; 2 .. maxLayers+1)
    {
        wchar[4] label = ['L',cast(wchar)('0'+id/100),cast(wchar)('0'+id/10%10),cast(wchar)('0'+id%10)];
        if (!ui.editor.changeLayer(LayerOp.add,id,label[])) return 451;
    }
    ui.editor.markSaved();
    foreach (uint dpi; [96u,120u,144u,168u,192u,240u,96u])
    {
        ui.resize(640*dpi/96,440*dpi/96,dpi);
        foreach (uint id; [1u,64u,128u,1u])
        {
            if (!ui.editor.chooseLayer(id)) return 452;
            ui.list.sync(ui.editor,ui.view.height,true);
            const rank = maxLayers-cast(int)id;
            if (ui.list.count != maxLayers || rank < ui.list.first || rank >= ui.list.first+ui.list.rows)
                return 453;
            if (!reachable(Action.layerTab) || !reachable(Action.objectTab) || !reachable(Action.search) ||
                !reachable(Action.folders) || ui.editor.dirty()) return 454;
        }
    }
    return 0;
}

extern(C) void workspaceTestEntry()
{
    auto code = runTests();
    if (!code) code = compactNavigation();
    ExitProcess(code);
}
