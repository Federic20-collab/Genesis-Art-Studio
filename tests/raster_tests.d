// SPDX-License-Identifier: 0BSD
module raster_tests;

import studio.raster;
import studio.paintfile;
import studio.document : Writer, Document, parse;
import studio.platform.files : Block, readProject, sameBytes;
import core.sys.windows.windef : DWORD;
import core.sys.windows.winbase;
import core.sys.windows.winnt : GENERIC_WRITE, FILE_SHARE_READ, FILE_ATTRIBUTE_NORMAL;
import core.sys.windows.winnt : LARGE_INTEGER;

private __gshared PaintFile doc, other;
private __gshared Raster a,b;
private __gshared Document original, reopened;
private __gshared LARGE_INTEGER hz;
private enum name = "test.gaspaint"w;
private enum material = "surface.gaspaint"w;
private enum ok = Status.ok;

private long stamp()
{
    LARGE_INTEGER t;
    QueryPerformanceCounter(&t);
    return t.QuadPart;
}

private uint hash(ref const Raster raster, uint plane, Area bounds)
{
    uint result = 2166136261;
    foreach (y; bounds.top .. bounds.bottom)
        foreach (x; bounds.left .. bounds.right)
        {
            if (plane < colorCount)
            {
                const c = raster.pixel(plane,x,y);
                result = (result ^ (c.r | (c.g << 16)))*16777619u;
                result = (result ^ (c.b | (c.a << 16)))*16777619u;
            }
            else result = (result ^ raster.scalar(plane,x,y))*16777619u;
        }
    return result;
}

private int measure(int side, bool dense)
{
    if (!a.init(2048,2048,false,side)) return 1;
    scope(exit) a.dispose();
    Recipe pen;
    pen.clip = a.page;
    pen.size = dense ? 132 : 40;
    const start = stamp();
    Sample[2] points = void;
    const passes = dense ? 17 : 1;
    long first;
    foreach (j; 0 .. passes)
    {
        const cy = dense ? j*128 : 1024;
        points[0] = Sample(dense ? 0 : 930,cy);
        points[1] = Sample(dense ? 2047 : 1099,cy);
        if (a.apply(a.revision,pen,points[]) != ok) return 2;
        if (!j) first = stamp();
    }
    const finish = stamp();
    char[420] buffer = void;
    Writer w = Writer(buffer[]);
    w.add(dense ? "Dense" : "Sparse"); w.add(" edge="); w.number(side);
    w.add(" first_us="); w.number(cast(uint)((first-start)*1_000_000.0/hz.QuadPart));
    w.add(" all_us="); w.number(cast(uint)((finish-start)*1_000_000.0/hz.QuadPart));
    w.add(" tile_bytes="); w.number(cast(uint)a.allocated);
    w.add(" peak_tile_and_staging="); w.number(cast(uint)a.peak);
    w.add(" copied="); w.number(cast(uint)a.copied);
    w.add(" undo_bytes="); w.number(cast(uint)a.cached);
    w.add(" last_dirty_px="); w.number((a.damage.right-a.damage.left)*(a.damage.bottom-a.damage.top));
    w.put('\n');
    DWORD written;
    if (w.failed || !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),buffer.ptr,cast(uint)w.used,&written,null))
        return 3;
    return 0;
}

