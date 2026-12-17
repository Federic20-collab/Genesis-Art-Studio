// SPDX-License-Identifier: 0BSD
module bridge_fixture;

// Run a private Live session on standard streams. No connection to a
// drawing window is needed, even if the user has a Live session open.
import core.sys.windows.windef;
import core.sys.windows.winbase;
import studio.document;
import studio.editor;
import studio.pose : PoseEditor;
import studio.live;
import studio.desktop : Desktop;
import studio.paintlive : PaintSession, Permission;
import studio.workspace : Renderer;
import studio.platform.png : CanvasProbe;
import studio.platform.direct2d : Pixels;
import core.sys.windows.winnt : LARGE_INTEGER;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize;
import studio.platform.png : renderPng, renderPixels, tracePixel, renderStrip, renderTile, renderOverview;
import studio.platform.files;

private __gshared Editor editor;
private __gshared Document verify;
private __gshared Session session;
private __gshared PaintSession paints;
private __gshared Desktop desk;
private __gshared CanvasProbe probe;
private __gshared Renderer renderer;
private enum window = Pixels(720,460);

private uint tick()
{
    LARGE_INTEGER n;
    if (!QueryPerformanceCounter(&n)) ExitProcess(30);
    return cast(uint)n.QuadPart;
}
private __gshared PoseEditor pose;
private __gshared Block baseline;
private __gshared char[liveLineBytes] input, output;
private enum project = "bridge-test.genart"w;

// Simulate a host with one comparison pane, outside any artist's session.
private struct Review
{
    bool occupied;

    bool show(const(uint)[] ids)
    {
        if (occupied || ids.length != 2 || ids[0] != 7 || ids[1] != 13) return false;
        occupied = true;
        return true;
    }
}

private __gshared Review review;

private bool exchange(HANDLE sink, size_t length)
{
    auto w = Writer(output[]);
    // Only the isolated fixture can simulate the artist opening the tool.
    bool saved;
    if (input[0..length] == "fixture-paint\n")
    {
        if (!desk.create("bridge-test.gaspaint"w.ptr,false,512,512) ||
            !paints.start(desk,Permission.live,713)) return false;
        w.add("ready");
    }
    else if (input[0..length] == "fixture-project\n")
    {
        import studio.desktop : DeskAction;
        import studio.atlas : Shape;
        if (!desk.create("bridge-block.gaspaint"w.ptr,true,384,256)) return false;
        desk.choose(DeskAction.linkMap,0);
        desk.choose(DeskAction.geometry,Shape.block);
        if (!paints.start(desk,Permission.live,714,true)) return false;
        w.add("ready");
    }
    else if (input[0..length] == "fixture-task\n")
    {
        import studio.desktop : DeskAction;
        import studio.raster : Area;
        if(!desk.create("route-a.gaspaint"w.ptr,false,256,256)) return false;
        desk.choose(DeskAction.plane,1);
        desk.choose(DeskAction.lock,0);
        desk.book.selection=Area(64,64,128,128);
        if(!desk.checkpoint("Cotton fold.gastask"w.ptr) ||
           !paints.start(desk,Permission.live,715)) return false;
        w.add("ready");
    }
    else if (input[0..length]=="fixture-next-client\n" || input[0..length]=="fixture-rollback\n")
    {
        const rollback=input[0..length]=="fixture-rollback\n";
        auto r=&desk.book.file.image;
        if(desk.sharing || r.revision!=1 || !r.pixel(1,96,96).a || r.locked!=1) return false;
        foreach(y;0..256) foreach(x;0..256)
            if(r.pixel(0,x,y).a || (!desk.book.selection.contains(x,y) && r.pixel(1,x,y).a)) return false;
        if(!desk.resumeTask("Cotton fold.gastask"w.ptr,rollback?"rollback.gaspaint"w.ptr:"route-b.gaspaint"w.ptr) ||
            desk.sharing || desk.book.file.image.revision || desk.book.file.image.pixel(1,96,96).a ||
            !paints.start(desk,rollback?Permission.inspect:Permission.live,rollback?717:716)) return false;
        w.add("ready");
    }
    else if (input[0..length] == "fixture-takeover\n")
    {
        paints.stop();
        w.add("revoked");
    }
    else if (length>=6 && input[0..6] == "paint-")
    {
        const received = tick();
        if (paints.request(input[0..length],w))
        {
            const durable = tick();
            if (!renderer.paintDesktop(null,window,desk)) return false;
            const frame = tick();
            if (w.failed || !w.used || output[w.used-1]!='}') return false;
            --w.used;
            w.add(",\"received\":"); w.number(received);
            w.add(",\"durable\":"); w.number(durable);
            w.add(",\"frame\":"); w.number(frame); w.put('}');
        }
    }
    else if (input[0..length] == "fixture-toggle-pose\n")
    {
        if (pose.editing) pose.close(true);
        else if (!pose.begin(editor.layers.page,session.guides.figures,session.guides.landmarks)) return false;
        w.add("toggled");
    }
    else if (input[0..length] == "fixture-lock-pose\n")
    {
        if (!pose.configure(true,1)) return false;
        w.add("locked");
    }
    else if (input[0..length] == "fixture-limit-pose\n")
    {
        import studio.pose : Bend;
        if (!pose.setBend(2,Bend(-1,90))) return false;
        w.add("limited");
    }
    else saved = session.request(input[0..length],w,project.ptr,baseline,editor,false,&review.show);
    if (saved && length >= 12 && input[0..12] == "resolve-edit")
    {
        // verify still holds the last approved drawing read from disk.
        editor.undo();
        if (verify.count != editor.count || verify.layers != editor.layers || !editor.canRedo()) return false;
        foreach (i; 0 .. editor.count)
            if (!editor.strokes[i].equivalent(verify.items[i])) return false;
        editor.redo();
        // Compare the entire redone state with the newly committed disk image below.
        if (editor.canRedo() || !editor.canUndo() || editor.dirty()) return false;
    }
    w.put('\n');
    const conflict = w.used >= 9 && output[0..9] == "conflict ";
    if (w.failed || unchanged(project.ptr,baseline) == conflict ||
        (!conflict && !loadProject(project.ptr,verify)) || verify.count != editor.count ||
        verify.layers != editor.layers || editor.dirty()) return false;
    foreach (i; 0 .. editor.count)
        if (!editor.strokes[i].equivalent(verify.items[i])) return false;
    DWORD wrote;
    return WriteFile(sink,output.ptr,cast(uint)w.used,&wrote,null) && wrote == w.used;
}

