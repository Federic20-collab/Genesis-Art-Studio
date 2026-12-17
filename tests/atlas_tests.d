// SPDX-License-Identifier: 0BSD
module atlas_tests;

import studio.atlas;
import studio.desktop : Desktop,DeskAction;
import studio.view : Point;
import studio.raster;
import studio.paintfile;
import studio.paintlive;
import studio.document : Writer;
import studio.platform.png : readPixels;
import studio.platform.files : Block;
import core.sys.windows.winbase : ExitProcess;
import core.sys.windows.objbase : CoInitializeEx,CoUninitialize;

private enum w=384,h=256,ok=Status.ok;
private __gshared Desktop desk;
private __gshared PaintSession session;
private __gshared PaintFile duplicate;
private __gshared char[65536] buffer;
private bool near(double a,double b) {return a-b<1e-6 && b-a<1e-6;}

private int coordinates()
{
    auto layout=Layout.standard(385,257);
    if(!layout.valid(385,257) || layout.cells[5].right!=385 || layout.cells[5].bottom!=257) return 1;
    layout.cells[1].left--;
    if(layout.valid(385,257)) return 2;
    layout=Layout.standard(w,h);
    layout.cells[2].pad=64;
    if(layout.valid(w,h)) return 3;
    Camera c;
    if(c.setup(8,8,0) || c.setup(w,h,8)) return 4;
    uint[6] coverage;
    foreach(angle;0..8)
    {
        if(!c.setup(w,h,angle) || c.block(0,0).shown || c.sphere(0,0).shown) return 5;
        int seen;
        foreach(i,ref side;c.sides)
        {
            if(!side.visible) continue;
            ++seen; ++coverage[i];
            auto cell=side.cell;
            foreach(row;[0,25,119]) foreach(col;[0,54,119])
            {
                const x=cell.left+cell.pad+col,y=cell.top+cell.pad+row;
                double u,v;side.position(x,y,u,v);
                const hit=c.block(u,v);
                if(!hit.shown || hit.face!=i || hit.x!=x || hit.y!=y) return 6;
            }
        }
        if(seen!=3) return 7;
        foreach(i;0..17) foreach(j;0..17)
        {
            const hit=c.sphere(192+(i-8)*14,128+(j-8)*14);
            if(!hit.shown) continue;
            const f=hit.local;
            if(hit.x<0 || hit.y<0 || hit.x>=w || hit.y>=h ||
                !near(f.normal.dot(f.normal),1) || !near(f.right.dot(f.up),0) ||
                !near(f.normal.dot(f.up),0) || !near(f.normal.dot(f.right),0)) return 8;
        }
    }
    foreach(n;coverage) if(n!=4) return 9;
    c.setup(w,h,0);
    // U increases toward the front of the right face, opposite the usual unwrap.
    auto a=c.block(191.5,178.5),b=c.block(192.5,178.5);
    if(a.face!=0 || b.face!=1 || a.x!=123 || b.x!=251 || a.y!=b.y) return 10;
    auto normal=b.local.transform(Direction.fromSlopes(0,0,65535,32768));
    if(!near(normal.dot(c.sides[0].basis.normal),1) || normal.x>=0) return 11;
    return 0;
}

private uint hash(ref const Raster sheet,Island area)
{
    uint result=2166136261;
    foreach(y;area.top..area.bottom) foreach(x;area.left..area.right)
    {
        auto p=sheet.pixel(0,x,y);
        result=(result^(p.r|(p.g<<16)))*16777619u;
        result=(result^(p.b|(p.a<<16)))*16777619u;
        foreach(plane;16..25) result=(result^sheet.scalar(plane,x,y))*16777619u;
    }
    return result;
}

private Point at(double x,double y)
{
    return Point(desk.page.left+x*desk.scale,desk.page.top+y*desk.scale);
}

