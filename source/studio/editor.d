// SPDX-License-Identifier: CC0-1.0
module studio.editor;

import studio.curves;
import studio.contour;
import studio.palette;
import studio.view;
import studio.transform;
import studio.nodes;

enum Tool { curve, edit, pan, ellipse, box, path, transformBox }
enum Part { none, draw, start, end, first, second, body, width, vertex, incoming, outgoing, place, transformBox }

private struct Change
{
    int index;
    Stroke before, after;
    ulong previous, revision;
    int destination = -1;
}

// Draw order increases from the back to the front of the picture.
void moveTo(Stroke[] list, int from, int to)
{
    if (from == to) return;
    auto item = list[from];
    if (from < to)
        for (int i = from; i < to; ++i) list[i] = list[i+1];
    else
        for (int i = from; i > to; --i) list[i] = list[i-1];
    list[to] = item;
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
    Contour draft;
    private int nodeIndex;
    private TransformDrag dragBox;

    bool transforming() const
    {
        return tool == Tool.transformBox && selected >= 0 && !protectedSelection();
    }

    bool transformRejected() const { return part == Part.transformBox && dragBox.rejected; }

    TransformFrame frame(ref const View view) const
    {
        if (part == Part.transformBox) return makeFrame(view,original,dragBox.bounds,dragBox.mapping);
        const s = &strokes[selected];
        return makeFrame(view,*s,boundsOf(*s));
    }

    bool changeGeometry(Mapping m)
    {
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        const before = strokes[selected];
        if (!m.apply(before,strokes[selected])) return false;
        record(selected,before,strokes[selected]);
        return true;
    }

    bool transformObject(double x, double y, double angle)
    {
        if (selected < 0) return false;
        Mapping m;
        m.pivot = boundsOf(strokes[selected]).center();
        m.sx = x;
        m.sy = y;
        m.angle(angle);
        return changeGeometry(m);
    }

    bool nudge(Point offset)
    {
        Mapping m;
        m.offset = offset;
        return changeGeometry(m);
    }

    private uint nextId = 1;
    private ulong current, saved, serial;

    bool dirty() const { return plotting() || current != saved; }
    ulong revision() const { return current; }

    void recover(const(Stroke)[] items, ref const Contour unfinished, Style style)
    {
        load(items);
        // Recovered work has no on-disk project baseline, even after Undo.
        saved = ulong.max;
        draft = unfinished;
        if (plotting())
        {
            pen = style;
            tool = Tool.path;
        }
    }
    private bool pendingRedo;
    bool protectRedo() const { return pendingRedo && canRedo(); }
    void markSaved() { saved = current; pendingRedo = false; }

    void load(const(Stroke)[] items)
    {
        count = cast(int)items.length;
        selected = -1;
        draft.count = cursor = used = 0;
        serial = current = saved = 0;
        pendingRedo = false;
        nextId = 1;
        pen = Style.init;
        tool = count ? Tool.edit : Tool.curve;
        part = Part.none;
        full = false;
        foreach (i, ref s; items)
        {
            strokes[i] = s;
            if (s.id >= nextId) nextId = s.id+1;
        }
    }

    // Even a hand-edited file with very large IDs must leave room for new objects.
    private void prepareId()
    {
        if (nextId == uint.max || !nextId) nextId = 1;
        for (;;)
        {
            bool taken;
            foreach (i; 0 .. count)
                if (strokes[i].id == nextId) { taken = true; break; }
            if (!taken) return;
            if (++nextId == uint.max) nextId = 1;
        }
    }

    int find(uint id) const
    {
        foreach (i; 0 .. count) if (strokes[i].id == id) return i;
        return -1;
    }

    bool selectId(uint id)
    {
        selected = find(id);
        if (selected < 0) return false;
        pen = strokes[selected].style;
        return true;
    }

    // A single replacement, insertion, deletion or move is undoable.
    // More complex external revisions start fresh history.
    void accept(const(Stroke)[] items)
    {
        const previous = selected >= 0 ? strokes[selected].id : 0;
        const oldTool = tool;
        const oldPen = pen;
        int n = cast(int)items.length;
        int i;
        while (i < n && i < count && strokes[i] == items[i]) ++i;
        if (i == n && i == count) return;
        const add = n > count, remove = n < count;
        bool one = n >= count-1 && n <= count+1;
        if (one && !add && !remove && strokes[i].id != items[i].id) one = false;
        for (int j = i+(add ? 0 : 1), k = i+(remove ? 0 : 1); one && j < count; ++j,++k)
            if (strokes[j] != items[k]) one = false;
        if (one)
        {
            const before = add ? Stroke.init : strokes[i];
            const after = remove ? Stroke.init : items[i];
            record(i,before,after);
            apply(i,before,after);
        }
        else if (count != n || !acceptReorder(items,i)) load(items);
        tool = oldTool;
        pen = oldPen;
        selectId(previous);
        markSaved();
    }

    private bool acceptReorder(const(Stroke)[] items, int first)
    {
        int last = count-1;
        while (last > first && strokes[last] == items[last]) --last;
        if (last == first) return false;
        // A single move rotates the changed subrange by exactly one step.
        bool up = strokes[first] == items[last];
        bool down = strokes[last] == items[first];
        foreach (j; first .. last)
        {
            if (up && strokes[j+1] != items[j]) up = false;
            if (down && strokes[j] != items[j+1]) down = false;
        }
        if (!up && !down) return false;
        const from = up ? first : last, to = up ? last : first;
        record(from,strokes[from],strokes[from],to);
        reorder(from,to);
        return true;
    }

    private void reorder(int from, int to)
    {
        moveTo(strokes[0..count],from,to);
        selected = to;
        pen = strokes[to].style;
    }

    bool protectedSelection() const
    {
        return selected >= 0 && !strokes[selected].editable();
    }

    bool toggleState(int index, bool lock)
    {
        if (busy() || plotting() || index < 0 || index >= count) return false;
        const before = strokes[index];
        auto s = &strokes[index];
        if (lock) s.locked = !s.locked;
        else s.hidden = !s.hidden;
        record(index,before,*s);
        return true;
    }

    bool arrange(int to)
    {
        if (busy() || plotting() || selected < 0 || protectedSelection() || to < 0 || to >= count || to == selected)
            return false;
        record(selected,strokes[selected],strokes[selected],to);
        reorder(selected,to);
        return true;
    }

    bool duplicate()
    {
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        if (count == maxCurves) { full = true; return false; }
        prepareId();
        auto s = strokes[selected];
        s.id = nextId++;
        const originalName = strokes[selected].label();
        uint div = 1;
        int digits = 1;
        while (s.id/div >= 10) { div *= 10; ++digits; }
        int limit = nameLimit-digits-2;
        if (limit > originalName.length) limit = cast(int)originalName.length;
        if (limit && originalName[limit-1] >= 0xd800 && originalName[limit-1] <= 0xdbff) --limit;
        s.name[limit++] = ' ';
        s.name[limit++] = '#';
        for (; div; div /= 10) s.name[limit++] = cast(wchar)('0'+s.id/div%10);
        s.name[limit..$] = 0;
        auto d = Point(16,16);
        if (s.closed())
        {
            d = s.loop.translation(d);
            foreach (i; 0 .. s.loop.count) s.loop.nodes[i].shift(d);
        }
        else
        {
            d.x = clamp(d.x,0,Sheet.width-(s.a.x > s.b.x ? s.a.x : s.b.x));
            d.y = clamp(d.y,0,Sheet.height-(s.a.y > s.b.y ? s.a.y : s.b.y));
            s.a = plus(s.a,d);
            s.h1 = plus(s.h1,d);
            s.h2 = plus(s.h2,d);
            s.b = plus(s.b,d);
        }
        record(selected+1,Stroke.init,s);
        apply(selected+1,Stroke.init,s);
        tool = Tool.edit;
        return true;
    }

    bool rename(const(wchar)[] value)
    {
        if (busy() || selected < 0 || protectedSelection() || !validName(value)) return false;
        auto s = &strokes[selected];
        const old = *s;
        s.name[] = 0;
        foreach (i,c; value) s.name[i] = c;
        record(selected,old,*s);
        return true;
    }
    private Point origin;
    private Stroke original;
    private Style oldPen;
    private int prior;
    private Change[historyLimit] history;
    private int cursor, used;
    private Samples scratch;

    bool plotting() const { return draft.count > 0; }
    bool closedSelection() const { return selected >= 0 && strokes[selected].closed(); }
    bool shapeTool() const { return tool == Tool.ellipse || tool == Tool.box || tool == Tool.path; }
    bool shapeStyle() const { return selected >= 0 ? closedSelection() : shapeTool(); }
    bool canHide(Channel ch) const
    {
        if (ch == Channel.stroke && !shapeStyle()) return false;
        return style().paint.canHide(ch);
    }

    void paint(Channel ch, uint rgb, bool hide = false)
    {
        if (busy() || protectedSelection() || (hide && !canHide(ch))) return;
        if (hide) pen.paint.hide(ch);
        else pen.paint.set(ch,rgb);
        if (selected < 0) return;
        const old = strokes[selected];
        strokes[selected].style.paint = pen.paint;
        record(selected,old,strokes[selected]);
    }

    void appearance(bool outline, bool solid)
    {
        if (busy() || protectedSelection() || !shapeStyle() || (!outline && !solid)) return;
        pen.paint.outline = outline;
        pen.paint.solid = solid;
        if (selected < 0) return;
        const old = strokes[selected];
        strokes[selected].style.paint = pen.paint;
        record(selected,old,strokes[selected]);
    }

    void use(Tool next)
    {
        if (busy() || plotting()) return;
        tool = next;
        if (shapeTool() || tool == Tool.curve) selected = -1;
        if (tool == Tool.curve) pen.paint.outline = true;
    }

    void popPoint()
    {
        if (!busy() && plotting()) --draft.count;
    }

    bool canClose() const
    {
        return plotting() ? draft.count >= 3 : (selected >= 0 && !protectedSelection() && !closedSelection());
    }

    void closePath()
    {
        if (busy() || !canClose()) return;
        if (plotting())
        {
            if (count == maxCurves) { full = true; return; }
            draft.finishCorners();
            prepareId();
            selected = count++;
            auto s = &strokes[selected];
            *s = Stroke.init;
            s.id = nextId++;
            s.style = pen;
            s.loop = draft;
            s.defaultName();
            draft.count = 0;
            record(selected,Stroke.init,*s);
            tool = Tool.edit;
        }
        else
        {
            auto s = &strokes[selected];
            const old = *s;
            s.loop.closeCurve(s.a,s.h1,s.h2,s.b);
            record(selected,old,*s);
        }
    }

    private bool place(ref const View view, Point p)
    {
        if (count == maxCurves) { full = true; return false; }
        if (draft.count >= 3 && length(minus(view.screen(draft.nodes[0].anchor),p)) <= 10)
        {
            closePath();
            return false;
        }
        const pos = view.document(p);
        if (!inPage(pos) || (plotting() &&
            length(minus(draft.nodes[draft.count-1].anchor,pos)) < 0.01)) return false;
        if (!draft.add(pos)) return false;
        selected = -1;
        part = Part.place;
        return true;
    }

    private Part nodeGrip(ref const View view, Point p, bool handlesFirst, out int index) const
    {
        const loop = &strokes[selected].loop;
        Part result;
        double best = 81;
        foreach (i; 0 .. loop.count)
        {
            const n = &loop.nodes[i];
            foreach (kind; [Part.vertex,Part.incoming,Part.outgoing])
            {
                const loc = kind == Part.vertex ? n.anchor :
                             (kind == Part.incoming ? n.incoming : n.outgoing);
                const delta = minus(view.screen(loc),p);
                const d = dot(delta,delta);
                if (d >= 81) continue;
                if (handlesFirst && result > Part.vertex && kind == Part.vertex) continue;
                if (d < best || (handlesFirst && result == Part.vertex && kind > Part.vertex))
                {
                    result = kind;
                    index = i;
                    best = d;
                }
            }
        }
        return result;
    }

    bool refining() const
    {
        return tool == Tool.edit && closedSelection() && !protectedSelection() && !busy() && !plotting();
    }

    NodeHit targetNode(ref const View view, Point p) const
    {
        if (!refining() || !view.contains(p)) return NodeHit.init;
        return locate(strokes[selected].loop,view.document(p),9/view.scale());
    }

    bool editNode(NodeHit target, NodeOp op)
    {
        if (!refining() || target.index < 0) return false;
        const old = strokes[selected];
        if (!refine(strokes[selected].loop,op,target.index,target.vertex ? 0.5 : target.t)) return false;
        record(selected,old,strokes[selected]);
        return true;
    }

    private void moveShape(Point pos, Point d, bool square, bool linked)
    {
        auto s = &strokes[selected];
        if (part == Part.draw)
        {
            auto corner = onPage(pos);
            if (square)
            {
                const dx = corner.x-origin.x, dy = corner.y-origin.y;
                const ax = dx < 0 ? -dx : dx, ay = dy < 0 ? -dy : dy;
                const side = ax < ay ? ax : ay;
                corner = plus(origin,Point(dx < 0 ? -side : side,dy < 0 ? -side : side));
            }
            s.b = corner;
            s.loop.box(origin,corner,tool == Tool.ellipse);
            return;
        }
        if (part == Part.body)
        {
            d = original.loop.translation(d);
            foreach (i; 0 .. original.loop.count)
            {
                s.loop.nodes[i] = original.loop.nodes[i];
                s.loop.nodes[i].shift(d);
            }
            return;
        }
        auto n = &s.loop.nodes[nodeIndex];
        *n = original.loop.nodes[nodeIndex];
        if (part == Part.vertex) n.shift(minus(onPage(plus(n.anchor,d)),n.anchor));
        else if (part == Part.incoming) n.incoming = plus(n.incoming,d);
        else if (part == Part.outgoing) n.outgoing = plus(n.outgoing,d);
        if (linked && (part == Part.incoming || part == Part.outgoing))
            couple(*n,part == Part.outgoing,square);
    }

    bool canUndo() const { return plotting() || cursor > 0; }
    bool canRedo() const { return !plotting() && cursor < used; }
    bool busy() const { return part != Part.none; }
    Style style() const { return selected >= 0 ? strokes[selected].style : pen; }

    private void record(int index, Stroke before, Stroke after, int destination = -1)
    {
        if (before == after && destination < 0) return;
        if (cursor == historyLimit)
        {
            foreach (i; 1 .. historyLimit) history[i-1] = history[i];
            --cursor;
        }
        history[cursor++] = Change(index,before,after,current,++serial,destination);
        current = serial;
        pendingRedo = false;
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
        if (plotting()) { popPoint(); return; }
        const c = &history[--cursor];
        if (c.destination >= 0) reorder(c.destination,c.index);
        else apply(c.index,c.after,c.before);
        current = c.previous;
        pendingRedo = true;
    }

    void redo()
    {
        if (busy() || !canRedo()) return;
        const c = &history[cursor++];
        if (c.destination >= 0) reorder(c.index,c.destination);
        else apply(c.index,c.before,c.after);
        current = c.revision;
        pendingRedo = canRedo();
    }

    void erase()
    {
        if (plotting()) { popPoint(); return; }
        if (busy() || selected < 0 || protectedSelection()) return;
        record(selected,strokes[selected],Stroke.init);
        apply(selected,strokes[selected],Stroke.init);
    }

    void setProfile(Profile profile)
    {
        if (busy() || protectedSelection() || shapeStyle()) return;
        pen.profile = profile;
        if (selected < 0) return;
        const old = strokes[selected];
        strokes[selected].style.profile = profile;
        record(selected,old,strokes[selected]);
    }

    void beginWidth()
    {
        if (busy() || protectedSelection()) return;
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
        if (selected < 0 || tool == Tool.pan || protectedSelection()) return Part.none;
        if (transforming())
        {
            const g = frame(view).hit(p);
            if (g == Grip.body) return Part.body;
            return g == Grip.none ? Part.none : Part.transformBox;
        }
        int index;
        if (closedSelection()) return nodeGrip(view,p,handlesFirst,index);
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
            if (strokes[i].editable() && scratch.hit(strokes[i],point,5/view.scale(),view.zoom)) return i;
        return -1;
    }

    bool begin(ref const View view, Point p, bool shift = false, bool forceNew = false)
    {
        if (busy() || tool == Tool.pan) return false;
        full = false;
        if (tool == Tool.path) return place(view,p);
        origin = view.document(p);
        prior = selected;
        if (transforming())
        {
            const g = frame(view).hit(p);
            if (g == Grip.body) part = Part.body;
            else if (g != Grip.none)
            {
                dragBox.begin(g,origin,strokes[selected]);
                part = Part.transformBox;
            }
        }
        else if ((!forceNew || (tool == Tool.edit && closedSelection())) && !protectedSelection())
            part = closedSelection() ? nodeGrip(view,p,shift,nodeIndex) : grip(view,p,shift);
        if (part == Part.none)
        {
            selected = forceNew && tool != Tool.edit && tool != Tool.transformBox ? -1 : pick(view,p);
            if (selected >= 0) part = Part.body;
            else
            {
                if (tool == Tool.transformBox) tool = Tool.edit;
                if (tool == Tool.edit || !inPage(origin)) return false;
                if (count == maxCurves)
                {
                    full = true;
                    return false;
                }
                prepareId();
                selected = count++;
                part = Part.draw;
                original = Stroke.init;
                auto s = &strokes[selected];
                *s = Stroke.init;
                s.id = nextId;
                oldPen = pen;
                s.style = pen;
                s.span(origin,origin);
                if (shapeTool()) s.loop.box(origin,origin,tool == Tool.ellipse);
                else { pen.paint.outline = true; s.style.paint = pen.paint; }
                s.defaultName();
                return true;
            }
        }
        original = strokes[selected];
        pen = original.style;
        return true;
    }

    void move(ref const View view, Point p, bool square = false, bool linked = false)
    {
        if (part == Part.none || part == Part.width) return;
        const pos = view.document(p);
        if (part == Part.place) { draft.tangent(pos); return; }
        if (part == Part.transformBox)
        {
            dragBox.update(original,strokes[selected],pos,square);
            return;
        }
        auto d = minus(pos,origin);
        if (closedSelection()) { moveShape(pos,d,square,linked); return; }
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
            case Part.width: case Part.none: case Part.vertex:
            case Part.incoming: case Part.outgoing: case Part.place: case Part.transformBox: break;
        }
    }

    void cancel()
    {
        if (!busy()) return;
        if (part == Part.place) { --draft.count; part = Part.none; return; }
        if (part == Part.width || part == Part.draw) pen = oldPen;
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
        if (part == Part.place) { part = Part.none; return; }
        if (part == Part.draw)
        {
            const s = &strokes[selected];
            if (length(minus(s.a,s.b)) < 0.01 || (s.closed() && (s.a.x == s.b.x || s.a.y == s.b.y)))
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
