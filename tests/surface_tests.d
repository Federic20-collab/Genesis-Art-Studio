// SPDX-License-Identifier: 0BSD
module surface_tests;

import studio.desktop;
import studio.raster;
import studio.paintfile;
import studio.paintlive;
import studio.document : Writer;
import studio.platform.files : Block;
import studio.platform.png : readPixels;
import core.sys.windows.winbase : ExitProcess;
import core.sys.windows.objbase : CoInitializeEx,CoUninitialize;

private enum ok=Status.ok;
private __gshared Raster tile,field;
private __gshared Desktop d;
private __gshared PaintSession grant;
private __gshared char[65536] buffer;
private __gshared PaintFile other;

private bool pair(ref Recipe p,Sample a,Sample b,bool linked=false)
{
    Sample[2] points=[a,b];
    p.clip=tile.page;
    if (tile.apply(tile.revision,p,points[],linked)!=ok) return false;
    foreach (ref v;points) { v.x+=tile.width;v.y+=tile.height; }
    p.clip=field.page;
    return field.apply(field.revision,p,points[],linked)==ok;
}
private int edges(int u,int v)
{
    enum w=128,h=96;
    if (!tile.init(w,h,true) || !field.init(3*w,3*h,true)) return 1;
    scope(exit) {tile.dispose();field.dispose();}
    Material m;
    m.links=3; m.flags=SurfaceFlag.repeat;
    if (tile.stageMaterial(0,m)!=ok) return 2;
    tile.accept();
    m.flags=0; m.widthMm*=3;
    if (field.stageMaterial(0,m)!=ok) return 3;
    field.accept();
    Recipe pen;
    pen.size=27;pen.rgb=0xf5c751;pen.opacity=.9f;
    if (!pair(pen,Sample(u-14,v-5),Sample(u+11,v+6),true)) return 4;
    pen.tip=Tip.smudge;pen.size=15;
    if (!pair(pen,Sample(u-7,v-4),Sample(u+21,v+3))) return 5;
    pen.tip=Tip.wet;pen.rgb=0x2840ce;
    if (!pair(pen,Sample(u-11,v+3),Sample(u+16,v-5))) return 6;
    Finish f;f.flags=Effect.mask;
    if (tile.stageStyle(tile.revision,0,f)!=ok || field.stageStyle(field.revision,0,f)!=ok) return 7;
    tile.accept();field.accept();
    pen.plane=24;pen.tip=Tip.soft;pen.size=7;
    if (!pair(pen,Sample(u-8,v+6),Sample(u+7,v-1))) return 8;
    foreach(y;v-h/2..v+h/2) foreach(x;u-w/2..u+w/2)
    {
        const a=periodic(x,w),b=periodic(y,h);
        if (tile.pixel(0,a,b)!=field.pixel(0,x+w,y+h)) return 9;
        if (tile.composite(a,b)!=field.composite(x+w,y+h)) return 10;
        foreach (p;[16u,17u,24u])
            if (tile.scalar(p,a,b)!=field.scalar(p,x+w,y+h)) return 11;
        if (tile.normal(a,b).encoded!=field.normal(x+w,y+h).encoded) return 12;
    }
    pen=Recipe.init;pen.clip=Area(0,0,8,8);pen.size=26;
    const orig=tile.pixel(0,w-1,h-1);
    Sample[1] mark=[Sample(0,0)];
    if (tile.apply(tile.revision,pen,mark[])!=ok || tile.pixel(0,w-1,h-1)!=orig) return 13;
    pen.plane=Plane.normalX;pen.value=49152;pen.clip=tile.page;pen.size=10;pen.opacity=.5f;
    mark[0]=Sample(35,24);
    if (tile.apply(tile.revision,pen,mark[])!=ok || tile.scalar(22,35,24)<40959 ||
        tile.scalar(22,35,24)>40961) return 14;
    pen.erase=1;pen.opacity=1;
    if (tile.apply(tile.revision,pen,mark[])!=ok || tile.scalar(22,35,24)) return 15;
    return 0;
}
private uint hash(ref const Raster r,uint plane)
{
    uint h=2166136261;
    foreach(y;0..r.height) foreach(x;0..r.width)
    {
        if (plane>=colorCount) h=(h^r.scalar(plane,x,y))*16777619u;
        else
        {
            const c=r.pixel(plane,x,y);
            h=(h^(c.r|(c.g<<16)))*16777619u;
            h=(h^(c.b|(c.a<<16)))*16777619u;
        }
    }
    return h;
}
private bool req(string s,string expected)
{
    auto w=Writer(buffer[]);
    grant.request(s,w);
    if(w.failed || w.used<expected.length) return false;
    foreach(i;0..w.used-expected.length+1)
    {
        bool match=true;
        foreach(j,c;expected) if (buffer[i+j]!=c) {match=false;break;}
        if (match) return true;
    }
    return false;
}
private int material()
{
    if (!d.create("relief.gaspaint"w.ptr,true,192,128)) return 20;
    scope(exit){ grant.stop();d.close();other.close(); }
    auto b=d.book;
    auto f=&b.file;
    auto r=&f.image;
    Material m; m.flags=SurfaceFlag.repeat; m.links=3;m.values[0]=32768;m.values[1]=65535;
    if (f.configure(0,m)!=ok || m.texelsPerMeter(192)!=192 || m.heightMm(32768)!=0) return 21;
    if (f.step(true,1)!=ok || r.surface.links || f.step(false,2)!=ok || r.surface!=m) return 22;
    Recipe p;p.clip=r.page;p.size=32;p.rgb=0xe96133;
    r.locked=1u<<17;
    if (f.begin(3,p,true)!=Status.locked) return 23;
    r.locked=0;
    if (f.begin(3,p,true)!=ok || f.append(Sample(191,127))!=ok ||
        !r.pixel(0,0,0).a || r.scalar(16,0,0)!=32768 || r.scalar(17,0,0)!=65535) return 24;
    f.cancel();
    if (r.pixel(0,0,0).a || r.scalar(16,0,0) || r.scalar(17,0,0) || r.staging || r.allocated) return 25;
    if (!grant.start(d,Permission.live,107)) return 26;
    enum stroke=" 1 0 0 #e96133 0 32 1 1 1 0.1 12 0 0.4 0 0 0 27 0 1 191 127 1 0";
    if (!req("paint-linked 107 3"~stroke,"error target") || r.revision!=3 ||
        !req("paint-view 107 3 0 0 32 32 32 5","error target")) return 27;
    grant.stop();
    if (!grant.start(d,Permission.propose,108,true) || !req("paint-info","\"linkedMaps\":[{\"plane\":16")) return 28;
    if (!req("paint-linked 108 3"~stroke,"\"proposal\":1") || !r.scalar(16,0,0) ||
        r.scalar(16,0,0,true)) return 29;
    d.choose(DeskAction.reviewMap);
    if (b.review!=1 || b.display(0,0,true)!=0xff7f7f7f || b.display(0,0,true,true)!=0xff000000 ||
        b.display(0,0,false)!=0xffe96133) return 53;
    d.choose(DeskAction.reviewMap);
    if (b.review!=2 || b.display(0,0,true)!=0xffffffff || !grant.resolve(false) || r.scalar(16,0,0)) return 54;
    grant.stop();
    if (b.review || b.sharedLinks) return 55;
    if (!grant.start(d,Permission.live,109,true) || !req("paint-linked 109 3"~stroke,"\"revision\":4") ||
        !req("paint-linked 109 3"~stroke,"\"duplicate\":true") ||
        !req("paint-view 109 4 0 0 32 32 32 4","\"image\"") ||
        !req("paint-view 109 4 0 0 32 32 32 5","\"image\"") ||
        !req("paint-view 109 4 0 0 32 32 32 7","error target")) return 30;
    grant.stop();
    const color=hash(*r,0),height=hash(*r,16),rough=hash(*r,17);
    if (f.step(true,4)!=ok || r.pixel(0,0,0).a || r.scalar(16,0,0) || r.scalar(17,0,0)) return 31;
    if (f.step(false,5)!=ok || hash(*r,0)!=color || hash(*r,16)!=height || hash(*r,17)!=rough) return 32;
    d.choose(DeskAction.inspectMap,1);
    foreach(y;0..3) foreach(x;0..3)
    {
        const view=b.filtered((x*r.width)/3.0,(y*r.height)/3.0,1.0/3,1.0/3);
        if (view!=b.display(0,0,true)) return 33;
    }
    d.choose(DeskAction.inspectMap,2);
    if (b.filtered(96,64,1,1)!=b.display(0,0,true)) return 34;
    foreach(mode;[0,1,2])
    {
        b.lit=mode==1; b.normals=mode==2;
        const center=b.filtered(94,62,4,4);
        b.repeatView=1;
        foreach (x;[0,64,128])
            if (b.filtered(x-2.0/3,42.0,4.0/3,4.0/3)!=center) return 52;
        b.repeatView=2;
    }
    d.choose(DeskAction.inspectMap,0);
    d.choose(DeskAction.nextLight,1);
    const highlight=b.display(14,0,false);
    d.choose(DeskAction.nextLight,1);
    if (highlight==b.display(14,0,false)) return 35;
    const old=b.display(1,1,false);
    p.plane=17;p.value=0;
    Sample[1] dot=[Sample(1,1)];
    if (f.stroke(6,p,dot[])!=ok || hash(*r,0)!=color || hash(*r,16)!=height ||
        hash(*r,17)==rough || b.display(1,1,false)==old) return 36;
    p.plane=22;p.value=49152;p.size=5;
    if (f.stroke(7,p,dot[])!=ok || r.normal(1,1).x<.49) return 37;
    const manual=r.normal(1,1).x;
    p.plane=16;p.value=60000;
    if (f.stroke(8,p,dot[])!=ok || r.normal(1,1).x!=manual || r.scalar(22,1,1)!=49152) return 38;
    d.choose(DeskAction.inspectMap,4);
    if (!b.exportPng("normal.png"w.ptr)) return 39;
    Block pixels;uint w,h;
    scope(exit) pixels.free();
    if (!readPixels("normal.png"w.ptr,pixels,w,h) || w!=192 || h!=128 ||
        (cast(uint*)pixels.bytes.ptr)[w+1]!=r.normal(1,1).encoded) return 40;
    const stable=hash(*r,16),updated=hash(*r,17);
    p.plane=0;p.rgb=0x229970;p.size=32;
    if (f.revise("revision.gaspaint"w.ptr,9,0,4,p)!=ok || other.open("revision.gaspaint"w.ptr)!=ok ||
        hash(other.image,16)!=stable || hash(other.image,17)!=updated || hash(other.image,0)==color) return 41;
    d.close();
    if (!d.open("relief.gaspaint"w.ptr)) return 42;
    r=&d.book.file.image;
    if (r.revision!=9 || hash(*r,16)!=stable || hash(*r,17)!=updated || hash(*r,0)!=color ||
        r.surface!=m || r.normal(1,1).x!=manual) return 43;
    d.book.selection=Area(0,0,8,8);
    if (!grant.start(d,Permission.live,110,true) ||
        !req("paint-view 110 9 0 0 4 4 4 4","error target")) return 44;
    grant.stop();
    d.book.selection=Area.init;
    d.choose(DeskAction.linkMap,2);d.choose(DeskAction.linkMap,3);
    d.choose(DeskAction.linkMap,4);d.choose(DeskAction.linkMap,5);
    d.choose(DeskAction.linkValue,5);d.choose(DeskAction.linkValue,7);
    d.choose(DeskAction.linkValue,11);
    p.tip=Tip.air;
    if (d.book.file.begin(r.revision,p,true)!=ok || d.book.file.append(Sample(70,50))!=ok ||
        d.book.file.commit()!=ok) return 45;
    foreach (i;16..22) if (!r.scalar(i,70,50)) return 46;
    if (d.book.file.step(true,r.revision)!=ok) return 47;
    foreach (i;16..22) if (r.scalar(i,70,50)) return 48;
    return 0;
}

private int run()
{
    if (CoInitializeEx(null,2)<0) return 50;
    scope(exit) CoUninitialize();
    foreach (u;[0,64,128]) foreach(v;[0,48,96])
    {
        auto result=edges(u,v);
        if (result) return result;
    }
    const n=Direction.fromSlopes(1,1);
    if (n.x>=0 || n.y<=0 || n.z<=0 || n.encoded==n.encoded(true) ||
        n.dot(n)<.999999 || n.dot(n)>1.000001) return 51;
    return material();
}
extern(C) void surfaceEntry(){ ExitProcess(run()); }
