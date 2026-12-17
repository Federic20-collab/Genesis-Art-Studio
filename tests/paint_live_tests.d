// SPDX-License-Identifier: 0BSD
module paint_live_tests;

import studio.desktop;
import studio.atlas : Shape;
import studio.paintlive;
import studio.document : Writer;
import studio.raster : Area, Plane, Status, Effect, Finish, maskBase;
import core.sys.windows.winbase : ExitProcess;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
import studio.platform.png : CanvasProbe;
import studio.workspace : Renderer;
import studio.platform.direct2d : Pixels;

private __gshared Desktop d;
private __gshared PaintSession link;
private __gshared char[65536] buffer;
private __gshared Renderer renderer;
private __gshared CanvasProbe probe;
private __gshared size_t size;

private bool request(const(char)[] input)
{
    auto w = Writer(buffer[]);
    auto result = link.request(input,w);
    if (w.failed || !w.used) ExitProcess(60);
    size = w.used;
    return result;
}
private bool reply(string s)
{
    if (size < s.length) return false;
    foreach (i;0..size-s.length+1)
    {
        bool match = true;
        foreach (j,c;s) if (buffer[i+j] != c) { match=false; break; }
        if (match) return true;
    }
    return false;
}
private enum red = " 0 0 #f52336 0 48 1 1 1 0.1 90 0 2 60 60 1 0 127 127 1 20";
private int exercise()
{
    if (CoInitializeEx(null,2)<0) return 1;
    scope(exit) CoUninitialize();
    if (!d.create("session.gaspaint"w.ptr,true,256,256)) return 2;
    scope(exit) { link.stop(); d.close(); }
    d.book.selection = Area(64,64,128,128);
    d.resize(1280,790,96);
    if (!link.start(d,Permission.inspect,14)) return 3;
    if (request("paint-info\n") || !reply("\"scope\":[64,64,128,128]") || !reply("\"mode\":\"inspect\"")) return 4;
    if (request("paint-stroke 14 0 1"~red) || !reply("error read-only")) return 5;
    if (request("paint-sample 14 0 63 64") || !reply("error bounds")) return 6;
    if (request("paint-view 14 0 64 64 65 64 64 0") || !reply("error bounds")) return 7;
    link.stop();
    if (!link.start(d,Permission.propose,15)) return 8;
    if (!request("paint-stroke 15 0 1"~red) || !d.proposed || !reply("\"proposal\":1") ||
        d.book.file.image.revision || !d.book.file.image.active) return 9;
    if (d.book.display(63,64,false) || d.book.display(128,127,false) ||
        d.book.display(64,64,false) != 0xfff52336 || d.book.display(64,64,false,true)) return 10;
    if (request("paint-stroke 15 0 1"~red) || !reply("\"duplicate\":true")) return 11;
    if (request("paint-stroke 15 0 1"~red~" ") || !reply("error id-already-used")) return 36;
    if (request("paint-stroke 15 0 2"~red) || !reply("error awaiting-owner")) return 12;
    if (request("paint-sample 15 0 127 127") || !reply("\"originalArgb\":0")) return 13;
    if (request("paint-view 15 0 64 64 64 64 32 0") || !reply("\"pixelWidth\":32") ||
        !reply("\"crop\":[64,64,128,128]") || !reply("\"image\":\"iVBORw0KGgo")) return 14;
    const window = Pixels(1280,790);
    if (!renderer.initialize() || !renderer.attachProbe(probe,window)) return 15;
    scope(exit) {renderer.close();probe.close();}
    if (!renderer.paintDesktop(null,window,d)) return 16;
    d.compareOriginal = true; d.repaint();
    if (link.resolve(true) || !renderer.paintDesktop(null,window,d)) return 17;
    if (!link.resolve(false) || d.book.display(64,64,false) || d.proposed) return 18;
    if (!request("paint-stroke 15 0 3"~red) || !link.resolve(true) || d.book.file.image.revision != 1) return 19;
    if (request("paint-stroke 15 0 3"~red) || !reply("\"duplicate\":true")) return 20;
    if (!request("paint-stroke 15 1 4"~red)) return 21;
    link.stop();
    if (d.sharing || d.proposed || d.book.file.image.active || d.book.file.image.revision != 1) return 22;
    if (request("paint-stroke 15 1 5"~red) || !reply("error scope")) return 23;
    d.choose(DeskAction.plane,Plane.height);
    if (!link.start(d,Permission.live,16)) return 24;
    if (request("paint-stroke 15 1 5"~red) || !reply("error session")) return 25;
    if (request("paint-stroke 16 1 1"~red) || !reply("error target")) return 26;
    if (request("paint-view 16 0 64 64 64 64 64 0") || !reply("error stale")) return 27;
    d.book.selection = Area(80,80,120,120);
    if (request("paint-info") || !reply("error scope")) return 28;
    d.book.selection = Area(64,64,128,128);
    char[240] line = void;
    foreach (i;1u..1001u)
    {
        auto w = Writer(line[]);
        w.add("paint-stroke 16 "); w.number(i); w.put(' '); w.number(i);
        w.add(" 16 0 #000000 "); w.number(32768+i);
        w.add(" 8 1 1 1 0.2 2 0 1 "); w.number(64+i%64);
        w.add(" 84 1 "); w.number((i*37)%95);
        if (w.failed || !request(line[0..w.used]) || d.book.file.image.revision != i+1) return 29;
        if (request(line[0..w.used]) || !reply("\"duplicate\":true") ||
            d.book.file.image.revision != i+1) return 30;
        if (i==1 && (!renderer.paintDesktop(null,window,d) ||
            d.book.file.image.scalar(Plane.height,65,84) != 32769)) return 31;
    }
    if (d.book.file.image.scalar(Plane.height,63,84) ||
        d.book.file.image.scalar(Plane.roughness,80,84) || d.book.file.image.pixel(0,63,84).a) return 32;
    link.stop();
    d.close();
    if (!d.open("session.gaspaint"w.ptr) || d.book.file.image.revision!=1001 ||
        d.book.file.image.scalar(Plane.height,104,84)!=33768 || d.book.file.lastTag!=1000) return 33;
    if (d.book.file.step(true,1001)!=Status.ok ||
        d.book.file.image.scalar(Plane.height,104,84)==33768) return 34;
    if (d.book.file.step(false,1002)!=Status.ok ||
        d.book.file.image.scalar(Plane.height,104,84)!=33768) return 35;
    d.choose(DeskAction.plane,0);
    if (!link.start(d,Permission.propose,17)) return 37;
    if (!request("paint-brush 17 1003 1 0 7 #0099ff 0 12 0.9 1 1 0.1 12 0 0.4 0 0.8 1 27 1 2 88 88 1 0 180 120 1 65")) return 38;
    const tip=d.book.display(180,120,false);
    if (!tip || !d.proposed || !link.resolve(true) || d.book.display(180,120,false)!=tip) return 39;
    link.stop();
    d.close();
    if (!d.open("session.gaspaint"w.ptr) || d.book.display(180,120,false)!=tip) return 40;
    Finish f;
    f.flags=Effect.mask|Effect.keepAlpha|Effect.protectMask|Effect.grade;
    f.light=-20;
    auto file=&d.book.file;
    if (file.finish(1004,0,f)!=Status.ok || file.image.scalar(Plane.height,104,84)!=33768) return 41;
    d.book.layer=maskBase;
    if (!link.start(d,Permission.live,18) || request("paint-info") ||
        !reply("\"onMask\":true") || !reply("\"masked\":true") || !reply("\"protectMask\":true") ||
        !reply("\"alphaLocked\":true") || !reply("\"graded\":true")) return 42;
    if (!request("paint-stroke 18 1005 1 24 0 #000000 65535 20 1 1 1 0.1 12 0 1 180 120 1 0") ||
        request("paint-sample 18 1006 180 120") || !reply("\"planeValue\":65535") ||
        !reply("\"argb\":0") || !file.image.pixel(0,180,120).a) return 43;
    link.stop();
    d.book.layer=0;
    if (!link.start(d,Permission.live,19)) return 44;
    const saved=file.image.pixel(0,180,120);
    if (request("paint-stroke 19 1006 1 0 0 #ff3300 0 8 1 1 1 0.1 12 0 1 180 120 1 0") ||
        saved!=file.image.pixel(0,180,120) || file.image.revision!=1006) return 45;
    link.stop();
    f.flags=Effect.grade|Effect.adjustment;
    d.book.layer=1;
    if (file.finish(1006,1,f)!=Status.ok || link.start(d,Permission.live,20) ||
        !link.start(d,Permission.inspect,21)) return 46;
    link.stop();
    if(!d.create("projection.gaspaint"w.ptr,true,384,256)) return 61;
    d.choose(DeskAction.linkMap,0);
    d.choose(DeskAction.geometry,Shape.block);
    auto b=d.book;
    auto r=&b.file.image;
    if(!link.start(d,Permission.propose,22,true) || request("paint-info") ||
        !reply("\"mapping\":\"block\"") || !reply("\"camera\":0") ||
        !reply("\"writeBounds\":[0,0,384,256]")) return 62;
    enum stripe=" 1 0 0 #91B365 0 24 1 1 1 0.1 12 0 0.4 0 0 7 27 0 2 133 178 1 0 251 178 1 60";
    if(request("paint-linked 22 1"~stripe) || !reply("error mapping")) return 63;
    if(!request("paint-project-linked 22 1"~stripe) || !reply("\"proposal\":1") ||
        !r.scalar(16,123,64) || !r.scalar(16,251,64) || r.scalar(16,123,64,true)) return 64;
    if(request("paint-sample 22 1 191 178") || !reply("\"hit\":true") ||
        !reply("\"uv\":[123,") || !reply("\"face\":0")) return 65;
    if(request("paint-view 22 1 130 140 128 80 128 5") || !reply("\"image\"")) return 66;
    if(request("paint-sample 22 1 0 0") || !reply("\"hit\":false") || reply("planeValue")) return 67;
    if(!link.resolve(false) || r.scalar(16,123,64) || r.revision!=1) return 68;
    link.stop();
    d.choose(DeskAction.faceOnly);
    if(!link.start(d,Permission.live,23) || request("paint-info") ||
        !reply("\"faceOnly\":0") || !reply("\"writeBounds\":[0,0,128,128]")) return 69;
    if(request("paint-project-linked 23 1"~stripe) || !reply("error target")) return 70;
    if(!request("paint-project 23 1"~stripe) || r.revision!=2 || !r.pixel(0,123,64).a ||
        r.pixel(0,251,64).a || r.scalar(16,123,64)) return 71;
    if(request("paint-sample 23 2 192 178") || !reply("\"hit\":false") || reply("uv")) return 72;
    if(request("paint-view 23 2 0 0 384 256 384 4") || !reply("error target")) return 73;
    b.face=1;
    if(request("paint-info") || !reply("error scope")) return 74;
    link.stop();
    d.choose(DeskAction.geometry,Shape.islands);
    if(!link.start(d,Permission.inspect,24) || request("paint-info") ||
        !reply("\"scope\":[128,0,256,128]") || request("paint-sample 24 2 127 63") || !reply("error bounds")) return 75;
    link.stop();
    d.choose(DeskAction.geometry,Shape.sphere);
    if(link.start(d,Permission.propose,25) || !link.start(d,Permission.inspect,26) ||
        request("paint-info") || !reply("\"mapping\":\"sphere\"") || reply("faceOnly")) return 76;
    if(request("paint-project 26 2"~stripe) || !reply("error read-only")) return 77;
    link.stop();
    d.choose(DeskAction.geometry,Shape.flat);
    if(!link.start(d,Permission.live,27) || request("paint-project 27 2"~stripe) || !reply("error mapping")) return 78;
    if(d.checkpoint("not-authorized.gastask"w.ptr)) return 79;
    link.stop();
    d.choose(DeskAction.geometry,Shape.block);
    d.choose(DeskAction.faceOnly);
    d.choose(DeskAction.nextLight,1);
    d.choose(DeskAction.lock,Plane.metallic);
    d.choose(DeskAction.tip,1);
    d.brush.size=46;
    d.autoTilt=true;
    if(d.checkpoint("bad.name.gastask"w.ptr) || !d.checkpoint("Edge detail.gastask"w.ptr) ||
        d.checkpoint("Edge detail.gastask"w.ptr)) return 80;
    const savedID=d.book.task.id;
    const locked=d.book.file.image.locked;
    const viewLight=d.book.lighting;
    d.choose(DeskAction.geometry,Shape.flat);
    d.choose(DeskAction.lock,Plane.metallic);
    if(!link.start(d,Permission.inspect,28) || request("paint-info") ||
        !reply("\"sameTarget\":false") || !reply("\"name\":\"Edge detail\"")) return 81;
    if(d.resumeTask("Edge detail.gastask"w.ptr,"denied.gaspaint"w.ptr)) return 82;
    link.stop();
    import studio.platform.files : Block,readProject,writeFile;
    Block bytes;scope(exit) bytes.free();
    if(!readProject("Edge detail.gastask"w.ptr,bytes)) return 83;
    bytes.bytes[$-1]^=1;
    if(!writeFile("damaged.gastask"w.ptr,bytes.bytes,false) ||
        d.resumeTask("damaged.gastask"w.ptr,"work.gaspaint"w.ptr) ||
        d.resumeTask("Edge detail.gastask"w.ptr,"session.gaspaint"w.ptr)) return 84;
    if(!d.resumeTask("Edge detail.gastask"w.ptr,"work.gaspaint"w.ptr) || d.sharing ||
        d.book.task.id!=savedID || !d.book.projecting || !d.book.solo || d.book.face!=1 ||
        d.book.lighting!=viewLight || d.book.file.image.locked!=locked ||
        !d.autoTilt || d.brush.size!=46 || !d.book.file.image.pixel(0,123,64).a ||
        d.book.file.image.pixel(0,251,64).a) return 85;
    if(!link.start(d,Permission.live,29) || request("paint-info") || !reply("\"lastEditId\":0") ||
       !reply("\"sameTarget\":true") || !reply("\"checkpointRevision\":2") ||
       reply("gastask") || reply("gaspaint") || reply("work.")) return 86;
    if(request("paint-project 27 2"~stripe) || !reply("error session")) return 87;
    if(!request("paint-project 29 2"~stripe) || !d.book.file.image.pixel(0,251,64).a ||
       request("paint-info") || !reply("\"revision\":3") || !reply("\"lastEditId\":1")) return 88;
    link.stop();
    if(!d.resumeTask("Edge detail.gastask"w.ptr,"rollback.gaspaint"w.ptr) ||
       d.book.file.image.pixel(0,251,64).a || d.book.file.image.revision!=2) return 89;
    return 0;
}
extern(C) void paintLiveEntry() { ExitProcess(exercise()); }
