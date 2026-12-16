// SPDX-License-Identifier: 0BSD
module studio.history;

import studio.curves;
import studio.layers;
import studio.selection : Selection;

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

// A slot holds the opposite version of one drawing position. Walking the
// history exchanges it with the current version. Every record is reversible.
private struct Slot
{
    int index;
    Stroke other;
}

private struct Step
{
    ulong previous, revision;
    ulong start;
    int length;
    Kind kind;
    int destination;
    int otherCount;
    Selection oldSelection, newSelection;
    bool stackChanged;
    LayerStack otherStack;
    uint otherActive;
}

struct History
{
    enum limit = 128;
    enum capacity = 4*maxCurves;
    private Slot[capacity] slots;
    private Step[limit] steps;
    private int head, cursor, used;
    private ulong serial, next;
    ulong current;

    int undoCount() const { return cursor; }
    int redoCount() const { return used-cursor; }
    bool canUndo() const { return cursor != 0; }
    bool canRedo() const { return cursor != used; }

    void reset()
    {
        head = cursor = used = 0;
        current = serial = next = 0;
    }

    private ref Slot at(ulong offset)
    {
        return slots[offset % capacity];
    }

    // Logical step zero is the oldest retained edit. Advancing the head
    // drops a descriptor without moving its layer table and selections.
    private ref Step stepAt(int index)
    {
        return steps[(head+index)%limit];
    }

    private ref Step begin(Kind kind, int size)
    {
        if (cursor < used) next = stepAt(cursor).start;
        used = cursor;
        // Variable sized edits can retire multiple whole steps at once.
        while (used && (used == limit || next+size-steps[head].start > capacity))
        {
            head = (head+1)%limit;
            --used;
        }
        auto step = &stepAt(used);
        step.previous = current;
        step.revision = ++serial;
        step.start = next;
        step.length = size;
        step.kind = kind;
        // Selections and the old stack belong only to group edits. Never
        // read a previous occupant's snapshot when reusing its descriptor.
        step.stackChanged = false;
        current = serial;
        next += size;
        cursor = ++used;
        return *step;
    }

    bool single(int index, ref const Stroke before, ref const Stroke after, int destination)
    {
        if (destination < 0 && before == after) return false;
        const kind = destination >= 0 ? Kind.order :
                     !before.id ? Kind.add : !after.id ? Kind.remove : Kind.update;
        auto step = &begin(kind,1);
        step.destination = destination;
        auto slot = &at(step.start);
        slot.index = index;
        slot.other = kind == Kind.add ? after : before;
        return true;
    }

    // A group stores only the slots that differ. A whole drawing
    // replacement always fits, even when both drawings are full.
    bool group(const(Stroke)[] before, const(Stroke)[] after,
               ref const Selection oldSelection, ref const Selection newSelection,
               const(LayerStack)* prior = null, uint active = 1)
    {
        if (before.length > maxCurves || after.length > maxCurves) return false;
        const span = cast(int)(before.length > after.length ? before.length : after.length);
        const sharedCount = cast(int)(before.length < after.length ? before.length : after.length);
        int size = span-sharedCount;
        foreach (i; 0 .. sharedCount) if (before[i] != after[i]) ++size;
        if (!size && !prior) return false;
        auto step = &begin(Kind.group,size);
        if (prior)
        {
            step.stackChanged = true;
            step.otherStack = *prior;
            step.otherActive = active;
        }
        step.oldSelection = oldSelection;
        step.newSelection = newSelection;
        step.otherCount = cast(int)before.length;
        auto offset = step.start;
        foreach (i; 0 .. span)
        {
            if (i < sharedCount && before[i] == after[i]) continue;
            auto slot = &at(offset++);
            slot.index = i;
            slot.other = i < before.length ? before[i] : Stroke.init;
        }
        return true;
    }

    bool travel(ref Stroke[maxCurves] items, ref int count, ref Selection selected, bool forward,
                LayerStack* layers = null, uint* active = null)
    {
        if (forward ? !canRedo() : !canUndo()) return false;
        auto step = &stepAt(forward ? cursor++ : --cursor);
        auto first = &at(step.start);
        const i = first.index;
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
                    items[i] = first.other;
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
                items[i] = first.other;
                first.other = temp;
                selected.single(i);
                break;
            case Kind.group:
                if (step.stackChanged)
                {
                    const old = *layers;
                    *layers = step.otherStack;
                    step.otherStack = old;
                    const id = *active;
                    *active = step.otherActive;
                    step.otherActive = id;
                }
                foreach (k; 0 .. step.length)
                {
                    auto slot = &at(step.start+k);
                    const j = slot.index;
                    const old = j < count ? items[j] : Stroke.init;
                    items[j] = slot.other;
                    slot.other = old;
                }
                const n = count;
                count = step.otherCount;
                step.otherCount = n;
                selected = forward ? step.newSelection : step.oldSelection;
                break;
        }
        current = forward ? step.revision : step.previous;
        return true;
    }
}
