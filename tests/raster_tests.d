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

private int seed()
{
    if (!QueryPerformanceFrequency(&hz)) return 21;
    foreach (side; [128,256]) foreach (dense; [false,true])
        if (auto result = measure(side,dense)) return result;
    if (auto result = routes()) return result;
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