private int routes()
{
    if (!a.init(2048,2048,true,128) || !b.init(2048,2048,true,256)) return 4;
    scope(exit) { a.dispose(); b.dispose(); }
    Recipe pen;
    pen.rgb = 0xfe7c31; pen.plane = 2; pen.clip = a.page; pen.size = 82;
    Sample[4] samples = [Sample(905,974,.3f),Sample(1024,1024,1,100),
                          Sample(1107,1091,.8f,135),Sample(1166,1202,.1f,193)];
    const area = Area(800,800,1280,1280);
    const empty = hash(a,2,area);
    if (a.begin(0,pen) != ok) return 5;
    foreach (s; samples) if (a.append(s) != ok) return 6;
    if (a.revision || !a.active || a.seal() != ok) return 7;
    a.accept();
    if (b.apply(0,pen,samples[]) != ok || a.revision != 1 || b.revision != 1) return 8;
    const color = hash(a,2,area);
    if (color == empty || hash(b,2,area) != color || a.occupied != 4 ||
        a.pixel(2,1023,1024).a != 65535 || a.pixel(2,1024,1023).a != 65535 ||
        hash(a,0,area) != empty || a.pixel(2,804,804).a != 0) return 9;
    if (a.step(true) != ok || hash(a,2,area) != empty || a.step(false) != ok ||
        hash(a,2,area) != color) return 10;
    if (a.begin(0,pen) != Status.stale) return 11;
    a.locked = 4;
    if (a.step(true) != Status.locked || a.begin(3,pen) != Status.locked) return 12;
    a.locked = 0;
    pen.plane = Plane.roughness; pen.value = 52932;
    if (a.apply(a.revision,pen,samples[]) != ok) return 13;
    const rough = hash(a,Plane.roughness,area);
    pen.plane = Plane.height; pen.value = 34122; pen.clip = Area(1024,1024,1064,1064);
    if (a.apply(a.revision,pen,samples[]) != ok || hash(a,2,area) != color ||
        hash(a,Plane.roughness,area) != rough || a.scalar(Plane.height,1024,1024) != pen.value ||
        a.scalar(Plane.height,1023,1024) || a.scalar(Plane.height,1064,1063)) return 14;
    if (a.step(true) != ok || a.scalar(Plane.height,1024,1024) || !a.canRedo) return 15;
    pen.plane = 2; pen.rgb = 0x1199ff;
    if (a.begin(a.revision,pen) != ok || a.append(samples[1]) != ok) return 16;
    if (a.append(Sample(float.nan,0)) != Status.invalid || a.active || a.staging ||
        hash(a,2,area) != color || !a.canRedo) return 17;
    pen.clip = Area(0,0,5,5);
    if (a.apply(a.revision,pen,samples[]) != Status.empty || !a.canRedo) return 18;
    pen.clip = a.page; pen.erase = 1;
    if (a.apply(a.revision,pen,samples[]) != ok || a.canRedo || a.pixel(2,1024,1024).a ||
        a.step(true) != ok || hash(a,2,area) != color) return 19;
    foreach (i; 0 .. 256)
    {
        const rgb = i*0x010101u;
        if (a.transfer.display(a.transfer.ink(rgb)) != (0xff000000u|rgb)) return 20;
    }
    return 0;
}

