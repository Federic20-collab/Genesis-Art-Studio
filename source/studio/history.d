// SPDX-License-Identifier: 0BSD
module studio.history;

import studio.curves;
import studio.layers;
import studio.selection : Selection;
import studio.contour : Contour, Node, maxNodes;
import studio.view : Page;
import core.sys.windows.winbase : GetProcessHeap, HeapAlloc, HeapFree;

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

private enum Kind { add, remove, order, update, group }

// A single edit must always fit, including a gesture that is already on
// the canvas. Only group edits own heap storage. Each owns one allocation.
private struct Step
{
    ulong previous, revision;
    Kind kind;
    int index, destination;
    Stroke other;
    Group* group;
    uint bytes;
}

private struct Group
{
    Selection oldSelection, newSelection;
    int otherCount, changes;
    int rows, otherRows;
    Page otherPage;
    uint otherActive;
}

// Each record reserves enough room for both versions, so Undo and Redo
// can exchange the paths in place. The representation never goes to disk.
private struct PathRecord
{
    int index, nodes;
    enum start = Stroke.loop.offsetof;
    enum end = start+maxNodes*Node.sizeof;
    static assert(Contour.nodes.offsetof == 0);
    ubyte[start] prefix;
    ubyte[Stroke.sizeof-end] suffix;

    ubyte* store(ref const Stroke path)
    {
        const p = cast(const(ubyte)*)&path;
        prefix[] = p[0..start];
        suffix[] = p[end..Stroke.sizeof];
        auto anchors = cast(ubyte*)(&this+1);
        const size = nodes*Node.sizeof;
        anchors[0..size] = p[start..start+size];
        return anchors+size;
    }

    void restore(ref Stroke path) const
    {
        path = Stroke.init;
        auto p = cast(ubyte*)&path;
        p[0..start] = prefix[];
        p[end..Stroke.sizeof] = suffix[];
        const size = nodes*Node.sizeof;
        p[start..start+size] = (cast(const(ubyte)*)(&this+1))[0..size];
    }
}

// Construction tools can leave values beyond the logical end. Preserve
// those too so that exact comparisons still work after an Undo.
private int nodesUsed(ref const Stroke path)
{
    foreach_reverse (i; path.loop.count .. maxNodes)
        if (path.loop.nodes[i] != Node.init) return i+1;
    return path.loop.count;
}

private int rowsUsed(ref const LayerStack stack)
{
    foreach_reverse (i; stack.count .. maxLayers)
        if (stack.rows[i] != Layer.init) return i+1;
    return stack.count;
}

private int larger(int a, int b) { return a > b ? a : b; }

struct History
{
    @disable this(this);
    enum limit = 128;
    version (DetailProfileTests) enum byteBudget = 6*1024*1024;
    else enum byteBudget = 12*1024*1024;
    private Step[limit] steps;
    private int head, cursor, used;
    private uint payload;
    private ulong serial;
    ulong current;
    bool refused;

    version (HistoryFaultTests)
    {
        static __gshared bool failNext;
        static __gshared int allocations;
    }

    uint bytes() const { return cast(uint)History.sizeof+payload; }
    int undoCount() const { return cursor; }
    int redoCount() const { return used-cursor; }
    bool canUndo() const { return cursor != 0; }
    bool canRedo() const { return cursor != used; }

    private static void release(Group* block)
    {
        if (!block) return;
        HeapFree(GetProcessHeap(),0,block);
        version (HistoryFaultTests) --allocations;
    }

    private void drop(ref Step step)
    {
        release(step.group);
        step.group = null;
        payload -= step.bytes;
        step.bytes = 0;
    }

    void reset()
    {
        while (used) drop(stepAt(--used));
        head = cursor = 0;
        current = serial = 0;
        refused = false;
    }

    private ref Step stepAt(int index)
    {
        return steps[(head+index)%limit];
    }

    // Only retire a branch or an old step after the new record is complete
    // and any guarded file replacement has succeeded.
    private ref Step begin(Kind kind, uint size = 0)
    {
        while (used > cursor) drop(stepAt(--used));
        while (used && (used == limit || bytes()+size > byteBudget))
        {
            drop(steps[head]);
            head = (head+1)%limit;
            --used;
        }
        auto step = &stepAt(used);
        step.previous = current;
        step.revision = ++serial;
        step.kind = kind;
        step.bytes = size;
        payload += size;
        current = serial;
        cursor = ++used;
        return *step;
    }

    bool single(int index, ref const Stroke before, ref const Stroke after, int destination)
    {
        if (destination < 0 && before == after) return false;
        const kind = destination >= 0 ? Kind.order :
                     !before.id ? Kind.add : !after.id ? Kind.remove : Kind.update;
        auto step = &begin(kind);
        step.destination = destination;
        step.index = index;
        step.other = kind == Kind.add ? after : before;
        return true;
    }

