// SPDX-License-Identifier: 0BSD
module studio.layers;

import studio.curves;

enum maxLayers = 16;

ObjectName layerName(const(wchar)[] value)
{
    ObjectName result = 0;
    if (validName(value)) foreach (i,c; value) result[i] = c;
    return result;
}

struct Layer
{
    uint id = 1;
    ObjectName name = layerName("Layer 1"w);
    bool hidden, locked;
    int opacity = 100;
    Blend blend;
    bool clipped;

    const(wchar)[] label() const
    {
        size_t n;
        while (n < nameLimit && name[n]) ++n;
        return name[0..n];
    }

    bool writable() const { return !hidden && !locked; }

    private void bind(ref Stroke s, uint base) const
    {
        s.layer = id;
        s.layerHidden = hidden;
        s.layerLocked = locked;
        s.layerOpacity = opacity;
        s.layerBlend = blend;
        s.clipBase = base;
    }
}

enum LayerOp { add, rename, remove, raise, lower, visibility, lock, assign, clip, unclip }

// A document owns the complete stack, including empty layers. Strokes stay in
// back-to-front drawing order and cache inherited state for scene-only readers.
struct LayerStack
{
    Layer[maxLayers] rows;
    int count = 1;

    int find(uint id) const
    {
        foreach (i; 0 .. count) if (rows[i].id == id) return i;
        return -1;
    }

    // Consecutive clipped rows use the nearest independent row, even when
    // it has no strokes. Never infer the base from the previous visible item.
    uint clipBase(int rank) const
    {
        if (rank <= 0 || !rows[rank].clipped) return 0;
        while (rank > 0 && rows[rank].clipped) --rank;
        return rows[rank].id;
    }

    bool clipping() const
    {
        foreach (ref row; rows[0..count]) if (row.clipped) return true;
        return false;
    }

    void bind(int rank, ref Stroke s) const
    {
        rows[rank].bind(s,clipBase(rank));
    }

    uint preferred() const
    {
        foreach_reverse (i; 0 .. count) if (rows[i].writable()) return rows[i].id;
        return rows[count-1].id;
    }

    bool writable(uint id) const
    {
        const i = find(id);
        return i >= 0 && rows[i].writable();
    }

    bool valid() const
    {
        if (count < 1 || count > maxLayers || rows[0].clipped) return false;
        foreach (i; 0 .. count)
        {
            const row = &rows[i];
            if (row.opacity < 0 || row.opacity > 100 || row.blend > Blend.max) return false;
            if (!row.id || row.id == uint.max || !validName(row.label()) || row.name != layerName(row.label())) return false;
            foreach (j; 0 .. i) if (rows[j].id == row.id || rows[j].name == row.name) return false;
        }
        return true;
    }

    bool ordered(const(Stroke)[] items) const
    {
        int prior;
        foreach (ref s; items)
        {
            const i = find(s.layer);
            if (i < prior || rows[i].hidden != s.layerHidden || rows[i].locked != s.layerLocked ||
                rows[i].opacity != s.layerOpacity || rows[i].blend != s.layerBlend ||
                clipBase(i) != s.clipBase) return false;
            prior = i;
        }
        return true;
    }

    bool setOpacity(Stroke[] items, uint id, int percent)
    {
        const rank = find(id);
        if (rank < 0 || rows[rank].locked || percent < 0 || percent > 100) return false;
        rows[rank].opacity = percent;
        foreach (ref s; items) if (s.layer == id) s.layerOpacity = percent;
        return true;
    }

    bool setBlend(Stroke[] items, uint id, Blend mode)
    {
        const rank = find(id);
        if (rank < 0 || rows[rank].locked || mode > Blend.max) return false;
        rows[rank].blend = mode;
        foreach (ref s; items) if (s.layer == id) s.layerBlend = mode;
        return true;
    }

    bool blended() const
    {
        foreach (ref row; rows[0..count]) if (row.blend != Blend.normal) return true;
        return false;
    }

    bool translucent() const
    {
        foreach (ref row; rows[0..count]) if (row.opacity != 100) return true;
        return false;
    }