private int brushes()
{
    Recipe p;
    p.tip=Tip.air; p.size=40; p.opacity=.64f; p.flow=.44f;
    ulong base;
    foreach (rate;[30u,60u,120u])
    {
        if (!a.init(256,128,false)) return 61;
        scope(exit) a.dispose();
        p.clip=a.page;
        if (a.begin(0,p)!=ok) return 62;
        foreach (i;0..rate+1)
        {
            const ms=(i*1000+rate/2)/rate;
            if (a.append(Sample(32+ms*.192f,64,1,ms))!=ok) return 63;
        }
        if (a.seal()!=ok) return 64;
        a.accept();
        ulong sum;
        foreach (x;0..256)
        {
            if (x>=32 && x<224 && !a.pixel(0,x,64).a) return 65;
            foreach (y;0..128)
            {
                const alpha=a.pixel(0,x,y).a;
                if (alpha>41943) return 66;
                sum+=alpha;
            }
        }
        if (!base) base=sum;
        if (sum*100<base*98 || sum*100>base*102) return 67;
        char[120] info;
        auto outLine=Writer(info[]);
        outLine.add("Airbrush  samples_per_second="); outLine.number(rate);
        outLine.add(" alpha_sum="); outLine.number(cast(uint)sum); outLine.put('\n');
        DWORD wrote;
        if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),info.ptr,cast(uint)outLine.used,&wrote,null)) return 85;
        if (a.begin(1,p)!=ok || a.append(Sample(128,26,1,0))!=ok) return 68;
        const low=a.pixel(0,128,26).a;
        if (!low || a.append(Sample(128,26,1,700))!=ok || a.pixel(0,128,26).a<=low ||
            a.pixel(0,128,26).a>41943) return 69;
        a.cancel();
        if (a.pixel(0,128,26).a) return 70;
    }
    foreach (tip;[Tip.solid,Tip.soft,Tip.grain,Tip.liner,Tip.bristle,Tip.pencil])
    {
        if (!a.init(256,128,false)) return 86;
        scope(exit) a.dispose();
        p=Recipe.init; p.tip=tip; p.size=40; p.clip=a.page; p.spacing=.05f;
        Sample[4] curve=[Sample(30,60,.2f),Sample(64,40,.4f,30),
                         Sample(128,64,.8f,85),Sample(204,64,1,160)];
        if (a.apply(0,p,curve[])!=ok) return 87;
        if (a.pixel(0,30,80).a || !a.pixel(0,190,64).a) return 88;
        const soft=a.pixel(0,202,79).a, center=a.pixel(0,202,64).a;
        if (tip==Tip.soft && (soft>=center || !soft)) return 89;
        if (tip==Tip.solid && (!soft || a.pixel(0,202,85).a)) return 90;
        const quick=hash(a,0,p.clip);
        foreach (ref point;curve) point.milliseconds*=10;
        if (a.step(true)!=ok || a.apply(2,p,curve[])!=ok || hash(a,0,p.clip)!=quick) return 91;
    }
    enum path="brush.gaspaint"w;
    if (doc.create(path.ptr,256,128,false)!=ok) return 71;
    scope(exit) doc.close();
    p=Recipe.init; p.size=96; p.rgb=0xf00000; p.clip=doc.image.page;
    Sample[2] line=[Sample(90,64),Sample(166,64,1,250)];
    if (doc.stroke(0,p,line[0..1])!=ok) return 72;
    p.rgb=0x0000ff; p.clip=Area(128,0,256,128);
    if (doc.stroke(1,p,line[1..2])!=ok) return 73;
    const swatches=hash(doc.image,0,doc.image.page);
    p.size=48; p.tip=Tip.smudge; p.plane=1; p.dynamics.visible=3;
    if (doc.stroke(2,p,line[])!=ok || doc.image.pixel(1,129,64).r ||
        doc.image.pixel(1,127,64).a || !doc.image.pixel(1,129,64).b) return 74;
    if (doc.step(true,3)!=ok || hash(doc.image,0,doc.image.page)!=swatches) return 75;
    p.clip=doc.image.page; p.dynamics.visible=0;
    if (doc.stroke(4,p,line[])!=Status.empty) return 76;
    p.dynamics.visible=3;
    if (doc.stroke(4,p,line[])!=ok || !doc.image.pixel(1,132,64).r || !doc.image.pixel(1,132,64).b)
        return 77;
    p.tip=Tip.wet; p.rgb=0x00ff00; p.dynamics.pickup=.25f;
    const prior=hash(doc.image,1,p.clip);
    if (doc.begin(5,p)!=ok || doc.append(line[0])!=ok || !doc.image.pixel(1,89,64).g) return 78;
    doc.cancel();
    if (hash(doc.image,1,p.clip)!=prior || doc.stroke(5,p,line[])!=ok) return 79;
    p.plane=2; p.tip=Tip.pencil; p.dynamics.smooth=.6f; p.dynamics.angle=3;
    p.dynamics.scatter=.18f; p.dynamics.teeth=0x7f5a; p.dynamics.visible=0;
    if (doc.stroke(6,p,line[])!=ok) return 80;
    const grain=hash(doc.image,2,p.clip);
    if (!doc.image.pixel(2,166,64).a || doc.step(true,7)!=ok || doc.stroke(8,p,line[])!=ok ||
        hash(doc.image,2,p.clip)!=grain || doc.step(true,9)!=ok) return 81;
    ++p.seed;
    if (doc.stroke(10,p,line[])!=ok || hash(doc.image,2,p.clip)==grain) return 82;
    p.tip=Tip.rake; p.dynamics.angle=6;
    if (doc.stroke(11,p,line[])!=ok) return 83;
    const finalWet=hash(doc.image,1,p.clip), finalTip=hash(doc.image,2,p.clip);
    doc.close();
    if (doc.open(path.ptr)!=ok || doc.image.revision!=12 || hash(doc.image,0,p.clip)!=swatches ||
        hash(doc.image,1,p.clip)!=finalWet || hash(doc.image,2,p.clip)!=finalTip) return 84;
    return 0;
}

