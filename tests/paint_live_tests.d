// SPDX-License-Identifier: 0BSD
module paint_live_tests;

import studio.desktop;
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
    return 0;
}
extern(C) void paintLiveEntry() { ExitProcess(exercise()); }