    int insertion(const(Stroke)[] items, uint id) const
    {
        const rank = find(id);
        if (rank < 0 || !rows[rank].writable()) return -1;
        int n = cast(int)items.length;
        while (n && find(items[n-1].layer) > rank) --n;
        return n;
    }

    // Rotate a newly fitted block into its layer, preserving all internal orders.
    int place(Stroke[] items, int base, uint id) const
    {
        const at = insertion(items[0..base],id);
        if (at < 0) return -1;
        foreach (ref s; items[base..$]) bind(find(id),s);
        if (at < base)
        {
            reverse(items[at..base]);
            reverse(items[base..$]);
            reverse(items[at..$]);
        }
        return at;
    }

    private static void reverse(Stroke[] items)
    {
        foreach (i; 0 .. items.length/2)
        {
            auto tmp = items[i];
            items[i] = items[$-1-i];
            items[$-1-i] = tmp;
        }
    }

    // Order a candidate by layer with a stable permutation. Each full
    // stroke moves at most once, even when two large layers trade places.
    bool regroup(Stroke[] items) const
    {
        int[maxCurves] source;
        int n;
        foreach (i; 0 .. count)
            foreach (j,ref s; items) if (s.layer == rows[i].id)
            {
                bind(i,s);
                source[n++] = cast(int)j;
            }
        if (n != items.length) return false;
        foreach (i; 0 .. n)
        {
            if (source[i] == i) continue;
            const saved = items[i];
            int j = i;
            while (source[j] != i)
            {
                const from = source[j];
                items[j] = items[from];
                source[j] = j;
                j = from;
            }
            items[j] = saved;
            source[j] = j;
        }
        return true;
    }

    // Apply to a private candidate only. Assignment affects the explicit
    // object IDs, leaving the underlying object names, flags and groups intact.
    bool edit(Stroke[] items, LayerOp op, uint id, ObjectName name, const(uint)[] ids = null)
    {
        const rank = find(id);
        if (op == LayerOp.add)
        {
            if (count == maxLayers || rank >= 0) return false;
            rows[count++] = Layer(id,name);
            return valid();
        }
        if (rank < 0 || (rows[rank].locked && op != LayerOp.lock && op != LayerOp.visibility)) return false;
        const before = this;
        auto row = &rows[rank];
        final switch (op)
        {
            case LayerOp.add: return false;
            case LayerOp.rename: row.name = name; break;
            case LayerOp.clip: case LayerOp.unclip:
                row.clipped = op == LayerOp.clip;
                break;
            case LayerOp.visibility: row.hidden = !row.hidden; break;
            case LayerOp.lock: row.locked = !row.locked; break;
            case LayerOp.remove:
                if (count == 1) return false;
                foreach (ref s; items) if (s.layer == id) return false;
                foreach (i; rank+1 .. count) rows[i-1] = rows[i];
                rows[--count] = Layer.init;
                break;
            case LayerOp.raise: case LayerOp.lower:
                const to = rank+(op == LayerOp.raise ? 1 : -1);
                if (to < 0 || to >= count) return false;
                const saved = *row;
                *row = rows[to];
                rows[to] = saved;
                break;
            case LayerOp.assign:
                if (!ids.length || !row.writable()) return false;
                foreach (k,key; ids)
                {
                    foreach (prior; ids[0..k]) if (key == prior) return false;
                    bool found;
                    foreach (ref s; items) if (s.id == key)
                    {
                        if (!s.editable()) return false;
                        bind(rank,s);
                        found = true;
                        break;
                    }
                    if (!found) return false;
                }
                break;
        }
        if (!valid()) return false;
        // A reordering or a change to a lower layer may redirect masks above.
        foreach (i; 0 .. count)
            if (rows[i].locked && rows[i].clipped && clipBase(i) != before.clipBase(before.find(rows[i].id)))
                return false;
        return regroup(items);
    }

    uint freeId() const
    {
        uint id = 1;
        while (find(id) >= 0) ++id;
        return id;
    }
}