private int seed()
{
    if (!QueryPerformanceFrequency(&hz)) return 21;
    foreach (side; [128,256]) foreach (dense; [false,true])
        if (auto result = measure(side,dense)) return result;
    if (auto result = routes()) return result;
    if (auto result = brushes()) return result;
    Block input;
    if (!readProject("vector.genart"w.ptr,input) || !parse(input.bytes,original)) return 22;
    if (doc.create(name.ptr,original.layers.page.width,original.layers.page.height,false,input.bytes) != ok)
        return 23;
    if (other.open(name.ptr) == ok || other.create(name.ptr,2048,2048,false) == ok) return 24;
    Recipe p;
    p.clip = doc.image.page; p.rgb = 0xab1832; p.plane = 3;
    Sample[2] points = [Sample(980,1000),Sample(1060,1050,1,50)];
    if (doc.stroke(0,p,points[],110) != ok || doc.step(true,1) != ok ||
        doc.step(false,2,112) != ok) return 25;
    if (other.open(name.ptr,true) != ok || other.writable || other.image.revision != 3 ||
        other.step(true,3) != Status.locked || !sameBytes(other.source,input)) return 26;
    other.close();
    if (other.create(material.ptr,2048,2048,true) != ok) return 27;
    p.plane = Plane.height; p.value = 29279; p.clip = other.image.page;
    if (other.stroke(0,p,points[],120) != ok || other.image.scalar(Plane.height,980,1000) != p.value) return 28;
    // Leave one stroke in flight on each document. The test parent kills
    // this process, without running any cleanup code.
    p.value = 65535;
    if (other.begin(1,p) != ok || other.append(Sample(123,456)) != ok) return 29;
    p.plane = 3;
    if (doc.begin(3,p) != ok || doc.append(Sample(123,456)) != ok) return 30;
    auto ready = CreateFileW("ready"w.ptr,GENERIC_WRITE,FILE_SHARE_READ,null,CREATE_NEW,
                             FILE_ATTRIBUTE_NORMAL,null);
    if (ready == INVALID_HANDLE_VALUE) return 31;
    CloseHandle(ready);
    Sleep(60_000);
    return 32;
}

private int reopen()
{
    Block input;
    if (!readProject("vector.genart"w.ptr,input) || !parse(input.bytes,original)) return 33;
    if (doc.open(name.ptr) != ok || doc.image.revision != 3 || doc.lastTag != 112 ||
        doc.image.transfer.display(doc.image.pixel(3,980,1000)) != 0xffab1832 || doc.image.pixel(3,123,456).a ||
        doc.interrupted || !doc.writable || !sameBytes(doc.source,input)) return 34;
    if (!parse(doc.source.bytes,reopened) || original.layers != reopened.layers ||
        original.content() != reopened.content() || reopened.layers.page.width != doc.image.width ||
        reopened.layers.page.height != doc.image.height) return 35;
    if (doc.step(true,3) != ok || doc.image.pixel(3,980,1000).a ||
        doc.step(false,4) != ok || doc.image.pixel(3,980,1000).a != 65535) return 36;
    doc.close();
    if (doc.open(material.ptr) != ok || doc.image.revision != 1 ||
        doc.image.scalar(Plane.height,980,1000) != 29279 || doc.image.scalar(Plane.height,123,456) ||
        doc.image.scalar(Plane.roughness,980,1000) || doc.image.pixel(0,980,1000).a) return 37;
    doc.close();
    if (doc.open("short.gaspaint"w.ptr) != ok || !doc.interrupted || doc.writable ||
        doc.image.revision != 1 || doc.step(true,1) != Status.locked) return 38;
    doc.close();
    if (doc.open("bad.gaspaint"w.ptr) != Status.corrupt || doc.opened) return 39;
    if (doc.open("future.gaspaint"w.ptr) != Status.versionError || doc.opened) return 40;
    if (doc.open("vector.genart"w.ptr) != Status.versionError || doc.opened) return 41;
    return 0;
}
extern(C) void rasterEntry()
{
    if (GetFileAttributesW("vector.genart"w.ptr) == DWORD.max) ExitProcess(42);
    ExitProcess(GetFileAttributesW("ready"w.ptr) == DWORD.max ? seed() : reopen());
}
