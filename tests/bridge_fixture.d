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
import studio.platform.png : renderPng, renderPixels, tracePixel, renderStrip, renderTile, renderOverview;
import studio.platform.files;

private __gshared Editor editor;
private __gshared Document verify;
private __gshared Session session;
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
    if (input[0..length] == "fixture-toggle-pose\n")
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
    session.preview.clear();
    session.discardProposal();
    session.clearScene();
    session.samples.clear();
    baseline.free();
    ExitProcess(code);
}
