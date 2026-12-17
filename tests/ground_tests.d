// SPDX-License-Identifier: 0BSD
module ground_tests;

import studio.ground;
import studio.raster;
import studio.desktop;
import studio.paintlive;
import studio.document : Writer;
import studio.platform.files : Block,readProject,writeFile;
import core.sys.windows.winbase : ExitProcess;
private enum ok=Status.ok;
private __gshared Desktop d;
private __gshared PaintSession link;
private __gshared char[65536] buffer;
private bool message(string s,string expected)
{
    auto w=Writer(buffer[]);
    link.request(s,w);
    if(w.failed || w.used<expected.length) return false;
    foreach(i;0..w.used-expected.length+1)
    {
        bool match=true;
        foreach(j,c;expected) if (buffer[i+j]!=c) {match=false;break;}
        if (match) return true;
    }
    return false;
}
private int seams(const(wchar)* path)
{
    TileStream stream;
    if (!stream.open(path)) return 30;
    scope(exit) stream.close();
    if (stream.read(0,4,0).length || stream.read(0,0,65).length || stream.read(3,0,0).length) return 31;
    foreach_reverse(level;0u..levels)
    {
        const w=stream.grid.columns(level),h=stream.grid.rows(level);
        Vertex join;
        foreach_reverse(t;0u..4u)
        {
            const x=t&1?0:w-1,y=t&2?0:h-1;
            const row=stream.read(level,t,y);
            if (row.length!=w || !row[x].valid || !row[x].weights[3] || !row[x].wetness) return 32;
            if (t==3) join=row[x]; else if (join!=row[x]) return 33;
        }
        foreach(y;0u..h) foreach(t;[0u,2u])
        {
            auto right=stream.read(level,t+1,y);
            if (!right.length) return 34;
            const common=right[0];
            auto left=stream.read(level,t,y);
            if (!left.length || left[w-1]!=common) return 35;
        }
        Vertex[129] horizontal;
        foreach(t;0u..2u)
        {
            auto bottom=stream.read(level,t+2,0);
            if (bottom.length!=w) return 36;
            horizontal[0..w]=bottom[];
            auto top=stream.read(level,t,h-1);
            if (!top.length) return 37;
            foreach(x;0..w) if (top[x]!=horizontal[x]) return 38;
        }
    }
    return 0;
}
private int run()
{
    if (!d.create("ridge.gaspaint"w.ptr,true,256,128)) return 1;
    scope(exit) {link.stop();d.close();}
    auto f=&d.book.file;
    auto r=&f.image;
    Material m;m.widthMm=32000;m.reliefUm=2000000;
    if (f.configure(0,m)!=ok) return 2;
    Recipe p;p.clip=r.page;p.size=26;p.tip=Tip.soft;
    Sample[3] trace=[Sample(12,11),Sample(128,64),Sample(242,101)];
    foreach(i;0..8)
    {
        p.plane=groundBase+i;
        p.value=40000+1500*i;
        if (!validPlane(p.plane,true) || validPlane(p.plane,false) || isMask(p.plane) ||
            layerBit(p.plane)!=(1u<<(24+i)) || f.stroke(r.revision,p,trace[])!=ok) return 3;
    }
    const before=ground(*r,128,64);
    if (!before.valid || !before.weights[0] || !before.weights[1] || !before.weights[2] ||
        !before.weights[3] || !before.scatter || !before.slope || !before.erosion || !before.wetness) return 4;
    p.plane=Plane.height;p.size=34;p.value=65535;
    if (f.stroke(r.revision,p,trace[])!=ok) return 5;
    const raised=ground(*r,128,64);
    if (raised.slope!=before.slope || !raised.elevation || raised.weights!=before.weights ||
        raised.scatter!=before.scatter || raised.erosion!=before.erosion || raised.wetness!=before.wetness) return 6;
    if (f.step(true,r.revision)!=ok || ground(*r,128,64)!=before || f.step(false,r.revision)!=ok) return 7;
    r.locked=layerBit(Terrain.wetness);
    p.plane=Terrain.wetness;
    if (f.begin(r.revision,p)!=Status.locked) return 8;
    r.locked=0;
    d.book.layer=Terrain.wetness;d.book.selection=Area(101,38,151,82);
    const keep=r.scalar(Terrain.wetness,151,74);
    if (!link.start(d,Permission.live,77) || !message("paint-info","\"terrain\":true") ||
        !message("paint-info","\"onMask\":false") ||
        !message("paint-stroke 77 12 1 47 0 #000000 65535 42 1 1 1 0.1 24 0 1 150 74 1 0","\"revision\":13") ||
        r.scalar(Terrain.wetness,151,74)!=keep || r.scalar(Terrain.wetness,150,74)!=65535) return 9;
    link.stop();
    d.book.selection=Area.init;
    p.plane=Terrain.grass;p.tip=Tip.solid;
    p.clip=Area(0,0,91,128);
    if (f.stroke(r.revision,p,trace[])!=ok || ground(*r,128,64)!=raised) return 10;
    foreach(y;0..128) foreach(x;0..256) if (!ground(*r,x,y).valid) return 11;
    auto path="ridge.gastiles"w.ptr;
    TerrainTask task;
    bool complete;
    if (!task.start(*f,d.book.path.ptr,path,true)) return 12;
    scope(exit) { if (task.busy) task.finish(complete,true); }
    if (task.start(*f,d.book.path.ptr,path,true) || r.revision!=14) return 17;
    // Keep an independent read-only copy of the exact snapshot for comparison.
    import studio.paintfile : PaintFile;
    PaintFile snapshot;
    scope(exit) snapshot.close();
    if (!f.saveCopy("snapshot.gaspaint"w.ptr) || snapshot.open("snapshot.gaspaint"w.ptr,true)!=ok ||
        f.step(true,r.revision)!=ok || r.revision!=15 || !task.finish(complete,true) || !complete ||
        matchesTerrain(*r,path) || !matchesTerrain(snapshot.image,path) || exportTerrain(*r,path)) return 18;
    if (auto q=seams(path)) return q;
    d.close();
    if (!d.open("snapshot.gaspaint"w.ptr) || !matchesTerrain(d.book.file.image,path) ||
        !task.start(d.book.file,d.book.path.ptr,path,false) || !task.finish(complete,true) || !complete) return 13;
    Block bytes;
    scope(exit)bytes.free();
    if (!readProject(path,bytes)) return 14;
    bytes.bytes[$-29]^=0x40;
    if (!writeFile("broken.gastiles"w.ptr,bytes.bytes,false) ||
        matchesTerrain(d.book.file.image,"broken.gastiles"w.ptr)) return 15;
    if (d.book.file.step(true,d.book.file.image.revision)!=ok ||
        matchesTerrain(d.book.file.image,path)) return 16;
    return 0;
}
extern(C) void groundEntry(){ExitProcess(run());}
