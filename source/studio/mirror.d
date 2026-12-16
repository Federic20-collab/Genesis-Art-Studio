// SPDX-License-Identifier: 0BSD
module studio.mirror;

import studio.curves;
import studio.selection : Selection, labelCopy, labelWithId, copyCoats;
import studio.transform : Bounds, Mapping, Members;
import studio.view : Point, Sheet, Page, FigureGuides;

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

// Use the editable paths, so a control handle may cross a divider without
// moving a contour into the neighboring view. Ignore line thickness.
int sourceColumn(Bounds box, Page page, ref const FigureGuides g)
{
    if (!page.valid() || !g.valid() || !(box.left <= box.right)) return -1;
    const center = box.center().x;
    const index = center == page.width ? g.columns-1 : g.columnAt(page,center);
    if (index < 0 || box.left < index*cast(double)page.width/g.columns-1e-9 ||
        box.right > (index+1)*cast(double)page.width/g.columns+1e-9) return -1;
    return index;
}

bool columnCopies(const(Stroke)[] items, Stroke[] dest, ref const Members parts, Page page,
                  ref const FigureGuides g, int to, uint seed, out Selection copies, out uint nextId)
{
    if (items.length > maxCurves || to < 0 || to >= g.columns) return false;
    const from = sourceColumn(parts.bounds(items),page,g);
    if (from < 0 || from == to) return false;
    Mapping m;
    m.page = page;
    m.offset.x = (to-from)*cast(double)page.width/g.columns;
    return mappedCopies(items,dest,parts,m,seed,copies,nextId);
}

bool reflectCopies(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                   MirrorAxis axis, uint seed, out Selection copies, out uint nextId)
{
    if (axis.position < 0 || axis.position > axis.extent()) return false;
    return mappedCopies(items,dest,parts,axis.reflection(),seed,copies,nextId);
}

// Stage in a separate buffer. Only the caller publishes a complete result.
// Copies occupy one block above the frontmost source, in drawing order.
private bool mappedCopies(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                          Mapping m, uint seed, out Selection copies, out uint nextId)
{
    if (!parts.count || items.length+parts.count > maxCurves ||
        dest.length < items.length+parts.count) return false;
    int pos = cast(int)items.length;
    while (pos && !parts.has(pos-1)) --pos;
    foreach (i; 0 .. pos) dest[i] = items[i];
    int n = pos;
    Selection result;
    if (!addMapped(items,dest,parts,m,seed,result,pos)) return false;
    n += parts.count;
    foreach (i; pos .. cast(int)items.length) dest[n++] = items[i];
    copies = result;
    nextId = seed;
    return true;
}

private bool addMapped(const(Stroke)[] items, Stroke[] dest, ref const Members parts, Mapping m,
                       ref uint seed, ref Selection result, int pos)
{
    int n = pos;
    foreach (i; 0 .. cast(int)items.length)
    {
        if (!parts.has(i)) continue;
        auto src = &items[i];
        auto copy = &dest[n];
        if (n >= dest.length || src.coat > maxCurves || !src.editable() || !m.apply(*src,*copy)) return false;
        // A copied group stays together without linking visibility or locks
        // to the original. Reuse the name of its first copied member.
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
    if (n-pos != parts.count) return false;
    copyCoats(items,dest[pos..n]);
    return true;
}

struct RepeatPlan
{
    int total = 2;  // Includes the original set.
    Point step;
    int columns;  // Zero uses a single displacement vector.

    bool radial;
    Point pivot;

    bool validGrid() const
    {
        if (!columns) return step != Point.init;
        return columns > 0 && columns <= total && total%columns == 0 &&
            (columns == 1 || step.x != 0) && (columns == total || step.y != 0);
    }
}

// Append each batch to the private candidate. Its ID, group and coat
// pools include all earlier copies. Always map from the original set.
bool repeatCopies(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                  Page page, RepeatPlan plan, uint seed, out Selection copies, out uint nextId)
{
    if (!parts.count || items.length > maxCurves || plan.total < 2 ||
        plan.total-1 > (maxCurves-items.length)/parts.count ||
        dest.length < items.length+(plan.total-1)*parts.count) return false;
    if (plan.radial)
    {
        if (plan.columns || !inPage(plan.pivot,page)) return false;
    }
    else if (!plan.validGrid()) return false;
    int n = cast(int)items.length;
    foreach (i; 0 .. n) dest[i] = items[i];
    Mapping m;
    m.page = page;
    foreach (batch; 1 .. plan.total)
    {
        if (plan.radial)
        {
            m.pivot = plan.pivot;
            m.angle(360.0*batch/plan.total);
        }
        else m.offset = plan.columns ? Point((batch%plan.columns)*plan.step.x,(batch/plan.columns)*plan.step.y) :
                                       Point(batch*plan.step.x,batch*plan.step.y);
        if (!addMapped(dest[0..n],dest,parts,m,seed,copies,n)) return false;
        n += parts.count;
    }
    nextId = seed;
    return true;
}
