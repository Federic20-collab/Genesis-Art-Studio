// SPDX-License-Identifier: 0BSD
module finish_tests;

import studio.raster;
import studio.paintfile;
import studio.desktop;
import studio.paintlive;
import studio.document : Writer;
import core.sys.windows.winbase : ExitProcess;
private __gshared Desktop d;
private __gshared PaintFile original,branch;
private __gshared uint[256*192] before;
private __gshared PaintSession session;
private __gshared char[65536] buffer;
private enum ok=Status.ok;

private uint hash(ref const Raster r,uint plane)
{
    uint h=2166136261;
    foreach (y;0..r.height) foreach(x;0..r.width)
    {
        const c=plane<colorCount?r.pixel(plane,x,y):r.composite(x,y);
        h=(h^(c.r|(c.g<<16)))*16777619u;
        h=(h^(c.b|(c.a<<16)))*16777619u;
    }
    return h;
}

private int modes()
{
    const b=Pixel(16384,16384,16384,65535), s=Pixel(49151,49151,49151,65535);
    ushort[7] reference=[49151,12288,53247,24576,24576,65535,16384];
    foreach(i;0..7)
    {
        const mode=cast(Mode)i;
        const p=compositePair(s,b,mode);
        if (p.r+1<reference[i] || p.r>reference[i]+1 || p.r!=p.g || p.b!=p.r || p.a!=65535) return 1+i;
        const a=attenuate(s,32768), dest=attenuate(b,32768);
        if (compositePair(a,Pixel.init,mode)!=a || compositePair(Pixel.init,dest,mode)!=dest ||
            compositePair(a,dest,mode,true).a!=dest.a) return 8;
        const half=compositePair(a,dest,mode);
        if (half.a!=49152 || half.r>half.a || half.b>half.a || half.g>half.a) return 9;
    }
    const red=compositePair(Pixel(65535,0,0,65535),b,Mode.color);
    const lum=(2126UL*red.r+7152UL*red.g+722UL*red.b)/10000;
    if (lum<16382 || lum>16385 || red.r!=65535 || red.g==0 || red.b!=red.g) return 10;
    return 0;
}

private int layers()
{
    if (!d.create("layer.gaspaint"w.ptr,false,256,192)) return 11;
    auto b=d.book;
    auto file=&b.file;
    auto r=&file.image;
    Patch patch;
    patch.rgb=0xba3344; patch.area=Area(88,36,168,156); patch.feather=8;
    if (file.stage(0,patch)!=ok || file.commit()!=ok) return 12;
    const edge=r.pixel(0,88,100);
    if (!edge.a || edge.a>=65535 || !r.pixel(0,128,100).a) return 13;
    Finish f;
    f.flags=Effect.keepAlpha;
    if (file.finish(1,0,f)!=ok || r.style(0)!=f) return 14;
    Recipe p;
    p.rgb=0x75eedd; p.clip=r.page; p.size=180;
    Sample[1] point=[Sample(128,96)];
    if (file.stroke(2,p,point[])!=ok || r.pixel(0,87,100).a ||
        r.pixel(0,88,100).a!=edge.a || r.pixel(0,88,100).g<=edge.g) return 15;
    p.erase=1;
    if (file.begin(3,p)!=Status.locked) return 16;
    p.erase=0;
    const base=hash(*r,0);
    f.flags=Effect.clipped;
    if (file.finish(3,1,f)!=ok) return 17;
    p.plane=1; p.rgb=0xffdb71;
    if (file.stroke(4,p,point[])!=ok || r.composite(87,100).a ||
        r.composite(88,100).a!=edge.a || hash(*r,0)!=base ||
        r.composite(128,96)==r.pixel(0,128,96) || r.composite(128,96,1).a) return 18;
    const yellow=hash(*r,255);
    f.flags|=Effect.mask|Effect.protectMask;
    if (file.finish(5,1,f)!=ok) return 19;
    patch.plane=maskBase+1; patch.feather=0; patch.area=Area(119,49,136,141);
    if (file.stage(6,patch)!=ok || file.commit()!=ok || r.composite(128,96)!=r.pixel(0,128,96)) return 20;
    const covered=r.pixel(1,128,96);
    p.rgb=0x702036;
    if (file.stroke(7,p,point[])!=ok || covered!=r.pixel(1,128,96) || covered==r.pixel(1,138,96)) return 21;
    f.flags|=Effect.invert;
    if (file.finish(8,1,f)!=ok || r.composite(128,96)!=covered ||
        r.composite(138,96)!=r.pixel(0,138,96)) return 22;
    const without=hash(*r,255);
    Finish contrast;
    contrast.flags=Effect.grade|Effect.adjustment;
    contrast.contrast=30; contrast.light=-6; contrast.saturation=-55;
    if (file.finish(9,2,contrast)!=ok || hash(*r,255)==without) return 23;
    const toned=hash(*r,255);
    contrast.flags^=Effect.grade;
    if (file.finish(10,2,contrast)!=ok || hash(*r,255)!=without ||
        file.step(true,11)!=ok || hash(*r,255)!=toned || file.step(false,12)!=ok ||
        hash(*r,255)!=without) return 24;
    if (file.step(true,13)!=ok || file.step(true,14)!=ok ||
        file.step(true,15)!=ok || file.step(true,16)!=ok ||
        file.step(true,17)!=ok || hash(*r,255)!=yellow) return 25;
    foreach (i;0..4) if (file.step(false,r.revision)!=ok) return 26;
    if (hash(*r,255)!=toned || hash(*r,0)!=base) return 27;
    f=Finish.init; f.flags=Effect.mask;
    if (file.finish(r.revision,15,f)!=ok) return 28;
    patch=Patch.init; patch.plane=15; patch.rgb=0x1144ee; patch.area=Area(12,32,28,40);
    if (file.stage(r.revision,patch)!=ok || file.commit()!=ok) return 29;
    const block=hash(*r,15);
    patch.op=RegionOp.clockwise; patch.dx=3;
    if (file.stage(r.revision,patch)!=ok || !r.pixel(15,18,44).a ||
        r.pixel(15,12,32).a || !r.pixel(15,12,32,true).a) return 30;
    file.cancel();
    if (hash(*r,15)!=block || file.stage(r.revision,patch)!=ok || file.commit()!=ok ||
        hash(*r,15)==block || file.step(true,r.revision)!=ok || hash(*r,15)!=block ||
        file.step(false,r.revision)!=ok) return 31;
    r.locked=1u<<15;
    patch.plane=maskBase+15;
    if (file.stage(r.revision,patch)!=Status.locked) return 32;
    r.locked=0;
    b.layer=39;
    if (!session.start(d,Permission.live,34)) return 33;
    char[160] line;
    auto w=Writer(line[]);
    w.add("paint-stroke 34 ");w.number(r.revision);w.add(" 1 39 0 #000000 65535 6 1 1 1 0.1 3 0 1 18 42 1 0");
    auto reply=Writer(buffer[]);
    if (!session.request(line[0..w.used],reply) || r.scalar(39,18,42)!=65535 ||
        r.composite(18,42).a || !r.pixel(15,18,42).a) return 34;
    session.stop();
    const stable=hash(*r,255);
    foreach (y;0..192) foreach (x;0..256) before[y*256+x]=b.display(x,y,false);
    if (!b.exportPng("finish.png"w.ptr)) return 35;
    d.close();
    if (!d.open("layer.gaspaint"w.ptr) || hash(d.book.file.image,255)!=stable ||
        hash(d.book.file.image,0)!=base || d.book.file.image.style(15)!=f) return 36;
    if (!d.fromPng("finish.png"w.ptr,"imported.gaspaint"w.ptr)) return 37;
    if (d.fromPng("layer.gaspaint"w.ptr,"refuse.gaspaint"w.ptr) || !d.book.file.imported ||
        d.book.file.image.revision!=0) return 38;
    foreach (y;0..192) foreach (x;0..256)
    {
        const c=d.book.display(x,y,false);
        const src=before[y*256+x];
        foreach (j;0..4)
        {
            const u=(src>>(8*j))&255, v=(c>>(8*j))&255;
            if (u>v+1 || v>u+1) return 39;
        }
    }
    const imported=hash(d.book.file.image,0);
    d.close();
    if (!d.open("imported.gaspaint"w.ptr) || hash(d.book.file.image,0)!=imported) return 51;
    d.close();
    return 0;
}

