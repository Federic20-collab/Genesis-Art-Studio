// SPDX-License-Identifier: CC0-1.0
module studio.editor;

import studio.curves;
import studio.view;

enum Tool { curve, edit, pan }
enum Part { none, draw, start, end, first, second, body, width }

private struct Change
{
    int index;
    Stroke before, after;
}

struct Editor
{
    enum historyLimit = 128;
    Stroke[maxCurves] strokes;
    int count;
    int selected = -1;
    Tool tool;
    Part part;
    Style pen;
    bool full;

    private uint nextId = 1;
    private Point origin;
    private Stroke original;
    private Style oldPen;
    private int prior;
    private Change[historyLimit] history;
    private int cursor, used;
    private Samples scratch;

    bool canUndo() const { return cursor > 0; }
    bool canRedo() const { return cursor < used; }
    bool busy() const { return part != Part.none; }
    Style style() const { return selected >= 0 ? strokes[selected].style : pen; }

    private void record(int index, Stroke before, Stroke after)
    {
        if (before == after) return;
        if (cursor == historyLimit)
        {
            foreach (i; 1 .. historyLimit) history[i-1] = history[i];
            --cursor;
        }
        history[cursor++] = Change(index,before,after);
        used = cursor;
    }

    private void apply(int index, Stroke from, Stroke to)
    {
        full = false;
        if (!to.id)
        {
            foreach (i; index+1 .. count) strokes[i-1] = strokes[i];
            --count;
            selected = -1;
            return;
        }
        if (!from.id)
        {
            for (int i = count; i > index; --i) strokes[i] = strokes[i-1];
            ++count;
        }
        strokes[index] = to;
        selected = index;
        pen = to.style;
    }

    void undo()
    {
        if (busy() || !canUndo()) return;
        const c = &history[--cursor];
        apply(c.index,c.after,c.before);
    }

    void redo()
    {
        if (busy() || !canRedo()) return;
        const c = &history[cursor++];
        apply(c.index,c.before,c.after);
    }

    void erase()
    {
        if (busy() || selected < 0) return;
        record(selected,strokes[selected],Stroke.init);
        apply(selected,strokes[selected],Stroke.init);
    }

    void setProfile(Profile profile)
    {
        if (busy()) return;
        pen.profile = profile;
        if (selected < 0) return;
        const old = strokes[selected];
        strokes[selected].style.profile = profile;
        record(selected,old,strokes[selected]);
    }

    void beginWidth()
    {
        if (busy()) return;
        part = Part.width;
        oldPen = pen;
        if (selected >= 0) original = strokes[selected];
    }

    void previewWidth(int width)
    {
        if (part != Part.width) return;
        pen.width = width < minWidth ? minWidth : (width > maxWidth ? maxWidth : width);
        if (selected >= 0) strokes[selected].style.width = pen.width;
    }

    void stepWidth(int delta)
    {
        if (busy()) return;
        beginWidth();
        previewWidth(style().width + delta);
        finish();
    }

    // Test in screen units so that the grip remains usable at either zoom limit.
    Part grip(ref const View view, Point p, bool handlesFirst = false) const
    {
        if (selected < 0 || tool == Tool.pan) return Part.none;
        const s = &strokes[selected];
        double best = 9*9;
        Part hit;
        foreach (kind; [Part.start, Part.end, Part.first, Part.second])
        {
            const handle = kind == Part.first || kind == Part.second;
            const location = kind == Part.start ? s.a : (kind == Part.end ? s.b :
                             (kind == Part.first ? s.h1 : s.h2));
            const delta = minus(p,view.screen(location));
            const d = dot(delta,delta);
            if (d < best || (handlesFirst && handle && d < 81 && hit < Part.first))
            {
                hit = kind;
                best = d;
            }
        }
        return hit;
    }

    int pick(ref const View view, Point p)
    {
        const point = view.document(p);
        if (!inPage(point)) return -1;
        foreach_reverse (i; 0 .. count)
            if (scratch.hit(strokes[i],point,5/view.scale(),view.zoom)) return i;
        return -1;
    }

    bool begin(ref const View view, Point p, bool shift = false)
    {
        if (busy() || tool == Tool.pan) return false;
        full = false;
        origin = view.document(p);
        prior = selected;
        part = grip(view,p,shift);
        if (part == Part.none)
        {
            selected = pick(view,p);
            if (selected >= 0) part = Part.body;
            else
            {
                if (tool != Tool.curve || !inPage(origin)) return false;
                if (count == maxCurves)
                {
                    full = true;
                    return false;
                }
                selected = count++;
                part = Part.draw;
                original = Stroke.init;
                auto s = &strokes[selected];
                s.id = nextId;
                s.style = pen;
                s.span(origin,origin);
                return true;
            }
        }
        original = strokes[selected];
        pen = original.style;
        return true;
    }

    void move(ref const View view, Point p)
    {
        if (part == Part.none || part == Part.width) return;
        const pos = view.document(p);
        auto d = minus(pos,origin);
        auto s = &strokes[selected];
        final switch (part)
        {
            case Part.draw: s.span(origin,onPage(pos)); break;
            case Part.first: s.h1 = plus(original.h1,d); break;
            case Part.second: s.h2 = plus(original.h2,d); break;
            case Part.start:
                s.a = onPage(plus(original.a,d));
                s.h1 = plus(original.h1,minus(s.a,original.a));
                break;
            case Part.end:
                s.b = onPage(plus(original.b,d));
                s.h2 = plus(original.h2,minus(s.b,original.b));
                break;
            case Part.body:
                const a = original.a, b = original.b;
                d.x = clamp(d.x, -(a.x < b.x ? a.x : b.x), Sheet.width-(a.x > b.x ? a.x : b.x));
                d.y = clamp(d.y, -(a.y < b.y ? a.y : b.y), Sheet.height-(a.y > b.y ? a.y : b.y));
                s.a = plus(a,d);
                s.b = plus(b,d);
                s.h1 = plus(original.h1,d);
                s.h2 = plus(original.h2,d);
                break;
            case Part.width: case Part.none: break;
        }
    }

    void cancel()
    {
        if (!busy()) return;
        if (part == Part.width) pen = oldPen;
        if (part == Part.draw)
        {
            --count;
            selected = prior;
        }
        else if (selected >= 0) strokes[selected] = original;
        part = Part.none;
    }

    void finish()
    {
        if (!busy()) return;
        if (part == Part.draw)
        {
            const s = &strokes[selected];
            if (length(minus(s.a,s.b)) < 0.01)
            {
                cancel();
                selected = -1;
                return;
            }
            ++nextId;
        }
        if (selected >= 0) record(selected,original,strokes[selected]);
        part = Part.none;
    }
}
