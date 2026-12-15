// SPDX-License-Identifier: 0BSD
module studio.mirror;

import studio.curves;
import studio.selection : Selection, labelCopy, labelWithId, copyCoats;
import studio.transform : Mapping, Members;
import studio.view : Point, Sheet, Page;

struct MirrorAxis
{
    bool horizontal;
    // An odd number of pixels puts the middle through a pixel center.
    double position = Sheet.width/2.0;

    Page page;
    int extent() const { return horizontal ? page.height : page.width; }

    void center(bool across)
    {
        horizontal = across;
        position = extent()/2.0;
    }

    void place(Point p)
    {
        const value = horizontal ? p.y : p.x;
        position = value <= 0 ? 0 : value >= extent() ? extent() : cast(int)(value+0.5);
    }

    Mapping reflection() const
    {
        Mapping m;
        m.page = page;
        if (horizontal) { m.pivot.y = position; m.sy = -1; }
        else { m.pivot.x = position; m.sx = -1; }
        return m;
    }
}

private bool taken(const(Stroke)[] items, uint id, ref const Stroke copy, bool newGroup)
{
    foreach (ref s; items)
        if (s.id == id || (newGroup && s.group == copy.group)) return true;
    return false;
}

// Stage in a separate buffer. Only the caller publishes a complete result.
// Copies occupy one block above the frontmost source, in drawing order.
bool reflectCopies(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                   MirrorAxis axis, uint seed, out Selection copies, out uint nextId)
{
    if (!parts.count || items.length+parts.count > maxCurves ||
        dest.length < items.length+parts.count ||
        axis.position < 0 || axis.position > axis.extent()) return false;
    const m = axis.reflection();
    int pos = cast(int)items.length;
    while (pos && !parts.has(pos-1)) --pos;
    foreach (i; 0 .. pos) dest[i] = items[i];
    int n = pos;
    Selection result;
    foreach (i; 0 .. pos)
    {
        if (!parts.has(i)) continue;
        auto src = &items[i];
        auto copy = &dest[n];
        if (!src.editable() || !m.apply(*src,*copy)) return false;
        // A reflected group stays together without linking visibility or locks
        // to the original. Reuse the name of its first reflected member.
        bool newGroup = src.group[0] != 0;
        if (newGroup)
        {
            int k = pos;
            foreach (j; 0 .. i) if (parts.has(j))
            {
                if (items[j].group == src.group)
                {
                    copy.group = dest[k].group;
                    newGroup = false;
                    break;
                }
                ++k;
            }
        }
        for (;; ++seed)
        {
            if (!seed || seed == uint.max) seed = 1;
            if (newGroup) labelWithId(src.groupName(),copy.group,seed);
            if (!taken(items,seed,*copy,newGroup) && !taken(dest[pos..n],seed,*copy,newGroup)) break;
        }
        labelCopy(*src,*copy,seed++);
        result.add(n++);
    }
    if (result.parts.count != parts.count) return false;
    copyCoats(items,dest[pos..n]);
    foreach (i; pos .. cast(int)items.length) dest[n++] = items[i];
    copies = result;
    nextId = seed;
    return true;
}