private int project()
{
    desk.resize(1280,800,96);
    if(!desk.create("block.gaspaint"w.ptr,true,w,h)) return 12;
    scope(exit){ desk.close();duplicate.close(); }
    auto b=desk.book,f=&b.file,r=&f.image;
    Material m;m.links=3;m.flags=SurfaceFlag.repeat;
    if(f.configure(0,m)!=ok) return 13;
    desk.choose(DeskAction.surfacePane,4);
    desk.choose(DeskAction.geometry,Shape.block);
    auto layout=Layout.standard(w,h);
    const all=Island(0,0,w,h,0);
    const blank=hash(*r,all),unused=hash(*r,layout.cells[2]);
    desk.brush.size=24;desk.brush.rgb=0xf49b12;desk.brush.hardness=1;
    if(!b.projecting || !desk.down(at(133,178),0)) return 14;
    desk.move(at(251,178),60);
    desk.finish();
    if(r.revision!=2) return 15;
    foreach(x;143..241)
    {
        const q=b.hit(x+.5,178.5);
        if(!q.shown || q.face!=(x<192?0:1) || r.pixel(0,q.x,q.y).a!=65535 ||
            r.scalar(Plane.height,q.x,q.y)!=m.values[0] || r.scalar(Plane.roughness,q.x,q.y)!=m.values[1]) return 16;
    }
    foreach(i;0..2) foreach(y;0..128)
    {
        // Both right-hand edges abut in the projection. All four padding
        // texels repeat the edge without writing into the next island.
        int last=i*128+123;
        foreach(x;last+1..last+5)
            if(r.pixel(0,x,y)!=r.pixel(0,last,y) || r.scalar(16,x,y)!=r.scalar(16,last,y)) return 17;
    }
    foreach(i;2..6) if(hash(*r,layout.cells[i])!=unused) return 18;
    const stripe=hash(*r,all),other=hash(*r,layout.cells[1]);
    if(f.step(true,2)!=ok || hash(*r,all)!=blank || f.step(false,3)!=ok || hash(*r,all)!=stripe) return 19;
    auto shade=b.display(170,178,false);
    desk.choose(DeskAction.nextLight,1);
    if(!b.projecting || b.display(170,178,false)==shade) return 20;
    if(b.filtered(170,178,.25,.25)!=b.display(170,178,true) ||
        b.filtered(189,175,6,6)==b.filtered(0,0,6,6)) return 21;
    if(!b.exportPng("block.png"w.ptr)) return 22;
    desk.choose(DeskAction.faceOnly);
    desk.brush.rgb=0x2848a7;
    if(!desk.down(at(192,178),125)) return 23;
    desk.finish();
    if(r.revision!=5 || hash(*r,layout.cells[1])!=other || hash(*r,all)==stripe) return 24;
    desk.choose(DeskAction.faceOnly);
    desk.choose(DeskAction.plane,Plane.opacity);
    desk.choose(DeskAction.cutout);
    if(b.display(175,178,false)>>24 || !desk.down(at(175,178),150)) return 25;
    desk.finish();
    if((b.display(175,178,false)>>24)!=255 || b.display(207,178,false)>>24 ||
        !b.exportPng("cut.png"w.ptr)) return 26;
    Block pixels;uint width,height;scope(exit) pixels.free();
    if(!readPixels("cut.png"w.ptr,pixels,width,height)||width!=w||height!=h) return 27;
    auto argb=cast(uint*)pixels.bytes.ptr;
    if(argb[178*w+175]!=b.display(175,178,false) || argb[178*w+207]>>24 || argb[0]>>24) return 28;
    desk.choose(DeskAction.cutout);
    desk.choose(DeskAction.geometry,Shape.sphere);
    if(desk.down(at(175,178),200) || !b.exportPng("sphere.png"w.ptr) ||
        b.filtered(192,128,6,6)==b.filtered(0,0,6,6)) return 29;
    desk.choose(DeskAction.plane,0);
    desk.choose(DeskAction.geometry,Shape.islands);
    if(!b.exportPng("atlas.png"w.ptr)) return 30;
    desk.choose(DeskAction.geometry,Shape.flat);
    desk.choose(DeskAction.inspectMap,3);
    if(!b.lit || !b.exportPng("plane.png"w.ptr)) return 31;
    const before=hash(*r,all);
    StrokeRef chosen;
    if(f.findStroke(0,0,false,chosen)!=ok || chosen.id!=5) return 32;
    auto brush=chosen.brush;
    brush.rgb=0xe00020;
    if(f.revise("fix.gaspaint"w.ptr,r.revision,0,chosen.id,brush)!=ok ||
        duplicate.open("fix.gaspaint"w.ptr)!=ok || hash(duplicate.image,layout.cells[1])!=other ||
        hash(duplicate.image,all)==before || hash(*r,all)!=before) return 33;
    const revision=r.revision;
    desk.close();
    if(!desk.open("block.gaspaint"w.ptr)||desk.book.file.image.revision!=revision ||
        hash(desk.book.file.image,all)!=before) return 34;

    // Replay each brush from a different camera. A reset to the first
    // camera would mark a different island even when the path is identical.
    b=desk.book;r=&b.file.image;
    desk.choose(DeskAction.geometry,Shape.block);
    static immutable Tip[4] tips=[Tip.solid,Tip.soft,Tip.liner,Tip.air];
    foreach(i;0..8)
    {
        if(i) desk.choose(DeskAction.cameraStep,1);
        desk.brush.tip=tips[i%4];
        desk.brush.rgb=0x203040+i*0x141207;
        const old=hash(*r,all);
        if(b.angle!=i || !desk.down(at(158,123),300+i*100)) return 35;
        desk.move(at(184,137),360+i*100);
        desk.finish();
        if(r.revision!=revision+i+1 || hash(*r,all)==old) return 36;
    }
    const rotated=hash(*r,all);
    desk.close();
    if(!desk.open("block.gaspaint"w.ptr) || hash(desk.book.file.image,all)!=rotated) return 37;
    return 0;
}

private int run()
{
    if(CoInitializeEx(null,2)<0) return 90;
    scope(exit) CoUninitialize();
    if(auto error=coordinates()) return error;
    if(auto error=project()) return error;
    return 0;
}
extern(C) void atlasEntry() {ExitProcess(run());}