    bool group(const(Stroke)[] before, const(Stroke)[] after,
               ref const Selection oldSelection, ref const Selection newSelection,
               const(LayerStack)* prior = null, uint active = 1, const(LayerStack)* next = null,
               scope bool delegate() persist = null)
    {
        if (before.length > maxCurves || after.length > maxCurves || (prior && !next)) return false;
        const span = larger(cast(int)before.length,cast(int)after.length);
        const rows = prior ? larger(rowsUsed(*prior),rowsUsed(*next)) : 0;
        size_t size = Group.sizeof + rows*Layer.sizeof;
        int changes;
        int[maxCurves] indices = void;
        int[maxCurves] counts = void;
        foreach (i; 0 .. span)
        {
            if (i < before.length && i < after.length && before[i] == after[i]) continue;
            const n = larger(i < before.length ? nodesUsed(before[i]) : 0,
                             i < after.length ? nodesUsed(after[i]) : 0);
            indices[changes] = i;
            counts[changes++] = n;
            size += PathRecord.sizeof+n*Node.sizeof;
        }
        if (!changes && !prior) return false;
        Group* block;
        version (HistoryFaultTests)
        {
            const fail = failNext;
            failNext = false;
        }
        else enum fail = false;
        if (!fail && size <= byteBudget-History.sizeof)
            block = cast(Group*)HeapAlloc(GetProcessHeap(),0,size);
        if (!block) { refused = true; return false; }
        version (HistoryFaultTests) ++allocations;
        block.oldSelection = oldSelection;
        block.newSelection = newSelection;
        block.otherCount = cast(int)before.length;
        block.changes = changes;
        block.rows = rows;
        auto p = cast(ubyte*)(block+1);
        if (prior)
        {
            block.otherPage = prior.page;
            block.otherActive = active;
            block.otherRows = prior.count;
            (cast(Layer*)p)[0..rows] = prior.rows[0..rows];
            p += rows*Layer.sizeof;
        }
        const blank = Stroke.init;
        foreach (k; 0 .. changes)
        {
            auto record = cast(PathRecord*)p;
            const i = indices[k];
            record.index = i;
            record.nodes = counts[k];
            p = i < before.length ? record.store(before[i]) : record.store(blank);
        }
        if (persist && !persist()) { release(block); return false; }
        begin(Kind.group,cast(uint)size).group = block;
        return true;
    }

    bool travel(ref Stroke[maxCurves] items, ref int count, ref Selection selected, bool forward,
                LayerStack* layers = null, uint* active = null)
    {
        if (forward ? !canRedo() : !canUndo()) return false;
        auto step = &stepAt(forward ? cursor : cursor-1);
        if (step.group && step.group.rows && (!layers || !active)) return false;
        cursor += forward ? 1 : -1;
        const i = step.index;
        final switch (step.kind)
        {
            case Kind.order:
                const from = forward ? i : step.destination;
                const to = forward ? step.destination : i;
                moveTo(items[0..count],from,to);
                selected.single(to);
                break;
            case Kind.add:
            case Kind.remove:
                if ((step.kind == Kind.add) == forward)
                {
                    for (int j = count; j > i; --j) items[j] = items[j-1];
                    ++count;
                    items[i] = step.other;
                    selected.single(i);
                }
                else
                {
                    foreach (j; i+1 .. count) items[j-1] = items[j];
                    --count;
                    selected.single(-1);
                }
                break;
            case Kind.update:
                const temp = items[i];
                items[i] = step.other;
                step.other = temp;
                selected.single(i);
                break;
            case Kind.group:
                auto block = step.group;
                auto p = cast(ubyte*)(block+1);
                if (block.rows)
                {
                    const old = *layers;
                    layers.page = block.otherPage;
                    layers.count = block.otherRows;
                    auto rows = (cast(Layer*)p)[0..block.rows];
                    layers.rows[0..block.rows] = rows[];
                    rows[] = old.rows[0..block.rows];
                    block.otherPage = old.page;
                    block.otherRows = old.count;
                    const id = *active;
                    *active = block.otherActive;
                    block.otherActive = id;
                    p += block.rows*Layer.sizeof;
                }
                foreach (k; 0 .. block.changes)
                {
                    auto record = cast(PathRecord*)p;
                    const j = record.index;
                    const old = j < count ? items[j] : Stroke.init;
                    record.restore(items[j]);
                    p = record.store(old);
                }
                const n = count;
                count = block.otherCount;
                block.otherCount = n;
                selected = forward ? block.newSelection : block.oldSelection;
                break;
        }
        current = forward ? step.revision : step.previous;
        return true;
    }
}

// A worst-case step must fit before any history can be retired.
static assert(History.sizeof+Group.sizeof+maxLayers*Layer.sizeof+
              maxCurves*(PathRecord.sizeof+maxNodes*Node.sizeof) <= History.byteBudget);
static assert(Group.sizeof % Layer.alignof == 0 && Layer.sizeof % PathRecord.alignof == 0);