private Status build(ref PaintFile file,wstring name,uint color)
{
    if (file.create(name.ptr,256,128,false)!=ok) return Status.io;
    Recipe p;
    p.clip=file.image.page; p.rgb=color; p.size=56;
    Sample[2] points=[Sample(60,64),Sample(125,64,1,160)];
    if (file.stroke(0,p,points[])!=ok) return Status.invalid;
    p.rgb=0x242fea; p.opacity=.5f;
    points[0].x=110; points[1].x=166;
    if (file.stroke(1,p,points[])!=ok) return Status.invalid;
    p.tip=Tip.smudge; p.opacity=1; p.dynamics.pickup=.09f;
    points[0].x=91; points[1].x=207;
    if (file.stroke(2,p,points[])!=ok) return Status.invalid;
    p.plane=2; p.tip=Tip.grain; p.rgb=0x93af52;
    return file.stroke(3,p,points[]);
}

private int revision()
{
    if (build(original,"base.gaspaint"w,0xff2537)!=ok) return 40;
    scope(exit) { original.close(); branch.close(); }
    const first=hash(original.image,0), other=hash(original.image,2);
    const end=original.image.pixel(0,197,64);
    StrokeRef pick;
    if (original.findStroke(0,0,false,pick)!=ok || pick.id!=3 || pick.points!=2 ||
        original.findStroke(0,0,true,pick)!=ok || pick.id!=1) return 41;
    auto p=pick.brush;
    p.rgb=0x16df46;
    enum target="branch.gaspaint"w;
    if (original.revise(target.ptr,3,0,1,p)!=Status.stale ||
        original.revise(target.ptr,4,0,1,p)!=ok || original.revise(target.ptr,4,0,1,p)!=Status.io ||
        hash(original.image,0)!=first || original.image.revision!=4) return 42;
    if (branch.open(target.ptr)!=ok || hash(branch.image,2)!=other || hash(branch.image,0)==first ||
        branch.image.pixel(0,197,64)==end) return 43;
    original.close();
    if (build(original,"fresh.gaspaint"w,0x16df46)!=ok || hash(original.image,0)!=hash(branch.image,0) ||
        hash(original.image,2)!=hash(branch.image,2)) return 44;
    if (branch.step(true,4)!=ok || branch.findStroke(2,0,false,pick)!=Status.empty ||
        branch.step(false,5)!=ok || branch.findStroke(2,0,false,pick)!=ok || pick.id!=4) return 45;
    return 0;
}
extern(C) void finishEntry()
{
    int code=modes();
    if (!code) code=layers();
    if (!code) code=revision();
    ExitProcess(code);
}
