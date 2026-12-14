// SPDX-License-Identifier: 0BSD
module studio.selection;

import studio.curves;
import studio.transform;
import studio.view;

// Row indices are valid only for the current drawing order. The primary
// member supplies the shown style and the starting point of a range.
struct Selection
{
    int primary = -1;
    Members parts;

    bool multiple() const { return parts.count > 1; }

    void single(int i)
    {
        parts = Members.init;
        primary = parts.add(i) ? i : -1;
    }

    void add(int i)
    {
        if (parts.add(i)) primary = i;
    }

    void toggle(int i)
    {
        if (!parts.remove(i)) { add(i); return; }
        if (i != primary) return;
        primary = -1;
        foreach_reverse (k; 0 .. maxCurves)
            if (parts.has(k)) { primary = k; break; }
    }

    // Keep an individual selection on a hidden or locked row so the
    // artist can reveal or unlock it. A multi-selection is editable only.
    Selection remap(const(Stroke)[] old, const(Stroke)[] next) const
    {
        Selection result;
        if (primary < 0 || primary >= old.length) return result;
        int main = -1;
        foreach (i; 0 .. old.length)
        {
            if (!parts.has(cast(int)i)) continue;
            foreach (j,ref s; next)
            {
                if (old[i].id != s.id) continue;
                if (multiple() && !s.editable()) break;
                result.add(cast(int)j);
                if (i == primary) main = cast(int)j;
                break;
            }
        }
        if (main >= 0) result.primary = main;
        return result;
    }

    Bounds bounds(const(Stroke)[] items, bool hull = false) const
    {
        return parts.bounds(items,hull);
    }

    int width(const(Stroke)[] items) const
    {
        int value;
        foreach (i, ref s; items)
            if (parts.has(cast(int)i) && s.style.paint.outline && s.style.width > value)
                value = s.style.width;
        return value;
    }

    bool canStep(int direction, int count) const
    {
        foreach (i; 0 .. count)
        {
            const j = i+direction;
            if (parts.has(i) && j >= 0 && j < count && !parts.has(j)) return true;
        }
        return false;
    }

    // A one-step move swaps each selected run past its nearest unselected
    // neighbor. Going all the way is a stable partition.
    void reorder(const(Stroke)[] items, Stroke[] dest, int direction, bool all) const
    {
        const n = cast(int)items.length;
        if (all)
        {
            int k;
            foreach (pass; 0 .. 2) foreach (i; 0 .. n)
                if (parts.has(i) == (direction > 0 ? pass == 1 : pass == 0)) dest[k++] = items[i];
            return;
        }
        foreach (i; 0 .. n) dest[i] = items[i];
        Members mask = parts;
        foreach (k; 0 .. n)
        {
            const i = direction > 0 ? n-k-1 : k, j = i+direction;
            if (!mask.has(i) || j < 0 || j >= n || mask.has(j)) continue;
            const temp = dest[j];
            dest[j] = dest[i];
            dest[i] = temp;
            mask.remove(i);
            mask.add(j);
        }
    }

    Point translation(const(Stroke)[] items, Point d) const
    {
        foreach (i,ref s; items)
        {
            if (!parts.has(cast(int)i)) continue;
            if (s.closed()) d = s.loop.translation(d);
            else
            {
                d.x = clamp(d.x, -(s.a.x < s.b.x ? s.a.x : s.b.x),
                            Sheet.width-(s.a.x > s.b.x ? s.a.x : s.b.x));
                d.y = clamp(d.y, -(s.a.y < s.b.y ? s.a.y : s.b.y),
                            Sheet.height-(s.a.y > s.b.y ? s.a.y : s.b.y));
            }
        }
        return d;
    }
}

struct Marquee
{
    Point start, end;
    Selection before;
    bool additive;

    Bounds box() const
    {
        Bounds b;
        b.includePoint(start);
        b.includePoint(end);
        return b;
    }

    Selection inside(const(Stroke)[] items) const
    {
        const area = box();
        Selection result;
        if (additive) result = before;
        if (area.width() < 1e-8 || area.height() < 1e-8) return result;
        foreach (i, ref s; items)
        {
            if (!s.editable()) continue;
            const b = boundsOf(s);
            if (b.left >= area.left && b.right <= area.right &&
                b.top >= area.top && b.bottom <= area.bottom) result.add(cast(int)i);
        }
        return result;
    }
}

void labelCopy(ref const Stroke original, ref Stroke s, uint id)
{
    s.id = id;
    labelWithId(original.label(),s.name,id);
}

void labelWithId(const(wchar)[] originalName, ref ObjectName dest, uint id)
{
    uint div = 1;
    int digits = 1;
    while (id/div >= 10) { div *= 10; ++digits; }
    int limit = nameLimit-digits-2;
    if (limit > originalName.length) limit = cast(int)originalName.length;
    if (limit && originalName[limit-1] >= 0xd800 && originalName[limit-1] <= 0xdbff) --limit;
    foreach (i; 0 .. limit) dest[i] = originalName[i];
    dest[limit++] = ' ';
    dest[limit++] = '#';
    for (; div; div /= 10) dest[limit++] = cast(wchar)('0'+id/div%10);
    dest[limit..$] = 0;
}
