// SPDX-License-Identifier: 0BSD
module capacity_tests;

import studio.curves;
import studio.document : Writer;
import studio.editor : Editor;
import studio.live : LiveArea;
import studio.objects : VersionChanges, ChangeKind;
import studio.selection : Selection;
import studio.view : Point, Page;
import core.sys.windows.winbase;
import core.sys.windows.winnt : LARGE_INTEGER;
import core.sys.windows.windef : DWORD;

private __gshared Editor model;
private __gshared Stroke[maxCurves] old, now;
private __gshared VersionChanges changes;

// Time identical operations on both revisions. Only correctness is a pass
// condition. Machine load, hardware and clock frequency affect durations.
private int measure(int count)
{
    auto before = old[0..count], after = now[0..count];
    Selection all;
    foreach (i; 0 .. count)
    {
        auto s = &before[i];
        *s = Stroke.init;
        s.id = uint.max-1-i*37;
        s.span(Point(10+i%400,100),Point(550+i%400,200));
        s.defaultName();
        after[i] = *s;
        all.add(i);
    }
    model.load(before);
    after[count-1].h2.y += 15;
    LARGE_INTEGER hz, start, end;
    if (!QueryPerformanceFrequency(&hz) || hz.QuadPart <= 0) return 1;
    char[240] line = void;
    auto w = Writer(line[]);
    w.add("Capacity  objects="); w.number(count);
    foreach (op; 0 .. 3)
    {
        enum repeats = 100;
        long[5] times;
        foreach (pass; 0 .. 6)
        {
            if (!QueryPerformanceCounter(&start)) return 2;
            foreach (k; 0 .. repeats)
            {
                if (op == 0)
                {
                    changes.compare(after,before);
                    if (changes.count != 1 || changes.rows[0].current != count-1 ||
                        changes.rows[0].kind != ChangeKind.changed) return 3;
                }
                else if (op == 1)
                {
                    auto remapped = all.remap(before,after);
                    if (remapped.primary != count-1 || remapped.parts.count != count) return 4;
                }
                else
                {
                    LiveArea area;
                    area.capture(model,after,Page.init);
                    if (!area.available(Page.init) || area.paths.left != after[count-1].a.x ||
                        area.paths.right != after[count-1].b.x) return 5;
                }
            }
            if (!QueryPerformanceCounter(&end)) return 6;
            if (!pass) continue; // Warm up outside the sample.
            auto duration = end.QuadPart-start.QuadPart;
            int at = pass-1;
            while (at && times[at-1] > duration)
            {
                times[at] = times[at-1];
                --at;
            }
            times[at] = duration;
        }
        w.add(op == 0 ? "  compare=" : op == 1 ? "  remap=" : "  live-area=");
        w.number(cast(uint)(times[2]*1_000_000_000.0/hz.QuadPart/repeats+0.5));
        w.add(" ns");
    }
    w.add("\n");
    DWORD wrote;
    if (w.failed || !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),line.ptr,cast(uint)w.used,&wrote,null) ||
        wrote != w.used) return 7;
    return 0;
}

// Time the click through nested hollow contours to the filled object
// below them, including editor picking and visibility rules.
private int pickTime()
{
    foreach (i, ref s; old)
    {
        s = Stroke.init;
        s.id = cast(uint)(i+1);
        s.style.paint.solid = i == 0;
        s.style.paint.outline = true;
        s.style.width = 3;
        const inset = (i%400)*0.75;
        s.loop.box(Point(20+inset,30+inset),Point(1580-inset,970-inset),false);
    }
    model.load(old[]);
    import studio.view : View;
    View view;
    view.resize(960,688,0,1);
    view.zoomAt(view.midpoint(),4);
    LARGE_INTEGER hz, start, end;
    if (!QueryPerformanceFrequency(&hz) || hz.QuadPart <= 0) return 8;
    long[5] times;
    foreach (pass; 0 .. 6)
    {
        if (!QueryPerformanceCounter(&start)) return 9;
        foreach (j; 0 .. 3)
            if (model.pick(view,view.screen(Point(800+j,500))) != 0) return 10;
        if (!QueryPerformanceCounter(&end)) return 11;
        if (!pass) continue;
        const elapsed = end.QuadPart-start.QuadPart;
        int k = pass-1;
        while (k && times[k-1] > elapsed) { times[k] = times[k-1]; --k; }
        times[k] = elapsed;
    }
    char[112] line = void;
    auto w = Writer(line[]);
    w.add("Hit tests  nested objects="); w.number(maxCurves);
    w.add(" pick="); w.number(cast(uint)(times[2]*1_000_000.0/hz.QuadPart/3+0.5));
    w.add(" us\n");
    DWORD wrote;
    if (w.failed || !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),line.ptr,cast(uint)w.used,&wrote,null) ||
        wrote != w.used) return 12;
    return 0;
}

// Use the full nested scene from pickTime. Timings are informational.
private int fullHistory()
{
    import studio.history : History;
    import studio.layers : maxLayers;
    const room = model.capacity();
    if (room.objects != maxCurves || room.freeObjects() || room.peakNodes != 4 ||
        room.fullPaths || room.firstFullId || room.freeLayers() != maxLayers-1 ||
        room.undo || room.redo || !model.selectId(1)) return 13;
    LARGE_INTEGER hz, start, end;
    if (!QueryPerformanceFrequency(&hz) || hz.QuadPart <= 0) return 14;
    foreach (i; 0 .. History.limit)
        if (!model.nudge(Point(i%2 ? -1 : 1,0))) return 15;
    enum repeats = 160;
    long[7] times;
    foreach (pass; 0 .. 8)
    {
        if (!QueryPerformanceCounter(&start)) return 16;
        foreach (j; 0 .. repeats)
            if (!model.nudge(Point(j%2 ? -1 : 1,0))) return 17;
        if (!QueryPerformanceCounter(&end)) return 18;
        if (!pass) continue;
        const elapsed = end.QuadPart-start.QuadPart;
        int k = pass-1;
        while (k && times[k-1] > elapsed) { times[k] = times[k-1]; --k; }
        times[k] = elapsed;
    }
    if (model.capacity().undo != History.limit || model.scene() != old[]) return 19;
    foreach (i; 0 .. History.limit) model.undo();
    if (model.canUndo() || model.capacity().redo != History.limit || model.scene() != old[]) return 20;
    char[112] line = void;
    auto w = Writer(line[]);
    w.add("Full history  objects="); w.number(maxCurves);
    w.add(" nudge="); w.number(cast(uint)(times[3]*1_000_000_000.0/hz.QuadPart/repeats+0.5));
    w.add(" ns\n");
    DWORD wrote;
    if (w.failed || !WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),line.ptr,cast(uint)w.used,&wrote,null) ||
        wrote != w.used) return 21;
    return 0;
}

extern(C) void capacityTestEntry()
{
    auto code = measure(512);
    if (!code && maxCurves > 512) code = measure(maxCurves);
    if (!code) code = pickTime();
    if (!code) code = fullHistory();
    ExitProcess(code);
}
