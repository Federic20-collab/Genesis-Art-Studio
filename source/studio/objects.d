// SPDX-License-Identifier: CC0-1.0
module studio.objects;

import studio.curves;
import studio.editor;
import studio.view;

// This list is a transient view of the drawing. Only the editor changes art.
private wchar fold(wchar c)
{
    if ((c >= 'A' && c <= 'Z') || (c >= 0xc0 && c <= 0xde && c != 0xd7))
        return cast(wchar)(c + 32);
    return c;
}

private bool contains(const(wchar)[] source, const(wchar)[] word)
{
    if (source.length < word.length) return false;
    foreach (i; 0 .. source.length-word.length+1)
    {
        bool ok = true;
        foreach (j,c; word) if (fold(c) != fold(source[i+j])) { ok = false; break; }
        if (ok) return true;
    }
    return false;
}

private bool matches(ref const Stroke s, const(wchar)[] query)
{
    size_t i;
    while (i < query.length)
    {
        while (i < query.length && query[i] == ' ') ++i;
        const begin = i;
        while (i < query.length && query[i] != ' ') ++i;
        if (begin == i) return true;
        const word = query[begin..i];
        if (word[0] == '#')
        {
            if (word.length <= 1 || word.length > 11) return false;
            ulong id;
            foreach (c; word[1..$])
            {
                if (c < '0' || c > '9') return false;
                id = 10*id+c-'0';
            }
            if (id != s.id) return false;
        }
        else if (!contains(s.label(),word)) return false;
    }
    return true;
}

struct ObjectList
{
    enum width = 336;
    enum top = 96;
    enum row = 34;
    enum footer = 54;

    bool opened, typing;
    int first, count, rows = 1;
    int[maxCurves] indices;
    ObjectName filter = 0;
    int size;
    private uint previousId;
    private int previousIndex = -1;
    private int wheelRemainder;

    const(wchar)[] query() const { return filter[0..size]; }

    void reset()
    {
        filter[] = 0;
        size = count = first = wheelRemainder = 0;
        previousId = 0;
        previousIndex = -1;
    }

    void setQuery(const(wchar)[] text)
    {
        reset();
        foreach (i,c; text)
        {
            if (i == nameLimit || !c) break;
            filter[size++] = c;
        }
    }

    int maximum() const { return count > rows ? count-rows : 0; }

    void scrollTo(int n)
    {
        first = n < 0 ? 0 : (n > maximum() ? maximum() : n);
    }

    void wheel(int delta)
    {
        wheelRemainder += delta;
        const steps = wheelRemainder / 120;
        wheelRemainder -= steps*120;
        scrollTo(first-steps*(rows < 4 ? 1 : 3));
    }

    int visible(int n) const
    {
        if (n < 0 || n >= rows || first+n >= count) return -1;
        return indices[first+n];
    }

    int position(int index) const
    {
        if (index >= 0)
            foreach (k; 0 .. count) if (indices[k] == index) return k;
        return -1;
    }

    void reveal(int k)
    {
        if (k < 0) return;
        if (k < first) scrollTo(k);
        else if (k >= first+rows) scrollTo(k-rows+1);
    }

    void sync(ref const Editor e, double height, bool force = false)
    {
        if (!opened) return;
        const n = cast(int)(height-top-footer)/row;
        rows = n > 0 ? n : 1;
        count = 0;
        foreach_reverse (i; 0 .. e.count)
            if (!size || matches(e.strokes[i],query())) indices[count++] = i;
        scrollTo(first);
        const id = e.selected < 0 ? 0 : e.strokes[e.selected].id;
        if (force || (id && (previousId != id || previousIndex != e.selected)))
            reveal(position(e.selected));
        previousId = id;
        previousIndex = e.selected;
    }

    bool choose(ref Editor e, int index)
    {
        if (index < 0 || index >= e.count || e.busy() || e.plotting()) return false;
        e.use(Tool.edit);
        if (!e.selectId(e.strokes[index].id)) return false;
        reveal(position(index));
        return true;
    }

    bool step(ref Editor e, int direction)
    {
        if (!count) return false;
        const current = position(e.selected);
        int next = current < 0 ? (direction < 0 ? count-1 : 0) : (current+direction+count)%count;
        return choose(e,indices[next]);
    }
}

private struct Bounds
{
    double left = double.max, right = -double.max, top = double.max, bottom = -double.max;

    void includePoint(Point p)
    {
        if (p.x < left) left = p.x;
        if (p.x > right) right = p.x;
        if (p.y < top) top = p.y;
        if (p.y > bottom) bottom = p.y;
    }
}

// Include both controls in the frame, even when they extend beyond the page.
bool frameSelection(ref const Editor e, ref View v)
{
    if (e.selected < 0 || e.strokes[e.selected].hidden || v.width <= 0 || v.height <= 0) return false;
    const s = &e.strokes[e.selected];
    Bounds b;
    if (s.closed())
    {
        foreach (i; 0 .. s.loop.count)
        {
            const n = &s.loop.nodes[i];
            b.includePoint(n.anchor);
            b.includePoint(n.incoming);
            b.includePoint(n.outgoing);
        }
    }
    else
    {
        b.includePoint(s.a);
        b.includePoint(s.b);
        b.includePoint(s.h1);
        b.includePoint(s.h2);
    }
    const pad = s.style.paint.outline ? s.style.width : 1;
    const horizontal = (v.width-84) / (b.right-b.left+pad);
    const vertical = (v.height-84) / (b.bottom-b.top+pad);
    v.center = Point((b.left+b.right)/2,(b.top+b.bottom)/2);
    v.zoom = clamp((horizontal < vertical ? horizontal : vertical)*v.pixelRatio, View.minZoom,View.maxZoom);
    v.fitted = false;
    return true;
}