private int runTests()
{
    if (CoInitializeEx(null,2)<0) return 7;
    scope(exit) CoUninitialize();
    desk.resize(window.w,window.h,96);
    if (!renderer.initialize() || !renderer.attachProbe(probe,window)) return 8;
    scope(exit) { renderer.close(); probe.close(); }
    auto source = GetStdHandle(STD_INPUT_HANDLE), sink = GetStdHandle(STD_OUTPUT_HANDLE);
    if (source == INVALID_HANDLE_VALUE || sink == INVALID_HANDLE_VALUE) return 1;
    auto w = Writer(output[]);
    if (!serialize(w,null) || !writeFile(project.ptr,output[0..w.used],false) ||
        !loadProject(project.ptr,verify,&baseline)) return 2;
    session.revision = 100;
    session.pose = &pose;
    session.preview.render = &renderPng;
    session.trace = &tracePixel;
    session.strip = &renderStrip;
    session.tile = &renderTile;
    session.overview = &renderOverview;
    session.renderPixels = &renderPixels;
    size_t used;
    for (;;)
    {
        DWORD n;
        if (!ReadFile(source,input.ptr+used,cast(uint)(input.length-used),&n,null) || !n) break;
        used += n;
        size_t start;
        foreach (i; 0 .. used) if (input[i] == '\n')
        {
            if (start) return 3;
            if (!exchange(sink,i+1)) return 4;
            start = i+1;
        }
        if (start != 0 && start != used || used == input.length && !start) return 5;
        if (start) used = 0;
    }
    return used ? 6 : 0;
}

extern(C) void bridgeTestEntry()
{
    const code = runTests();
    paints.stop();
    desk.close();
    session.preview.clear();
    session.discardProposal();
    session.clearScene();
    session.samples.clear();
    baseline.free();
    ExitProcess(code);
}
