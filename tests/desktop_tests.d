// SPDX-License-Identifier: 0BSD
module desktop_tests;

import studio.desktop;
import studio.atlas : Shape;
import studio.ground : TerrainTask,TileStream;
import studio.document : Writer;
import core.sys.windows.windef : DWORD;
import core.sys.windows.winbase : GetTickCount,WriteFile,GetStdHandle,STD_OUTPUT_HANDLE;
import studio.workspace : Renderer;
import studio.platform.png : CanvasProbe, writePixels;
import studio.platform.direct2d : Pixels;
import studio.platform.files : Block;
import studio.view : Point;
import studio.raster : Plane, Tip, Effect, RegionOp, maskBase;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
import core.sys.windows.winbase : ExitProcess;
private __gshared Desktop desk;
private __gshared Renderer renderer;
private __gshared CanvasProbe probe;

private int layout(Pixels window, uint dpi)
{
    desk.resize(window.w,window.h,dpi);
    if (!renderer.attachProbe(probe,window) || !renderer.paintDesktop(null,window,desk)) return 1;
    scope(exit) { renderer.discard(); probe.close(); }
    const p = desk.page;
    if (p.left < desk.canvas.left || p.right > desk.canvas.right ||
        p.top < desk.canvas.top || p.bottom > desk.canvas.bottom) return 2;
    uint present;
    foreach (i,ref hit;desk.hits[0..desk.hitCount])
    {
        if(!desk.named(i)) return 9;
        const b = hit.area;
        if (b.left<0 || b.top<0 || b.right>desk.width || b.bottom>desk.height-26 ||
            b.left>=b.right || b.top>=b.bottom) return 3;
        const center = Point((b.left+b.right)/2,(b.top+b.bottom)/2);
        const test = desk.find(center);
        if (test.action != hit.action || test.arg != hit.arg) return 4;
        if (hit.action==DeskAction.paint || hit.action==DeskAction.material ||
            hit.action==DeskAction.vector || hit.action==DeskAction.figure) ++present;
    }
    if (present != 4) return 5;
    return 0;
}
private bool search(wstring name, DeskAction action,uint arg=0,bool apply=true)
{
    desk.clearKeys();
    desk.seekControl();
    foreach(c;name) desk.typeControl(c);
    auto hit=desk.selectedControl();
    if(hit.action!=action || hit.arg!=arg) return false;
    if(apply) { desk.clearKeys();desk.choose(hit.action,hit.arg); }
    return true;
}
private int navigation()
{
    alias A=DeskAction;
    auto window=Pixels(1280,800);
    desk.resize(window.w,window.h,96);
    if(!desk.create("keyboard.gaspaint"w.ptr,false,512,512) ||
        !renderer.attachProbe(probe,window)) return 200;
    scope(exit) { renderer.discard();probe.close(); }
    auto b=desk.book;
    if(!renderer.paintDesktop(null,window,desk) || !search("soft"w,A.tip,Tip.soft) ||
       !search("layer 2"w,A.plane,1) || !search("larger"w,A.larger) ||
       b.layer!=1 || desk.brush.size<=28 || desk.brush.tip!=Tip.soft) return 201;
    desk.startCursor();
    desk.stepCursor(-16,0,50);
    if (!desk.aiming || !desk.down(desk.cursor,100)) return 202;
    desk.stepCursor(16,0,130);
    desk.stepCursor(16,0,160);
    desk.finish();
    if(b.file.image.revision!=1 || !b.file.image.pixel(1,256,256).a ||
       b.file.image.pixel(0,256,256).a) return 203;
    if(!renderer.paintDesktop(null,window,desk) ||
       !search("lock layer 2"w,A.lock,1) || !b.file.image.locked) return 204;
    desk.startCursor();
    if(desk.down(desk.cursor,200)) return 205;
    if(!renderer.paintDesktop(null,window,desk) || !search("unlock layer 2"w,A.lock,1) ||
       !search("undo"w,A.undo) || b.file.image.pixel(1,256,256).a) return 206;
    desk.choose(A.redo);
    desk.choose(A.selection);
    desk.startCursor();
    if(!desk.down(desk.cursor,300)) return 207;
    desk.stepCursor(16,16,330);
    desk.finish();
    auto area=b.selection;
    if(!area.valid(b.w,b.h) || area.right-area.left!=17 || area.bottom-area.top!=17) return 208;
    if(!desk.down(desk.cursor,400)) return 209;
    desk.stepCursor(3,5,430);
    desk.finish(true);
    if(b.selection!=area) return 210;
    desk.clearKeys();
    auto anchor=Point(desk.page.left+141,desk.page.top+187);
    auto before=desk.local(anchor);
    desk.zoom(1.37,anchor);
    auto now=desk.local(anchor);
    if((now.x-before.x)*(now.x-before.x)+(now.y-before.y)*(now.y-before.y)>.0001) return 211;
    const pan=b.pan;
    desk.choose(A.material);
    desk.choose(A.plane,Plane.roughness);
    desk.choose(A.paint);
    if(desk.book!=b || b.layer!=1 || b.pan!=pan || b.selection!=area) return 212;
    desk.choose(A.swap);desk.choose(A.dockSize,1);
    if(!desk.profile("painting.layout"w.ptr,true)) return 213;
    desk.choose(A.resetLayout);
    if(desk.swap || desk.dockWidth || !desk.profile("painting.layout"w.ptr,false) ||
       !desk.swap || desk.dockWidth!=1 || b.layer!=1 || b.selection!=area ||
       desk.profile("vector.genart"w.ptr,false) || !desk.swap || desk.dockWidth!=1) return 214;
    if(!renderer.paintDesktop(null,window,desk) || !search("Soft"w,A.tip,Tip.soft,false) ||
       !renderer.paintDesktop(null,window,desk)) return 215;
    Block capture;scope(exit) capture.free();
    if(!probe.capture(capture) ||
       !writePixels("keyboard.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 216;
    desk.typeControl('z');
    if(desk.selectedControl().action!=A.none) return 217;
    desk.typeControl(8);
    if(desk.selectedControl().action!=A.tip) return 218;
    desk.clearKeys();
    desk.seekControl(-1);
    auto last=desk.selectedControl();
    desk.seekControl(1);
    if(last.action==A.none || desk.selectedControl().action!=A.file) return 219;
    desk.clearKeys();
    desk.sharing=true;
    if(!renderer.paintDesktop(null,window,desk) ||
       !search("take over"w,A.stop,0,false) || desk.profile("painting.layout"w.ptr,true)) return 220;
    desk.startCursor();
    if(desk.aiming || search("layer 2"w,A.plane,1,false)) return 221;
    desk.sharing=false;
    desk.choose(A.resetLayout);
    desk.choose(A.resetPreset);
    desk.choose(A.fit);
    desk.choose(A.material);
    if(desk.book.layer!=Plane.roughness) return 222;
    desk.choose(A.plane,0);
    desk.choose(A.paint);
    return 0;
}
private int run()
{
    if (CoInitializeEx(null,2)<0) return 6;
    scope(exit) CoUninitialize();
    if (!renderer.initialize()) return 7;
    scope(exit) { desk.close(); renderer.close(); }
    if(auto error=navigation()) return error;
    desk.choose(DeskAction.dockSize,2);
    desk.choose(DeskAction.swap);
    if(auto q=layout(Pixels(1280,800),96)) return q+230;
    desk.choose(DeskAction.resetLayout);
    foreach (i;0..2)
    {
        foreach (p;1u..4u)
        {
            desk.choose(DeskAction.pane,p);
            if (auto q=layout(Pixels(624,440),96)) return q+110;
            if (auto q=layout(Pixels(1280,800),96)) return q+120;
            if (auto q=layout(Pixels(1200,768),144)) return q+130;
        }
        desk.choose(DeskAction.layers);
        desk.choose(DeskAction.settings);
        if (auto q = layout(Pixels(624,440),96)) return q+80;
        if (auto q = layout(Pixels(1280,790),96)) return q+90;
        desk.choose(DeskAction.settings);
        if (auto q = layout(Pixels(624,440),96)) return q;
        if (auto q = layout(Pixels(980,670),96)) return q+60;
        if (auto q = layout(Pixels(820,680),96)) return q+70;
        if (auto q = layout(Pixels(1920,1080),144)) return q+10;
        desk.choose(DeskAction.swap);
        if (auto q = layout(Pixels(1280,790),96)) return q+20;
        desk.choose(DeskAction.material);
    }
    desk.choose(DeskAction.paint);
    desk.choose(DeskAction.material);
    foreach (p;0u..5u)
    {
        desk.choose(DeskAction.surfacePane,p);
        if (auto q=layout(Pixels(624,440),96)) return q+160;
        if (auto q=layout(Pixels(1280,800),96)) return q+170;
        if (auto q=layout(Pixels(1200,768),144)) return q+180;
    }
    desk.choose(DeskAction.paint);
    if (!desk.fromVector("vector.genart"w.ptr,"hybrid.gaspaint"w.ptr)) return 31;
    const window = Pixels(1280,800);
    desk.resize(window.w,window.h,96);
    if (!renderer.attachProbe(probe,window) || !renderer.paintDesktop(null,window,desk)) return 32;
    scope(exit) { renderer.discard(); probe.close(); }
    Block capture;
    if (!probe.capture(capture) ||
        !writePixels("desktop.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 33;
    capture.free();
    desk.choose(DeskAction.tip,Tip.pencil);
    desk.choose(DeskAction.settings);
    desk.choose(DeskAction.tooth,3);
    desk.choose(DeskAction.tweak,13);
    desk.choose(DeskAction.tweak,9);
    if (desk.penAngle(0,20,true)!=1) return 107;
    desk.choose(DeskAction.tilt);
    if (desk.penAngle(0,20,true)!=4 || desk.penAngle(0,0,true)!=1 ||
        desk.penAngle(40,40,true)!=2 || desk.penAngle(40,40,false)!=1) return 108;
    desk.choose(DeskAction.tilt);
    const saved=desk.brush;
    if (!desk.preset("nib.gasbrush"w.ptr,true) || desk.preset("nib.gasbrush"w.ptr,true)) return 101;
    desk.choose(DeskAction.resetPreset);
    if (!desk.preset("nib.gasbrush"w.ptr,false) || desk.brush!=saved ||
        desk.preset("vector.genart"w.ptr,false) || desk.brush!=saved) return 102;
    if (!renderer.paintDesktop(null,window,desk) || !probe.capture(capture) ||
        !writePixels("brush.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 103;
    capture.free();
    desk.choose(DeskAction.settings);
    desk.choose(DeskAction.resetPreset);
    desk.brush.rgb = 0x02ac56;
    desk.brush.size = 82;
    desk.choose(DeskAction.plane,1);
    const center = Point((desk.page.left+desk.page.right)/2,(desk.page.top+desk.page.bottom)/2);
    const previous = desk.book.display(1200,1600,true);
    desk.choose(DeskAction.tip,Tip.air);
    if (!desk.down(center,70) || !desk.spraying) return 104;
    const low=desk.book.file.image.pixel(1,1200,1600).a;
    desk.hold(370);
    if (!low || low>=desk.book.file.image.pixel(1,1200,1600).a) return 105;
    desk.finish(true);
    if (desk.spraying || desk.book.display(1200,1600,true)!=previous) return 106;
    desk.choose(DeskAction.tip,Tip.solid);
    if (!desk.down(center,0)) return 34;
    desk.move(Point(center.x+15,center.y+7),50,.5f);
    if (!renderer.paintDesktop(null,window,desk) || desk.book.file.image.revision) return 52;
    if (desk.page.bottom-desk.page.top < 631 || desk.page.right-desk.page.left < 473) return 53;
    if (desk.book.display(1200,1600,true) != 0xff02ac56) return 54;
    if (probe.rgb(cast(uint)center.x,cast(uint)center.y) != 0x02ac56) return 35;
    desk.finish();
    if (desk.book.file.image.revision != 1 || desk.book.display(1200,1600,true) != 0xff02ac56) return 36;
    desk.choose(DeskAction.undo);
    if (desk.book.display(1200,1600,true) != previous) return 37;
    desk.choose(DeskAction.redo);
    if (!desk.book.file.saveCopy("copy.gaspaint"w.ptr) || !desk.open("copy.gaspaint"w.ptr) ||
        desk.book.display(1200,1600,true) != 0xff02ac56 ||
        !desk.book.file.source.bytes.length || !desk.book.backdrop.bytes.length) return 38;
    if (!desk.book.exportPng("hybrid.png"w.ptr)) return 39;
    if (desk.open("vector.genart"w.ptr) || desk.book.display(1200,1600,true) != 0xff02ac56 ||
        desk.book.file.image.revision != 3 || !desk.book.file.writable) return 55;
    if (!desk.create("material.gaspaint"w.ptr,true,2048,2048)) return 40;
    desk.choose(DeskAction.plane,Plane.height);
    if (!desk.down(center,1)) return 41;
    desk.finish();
    if (desk.book.file.image.scalar(Plane.height,1024,1024) != 65535 ||
        desk.book.file.image.scalar(Plane.roughness,1024,1024) ||
        desk.book.file.image.pixel(0,1024,1024).a) return 42;
    desk.choose(DeskAction.plane,uint.max);
    if (!renderer.paintDesktop(null,window,desk)) return 43;
    desk.choose(DeskAction.plane,0);
    desk.choose(DeskAction.surfacePane);
    desk.choose(DeskAction.surfaceOption,0);
    desk.choose(DeskAction.linkMap,0);
    desk.choose(DeskAction.linkMap,1);
    desk.choose(DeskAction.inspectMap,2);
    const previousBrush=desk.brush;
    desk.brush.size=355;
    desk.brush.rgb=0x218fa2;
    if (!desk.down(center,0)) return 185;
    desk.move(Point(center.x+31,center.y+12),20);desk.finish();
    auto mat=&desk.book.file.image;
    if (!mat.pixel(0,0,0).a || !mat.pixel(0,2047,2047).a || !mat.scalar(16,0,0) || !mat.scalar(17,0,0)) return 186;
    desk.choose(DeskAction.inspectMap,1);
    desk.choose(DeskAction.nextLight,1);
    if (!renderer.paintDesktop(null,window,desk) || !probe.capture(capture) ||
        !writePixels("surface.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 187;
    capture.free();
    desk.choose(DeskAction.undo);
    if (mat.scalar(16,0,0) || mat.scalar(17,0,0) || mat.pixel(0,2047,2047).a) return 188;
    desk.choose(DeskAction.inspectMap,0);
    desk.choose(DeskAction.surfacePane,3);
    desk.choose(DeskAction.plane,43);
    desk.choose(DeskAction.lock,43);
    if (desk.down(center,0)) return 189;
    desk.choose(DeskAction.lock,43);
    desk.choose(DeskAction.inspectMap,6);
    desk.brush.size=128;
    if (!desk.down(Point(center.x-154,center.y+123),0)) return 190;
    desk.move(center,55);
    desk.move(Point(center.x+143,center.y-109),135);desk.finish();
    if (!mat.scalar(43,1024,1024) || mat.scalar(40,1024,1024)) return 191;
    const start=GetTickCount();
    TerrainTask task;
    bool complete;
    const snapshotRevision=mat.revision;
    if (!task.start(desk.book.file,desk.book.path.ptr,"material.gastiles"w.ptr,true)) return 193;
    scope(exit) {if (task.busy) task.finish(complete,true);}
    const extra=Point(center.x-118,center.y-109);
    if (!desk.down(extra,142)) return 195;
    desk.finish();
    if (mat.revision!=snapshotRevision+1 || task.finish(complete)) return 196;
    if (!task.finish(complete,true) || !complete) return 197;
    const elapsed=GetTickCount()-start;
    TileStream stream;
    if (!stream.open("material.gastiles"w.ptr)) return 194;
    const sample=desk.local(extra);
    const addedX=cast(uint)sample.x,addedY=cast(uint)sample.y;
    const data=stream.read(0,0,addedY);
    if (stream.grid.revision!=snapshotRevision || !data.length || data[addedX].weights[3] ||
        !mat.scalar(43,addedX,addedY)) return 198;
    desk.choose(DeskAction.undo);
    char[192] row;
    auto summary=Writer(row[]);
    summary.add("Terrain 2048 x 2048 export and reverse verification. Bytes ");
    summary.number(cast(uint)stream.grid.size);summary.add("   milliseconds ");summary.number(elapsed);summary.put('\n');
    DWORD written;
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),row.ptr,cast(uint)summary.used,&written,null);
    stream.close();
    if (!renderer.paintDesktop(null,window,desk) || !probe.capture(capture) ||
        !writePixels("ground.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 192;
    capture.free();
    // Exercise the same desktop routes as a mouse stroke across the center seam.
    if (!desk.create("projection.gaspaint"w.ptr,true,1536,1024)) return 200;
    desk.choose(DeskAction.surfacePane,4);
    desk.choose(DeskAction.geometry,Shape.block);
    desk.choose(DeskAction.nextLight,0);
    desk.choose(DeskAction.tip,Tip.solid);
    desk.brush.size=96;desk.brush.rgb=0xf49b12;desk.brush.hardness=.82f;
    const seam=Point(desk.page.left+768*desk.scale,desk.page.top+713*desk.scale);
    desk.choose(DeskAction.linkMap,0);
    if (!renderer.paintDesktop(null,window,desk)) return 207;
    auto begin=GetTickCount();
    if (!desk.down(Point(seam.x-140,seam.y),0)) return 201;
    desk.move(Point(seam.x+140,seam.y),90);
    desk.finish();
    if (!renderer.paintDesktop(null,window,desk)) return 202;
    const projectionTime=GetTickCount()-begin;
    if (!desk.book.projecting || !desk.book.file.image.pixel(0,507,256).a ||
        !desk.book.file.image.pixel(0,1019,256).a || !probe.capture(capture) ||
        !writePixels("projection.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 203;
    // The projected refresh must include the complete normal footprint.
    // Compare every pixel with a forced redraw, including antialiasing.
    Block forced;
    desk.repaint();
    const redrawStart=GetTickCount();
    if (!renderer.paintDesktop(null,window,desk)) return 208;
    const redraw=GetTickCount()-redrawStart;
    if (!probe.capture(forced) || forced.bytes!=capture.bytes) return 209;
    forced.free();capture.free();
    desk.zoom(3,seam);
    if (!renderer.paintDesktop(null,window,desk)) return 204;
    desk.choose(DeskAction.fit);
    desk.choose(DeskAction.geometry,Shape.islands);
    if (!renderer.paintDesktop(null,window,desk) || !probe.capture(capture) ||
        !writePixels("islands.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 205;
    capture.free();
    desk.choose(DeskAction.geometry,Shape.sphere);
    if (!renderer.paintDesktop(null,window,desk) || desk.down(center,0)) return 206;
    auto timing=Writer(row[]);
    timing.add("Projection 1536 x 1024, stroke to 1280 x 800 frame in ms ");
    timing.number(projectionTime);timing.add("   forced redraw ");timing.number(redraw);timing.put('\n');
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),row.ptr,cast(uint)timing.used,&written,null);
    desk.brush=previousBrush;
    desk.choose(DeskAction.paint);
    if (desk.book.display(1200,1600,true) != 0xff02ac56) return 44;
    desk.choose(DeskAction.selection);
    if (!desk.down(center,1)) return 45;
    desk.move(Point(center.x+24,center.y+25),40); desk.finish();
    desk.choose(DeskAction.pen);
    desk.brush.rgb = 0x991345;
    desk.choose(DeskAction.plane,2);
    if (!desk.down(center,1)) return 46;
    desk.finish();
    if (desk.book.file.image.pixel(2,1180,1600).a || !desk.book.file.image.pixel(2,1210,1610).a) return 47;
    desk.choose(DeskAction.lock,2);
    if (desk.down(center,2)) return 48;
    desk.choose(DeskAction.full);
    if (!renderer.paintDesktop(null,window,desk)) return 49;
    desk.choose(DeskAction.fit);
    desk.zoom(2,center);
    if (!renderer.paintDesktop(null,window,desk)) return 50;
    desk.choose(DeskAction.full);
    desk.choose(DeskAction.fit);
    desk.choose(DeskAction.lock,2);
    desk.choose(DeskAction.pane,2);
    const initial=desk.book.selection;
    desk.choose(DeskAction.resizeSelection,1);
    desk.choose(DeskAction.resizeSelection,0);
    if (desk.book.selection!=initial) return 140;
    desk.choose(DeskAction.feather,1);
    desk.choose(DeskAction.patch,RegionOp.clear);
    if (!desk.book.file.preview || !renderer.paintDesktop(null,window,desk)) return 141;
    desk.choose(DeskAction.compare);
    desk.choose(DeskAction.accept);
    if (!desk.book.file.preview || !desk.compareOriginal) return 142;
    desk.choose(DeskAction.decline);
    if (desk.book.file.preview || desk.compareOriginal) return 143;
    desk.choose(DeskAction.shift,1);
    desk.choose(DeskAction.accept);
    if (desk.book.selection.left!=initial.left+8) return 144;
    desk.choose(DeskAction.pageGroup,1);
    if (desk.book.layer!=6) return 145;
    desk.choose(DeskAction.pageGroup,0);
    desk.choose(DeskAction.pane,1);
    desk.choose(DeskAction.editMask);
    if (desk.book.layer!=maskBase+2 || !desk.book.file.image.style(2).has(Effect.mask)) return 146;
    desk.choose(DeskAction.editMask);
    desk.choose(DeskAction.effect,Effect.keepAlpha);
    desk.choose(DeskAction.effect,Effect.protectMask);
    if (!renderer.paintDesktop(null,window,desk) || !probe.capture(capture) ||
        !writePixels("layers.png"w.ptr,(cast(uint*)capture.bytes.ptr)[0..window.w*window.h],window.w,window.h)) return 147;
    capture.free();
    desk.choose(DeskAction.plane,1);
    desk.choose(DeskAction.pane,3);
    desk.choose(DeskAction.browse,3);
    if (!desk.revisionReady || desk.chosen.id!=1) return 148;
    desk.choose(DeskAction.recall);
    desk.brush.rgb=0xf5ae43;
    if (!desk.revise("replay.gaspaint"w.ptr) || desk.book.display(1200,1600,true)!=0xfff5ae43 ||
        !desk.book.file.source.bytes.length) return 149;
    return 0;
}
extern(C) void desktopEntry() { ExitProcess(run()); }
