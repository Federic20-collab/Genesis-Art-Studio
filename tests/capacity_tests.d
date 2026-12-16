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

extern(C) void capacityTestEntry()
{
    auto code = measure(512);
    if (!code && maxCurves > 512) code = measure(maxCurves);
    ExitProcess(code);
}
