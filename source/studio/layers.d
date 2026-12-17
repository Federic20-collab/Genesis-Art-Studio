// SPDX-License-Identifier: 0BSD
module studio.layers;

import studio.curves;
import studio.view : Page;

enum maxLayers = 128;
static assert(maxLayers < 1000);
enum maxVariantFolders = maxLayers/2;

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
    Mask mask;
    ObjectName folder = 0;
    bool collapsed, folderHidden;

    const(wchar)[] folderLabel() const
    {
        size_t n;
        while (n < nameLimit && folder[n]) ++n;
        return folder[0..n];
    }

    const(wchar)[] label() const
    {
        size_t n;
        while (n < nameLimit && name[n]) ++n;
        return name[0..n];
    }

    private void bind(ref Stroke s, uint base) const
    {
        s.layer = id;
        s.layerLocked = locked;
        s.layerOpacity = opacity;
        s.layerBlend = blend;
        s.clipBase = base;
    }
}

enum LayerOp { add, rename, remove, raise, lower, visibility, lock, assign, clip, unclip, mask, conceal, reveal, releaseMask,
               folder, unfile, renameFolder, dissolve, collapse, expand,
               hideFolder, showFolder, raiseFolder, lowerFolder, showOnly }

// A placement names artwork by stable ID. A folder move can name any
// artwork member. The panel and Live share the same final-order checks.
struct LayerOrder
{
    uint source, target;
    bool above, folder;
}

enum Placement { invalid, ready, unchanged, locked, membership, clipping }

enum CopyStatus { invalid, ready, locked, clipping, layersFull, objectsFull }

struct LayerCopy
{
    int first, after; // Source layer range, including mask rows.
    int start, end;   // Corresponding contiguous range of objects.
}

// A document owns the complete stack, including empty layers. Strokes stay in
// back-to-front drawing order and cache inherited state for scene-only readers.
struct LayerStack
{
    Layer[maxLayers] rows;
    int count = 1;
    Page page;

    int find(uint id) const
    {
        foreach (i; 0 .. count) if (rows[i].id == id) return i;
        return -1;
    }

    // Only artwork stores folder data. Its mask always belongs to the same
    // run, including when a mask is created, released or moved with its owner.
    int artwork(int rank) const
    {
        return rows[rank].mask == Mask.none ? rank : rank-1;
    }

    bool folders() const
    {
        foreach (ref row; rows[0..count]) if (row.folder[0]) return true;
        return false;
    }

    bool hiddenFolders() const
    {
        foreach (ref row; rows[0..count]) if (row.folderHidden) return true;
        return false;
    }

    // Keep each eye independent. A mask inherits its owner's folder eye,
    // while its own eye continues to enable or bypass the mask.
    bool hiddenAt(int rank) const
    {
        return rows[rank].hidden || rows[artwork(rank)].folderHidden;
    }

    private bool writableAt(int rank) const
    {
        return !rows[rank].locked && !hiddenAt(rank);
    }

    int folderIndex(const ref ObjectName name) const
    {
        if (name[0]) foreach (i; 0 .. count) if (rows[i].folder == name) return i;
        return -1;
    }

    int folderBottom(int rank) const
    {
        const first = folderIndex(rows[artwork(rank)].folder);
        return first < 0 ? artwork(rank) : first;
    }

    int folderTop(int rank) const
    {
        const i = artwork(rank);
        int top = i + (hasMask(i) ? 1 : 0);
        if (rows[i].folder[0])
            while (top+1 < count && rows[top+1].folder == rows[i].folder)
                top += hasMask(top+1) ? 2 : 1;
        return top;
    }

    // A mask is a separate editable row immediately above its target. No
    // stored references can dangle when rows move or the drawing reopens.
    bool hasMask(int rank) const
    {
        return rank >= 0 && rank+1 < count && rows[rank+1].mask != Mask.none;
    }

    uint maskFor(int rank) const
    {
        return rank > 0 && rows[rank].mask != Mask.none ? rows[rank-1].id : 0;
    }

    Mask effect(int rank) const
    {
        return hasMask(rank) && !rows[rank+1].hidden ? rows[rank+1].mask : Mask.none;
    }

    bool masked() const
    {
        foreach (ref row; rows[0..count]) if (row.mask != Mask.none) return true;
        return false;
    }

    // Consecutive clipped rows use the nearest independent row, even when
    // it has no strokes. Never infer the base from the previous visible item.
    uint clipBase(int rank) const
    {
        if (rank <= 0 || !rows[rank].clipped) return 0;
        while (rank > 0 && (rows[rank].clipped || rows[rank].mask != Mask.none)) --rank;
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
        s.layerHidden = hiddenAt(rank);
        s.maskFor = maskFor(rank);
        s.layerMask = effect(rank);
    }

    uint preferred() const
    {
        foreach_reverse (i; 0 .. count) if (writableAt(i) && rows[i].mask == Mask.none) return rows[i].id;
        foreach_reverse (i; 0 .. count) if (rows[i].mask == Mask.none) return rows[i].id;
        return 1;
    }

    bool writable(uint id) const
    {
        const i = find(id);
        return i >= 0 && writableAt(i);
    }

    bool valid() const
    {
        if (!page.valid() || count < 1 || count > maxLayers || rows[0].clipped) return false;
        foreach (i; 0 .. count)
        {
            const row = &rows[i];
            if (row.mask > Mask.max || (row.mask != Mask.none &&
                (!i || rows[i-1].mask != Mask.none || row.clipped || row.blend != Blend.normal))) return false;
            if (row.folder[0])
            {
                if (row.mask != Mask.none || layerName(row.folderLabel()) != row.folder) return false;
                const first = folderIndex(row.folder);
                if (first < i && (rows[artwork(i-1)].folder != row.folder ||
                                  rows[first].collapsed != row.collapsed ||
                                  rows[first].folderHidden != row.folderHidden)) return false;
            }
            else if (row.collapsed || row.folderHidden || row.folder != layerName(null)) return false;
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
            if (i < prior || hiddenAt(i) != s.layerHidden || rows[i].locked != s.layerLocked ||
                rows[i].opacity != s.layerOpacity || rows[i].blend != s.layerBlend ||
                clipBase(i) != s.clipBase || maskFor(i) != s.maskFor || effect(i) != s.layerMask) return false;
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
        if (rank < 0 || rows[rank].locked || rows[rank].mask != Mask.none || mode > Blend.max) return false;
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
        if (rank < 0 || !writableAt(rank)) return -1;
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

    private ObjectName maskName() const
    {
        foreach (int i; 1 .. maxLayers+1)
        {
            auto name = layerName("Mask 0"w);
            int offset = 5;
            if (i >= 100) name[offset++] = cast(wchar)('0'+i/100);
            if (i >= 10) name[offset++] = cast(wchar)('0'+(i/10)%10);
            name[offset] = cast(wchar)('0'+i%10);
            bool taken;
            foreach (ref row; rows[0..count]) if (row.name == name) { taken = true; break; }
            if (!taken) return name;
        }
        return ObjectName.init;
    }

    // Exchange adjacent artwork rows together with their masks.
    private bool movePair(int rank, bool up)
    {
        if (rows[rank].mask != Mask.none || (hasMask(rank) && rows[rank+1].locked)) return false;
        int left = rank;
        if (!up)
        {
            if (!rank) return false;
            left = rank-1;
            if (rows[left].mask != Mask.none) --left;
        }
        const middle = left+(hasMask(left) ? 2 : 1);
        if (middle >= count) return false;
        const end = middle+(hasMask(middle) ? 2 : 1);
        exchange(left,middle,end);
        return true;
    }

    // Swap two contiguous blocks without reversing the order inside either.
    private void exchange(int left, int middle, int end)
    {
        Layer[maxLayers] pair = void;
        int n;
        foreach (ref row; rows[middle..end]) pair[n++] = row;
        foreach (ref row; rows[left..middle]) pair[n++] = row;
        rows[left..end] = pair[0..n];
    }

    // The drawing and its layer rows are both in back-to-front order.
    // Include each attached mask and the followers of an independent base.
    private int blockEnd(int from, bool folder) const
    {
        if (folder) return folderTop(from)+1;
        int after = from+(hasMask(from) ? 2 : 1);
        if (!rows[from].clipped)
            while (after < count && rows[after].clipped)
            {
                if (rows[after].folder != rows[from].folder) return -1;
                after += hasMask(after) ? 2 : 1;
            }
        return after;
    }

    CopyStatus planCopy(uint id, bool folder, const(Stroke)[] items, out LayerCopy plan) const
    {
        const rank = find(id);
        if (rank < 0 || rows[rank].mask != Mask.none || (folder && !rows[rank].folder[0]))
            return CopyStatus.invalid;
        const first = folder ? folderBottom(rank) : rank;
        const after = blockEnd(rank,folder);
        if (after < 0 || (folder && (rows[first].clipped || (after < count && rows[after].clipped))))
            return CopyStatus.clipping;
        foreach (ref row; rows[first..after]) if (row.locked) return CopyStatus.locked;
        if (count+after-first > maxLayers) return CopyStatus.layersFull;

        int start;
        while (start < items.length && find(items[start].layer) < first) ++start;
        int end = start;
        while (end < items.length && find(items[end].layer) < after)
        {
            if (items[end].locked) return CopyStatus.locked;
            ++end;
        }
        if (items.length+end-start > maxCurves) return CopyStatus.objectsFull;
        plan = LayerCopy(first,after,start,end);
        return CopyStatus.ready;
    }

    private ObjectName copyName(const(wchar)[] original, bool folder) const
    {
        // Keep the suffix intact and never cut a surrogate pair.
        foreach (int i; 1 .. maxLayers+1)
        {
            ObjectName name = 0;
            const room = nameLimit-(i == 1 ? 5 : i < 10 ? 7 : i < 100 ? 8 : 9);
            size_t n = original.length < room ? original.length : room;
            if (original[n-1] >= 0xd800 && original[n-1] <= 0xdbff) --n;
            while (n && original[n-1] == ' ') --n;
            foreach (j; 0 .. n) name[j] = original[j];
            foreach (c; " copy"w) name[n++] = c;
            if (i > 1)
            {
                name[n++] = ' ';
                if (i >= 100) name[n++] = cast(wchar)('0'+i/100);
                if (i >= 10) name[n++] = cast(wchar)('0'+(i/10)%10);
                name[n++] = cast(wchar)('0'+i%10);
            }
            bool used;
            foreach (ref row; rows[0..count])
                if ((folder ? row.folder : row.name) == name) { used = true; break; }
            if (!used) return name;
        }
        return layerName(null);
    }

    // Only private candidates reach this method. The input drawing is separate
    // from the output buffer, so capacity or validation failures cannot leak.
    CopyStatus duplicateRows(uint id, bool folder, const(Stroke)[] original, out LayerCopy plan)
    {
        const status = planCopy(id,folder,original,plan);
        if (status != CopyStatus.ready) return status;
        const title = folder ? copyName(rows[plan.first].folderLabel(),true) : layerName(null);
        const oldCount = count;
        foreach (i; plan.first .. plan.after)
        {
            auto row = rows[i];
            row.id = freeId();
            row.name = copyName(rows[i].label(),false);
            if (folder && row.mask == Mask.none) row.folder = title;
            rows[count++] = row;
        }
        exchange(plan.after,oldCount,count);
        return valid() ? CopyStatus.ready : CopyStatus.invalid;
    }

    // The boundary is in the original back-to-front stack. The caller
    // uses it to draw a line without changing the saved order on hover.
    Placement reorder(LayerOrder move, out int boundary)
    {
        boundary = -1;
        const from = find(move.source), to = find(move.target);
        if (from < 0 || to < 0 || rows[from].mask != Mask.none || rows[to].mask != Mask.none)
            return Placement.invalid;
        if (move.folder && !rows[from].folder[0]) return Placement.invalid;
        const inside = !move.folder && rows[from].folder[0] != 0;
        const targetBlock = !inside && rows[to].folder[0] != 0;
        boundary = move.above ?
            (targetBlock ? folderTop(to)+1 : to+(hasMask(to) ? 2 : 1)) :
            (targetBlock ? folderBottom(to) : to);
        if (inside && rows[from].folder != rows[to].folder) return Placement.membership;

        const first = move.folder ? folderBottom(from) : from;
        const after = blockEnd(from,move.folder);
        if (after < 0) return Placement.clipping;
        if (boundary >= first && boundary <= after) return Placement.unchanged;
        const left = boundary < first ? boundary : first;
        const end = boundary > after ? boundary : after;
        foreach (ref row; rows[left..end]) if (row.locked) return Placement.locked;

        auto next = this;
        next.exchange(left,boundary < first ? first : after,end);
        if (!next.valid()) return Placement.clipping;
        foreach (i; 0 .. count)
        {
            const j = next.find(rows[i].id);
            if (next.maskFor(j) != maskFor(i) || next.clipBase(j) != clipBase(i))
                return Placement.clipping;
        }
        this = next;
        return Placement.ready;
    }

    private bool moveFolder(int rank, bool up)
    {
        if (rows[rank].mask != Mask.none || !rows[rank].folder[0]) return false;
        const first = folderBottom(rank), after = folderTop(rank)+1;
        if (up ? after == count : !first) return false;
        const left = up ? first : folderBottom(first-1);
        const middle = up ? after : first;
        const end = up ? folderTop(after)+1 : after;
        foreach (ref member; rows[left..end]) if (member.locked) return false;
        exchange(left,middle,end);
        return true;
    }

    private bool organize(int rank, LayerOp op, ObjectName name)
    {
        auto row = &rows[rank];
        if (row.mask != Mask.none) return false;
        if (op == LayerOp.folder)
        {
            if (row.locked || row.folder[0] || !name[0]) return false;
            const first = folderIndex(name);
            row.folder = name;
            row.collapsed = first >= 0 && rows[first].collapsed;
            row.folderHidden = first >= 0 && rows[first].folderHidden;
            return valid(); // Reject a gap between members.
        }
        if (!row.folder[0]) return false;
        if (op == LayerOp.unfile)
        {
            if (row.locked) return false;
            row.folder[] = 0;
            row.collapsed = row.folderHidden = false;
            return valid();
        }
        if (op == LayerOp.renameFolder && (!name[0] || folderIndex(name) >= 0)) return false;
        const top = folderTop(rank);
        foreach (i; folderBottom(rank) .. top+1)
        {
            auto member = &rows[i];
            if (member.mask != Mask.none) continue;
            if (op == LayerOp.collapse || op == LayerOp.expand)
                member.collapsed = op == LayerOp.collapse;
            else if (op == LayerOp.hideFolder || op == LayerOp.showFolder)
                member.folderHidden = op == LayerOp.hideFolder;
            else if (member.locked) return false;
            else if (op == LayerOp.renameFolder) member.folder = name;
            else
            {
                member.folder[] = 0;
                member.collapsed = member.folderHidden = false;
            }
        }
        return valid();
    }

    // Each independent base is one alternative. Its own clipped highlights
    // and masks keep their individual settings. Reject a partial clipping
    // stack so switching the folder cannot affect paint outside it.
    Placement variantStatus(uint id, const(Stroke)[] items) const
    {
        const rank = find(id);
        if (rank < 0 || !rows[rank].folder[0] || rows[rank].clipped || rows[rank].mask != Mask.none)
            return Placement.invalid;
        const first = folderBottom(rank), after = folderTop(rank)+1;
        if (rows[first].clipped || (after < count && rows[after].clipped)) return Placement.clipping;
        int bases;
        bool change = rows[rank].folderHidden;
        foreach (i; first .. after)
        {
            const row = &rows[i];
            if (row.locked) return Placement.locked;
            if (row.mask != Mask.none || row.clipped) continue;
            ++bases;
            if (row.hidden != (i != rank)) change = true;
        }
        if (bases < 2) return Placement.invalid;
        foreach (ref s; items) if (s.locked)
        {
            const i = find(s.layer);
            if (i >= first && i < after) return Placement.locked;
        }
        return change ? Placement.ready : Placement.unchanged;
    }

    // Panel order is front to back. When only one base eye is on, step
    // from it even if the active member is a mask or a different layer.
    Placement adjacentVariant(uint member, bool above, const(Stroke)[] items, out uint target) const
    {
        const rank = find(member);
        if (rank < 0) return Placement.invalid;
        const owner = artwork(rank);
        if (!rows[owner].folder[0]) return Placement.invalid;
        const first = folderBottom(owner), top = folderTop(owner);
        int start = rows[owner].clipped ? find(clipBase(owner)) : owner;
        if (start < first) return Placement.clipping;
        const status = variantStatus(rows[start].id,items);
        if (status != Placement.ready && status != Placement.unchanged) return status;
        int visible, sole;
        foreach (i; first .. top+1)
        {
            if (rows[i].mask != Mask.none || rows[i].clipped || rows[i].hidden) continue;
            sole = i;
            ++visible;
        }
        if (visible == 1) start = sole;
        int next = start;
        foreach (i; first .. top+1)
        {
            next = above ? (next == top ? first : next+1) : (next == first ? top : next-1);
            if (rows[next].mask != Mask.none || rows[next].clipped) continue;
            target = rows[next].id;
            return Placement.ready;
        }
        return Placement.invalid;
    }

    // Validate the entire selection against the original stack before
    // changing a single row. Every chosen base must own a distinct folder.
    Placement variantPlan(const(Stroke)[] items, const(uint)[] ids) const
    {
        if (!ids.length || ids.length > maxVariantFolders) return Placement.invalid;
        bool[maxLayers] seen;
        bool changes;
        foreach (id; ids)
        {
            const status = variantStatus(id,items);
            if (status != Placement.ready && status != Placement.unchanged) return status;
            const key = folderBottom(find(id));
            if (seen[key]) return Placement.invalid;
            seen[key] = true;
            if (status == Placement.ready) changes = true;
        }
        if (!ordered(items)) return Placement.invalid;
        return changes ? Placement.ready : Placement.unchanged;
    }

    Placement setVariants(Stroke[] items, const(uint)[] ids)
    {
        const plan = variantPlan(items,ids);
        if (plan != Placement.ready) return plan;
        foreach (id; ids)
        {
            const rank = find(id);
            foreach (i; folderBottom(rank) .. folderTop(rank)+1)
            {
                if (rows[i].mask != Mask.none) continue;
                rows[i].folderHidden = false;
                if (!rows[i].clipped) rows[i].hidden = i != rank;
            }
        }
        foreach (ref s; items) s.layerHidden = hiddenAt(find(s.layer));
        return Placement.ready;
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
        if (rank < 0) return false;
        if (rows[rank].locked && op != LayerOp.lock && op != LayerOp.visibility &&
            op != LayerOp.collapse && op != LayerOp.expand &&
            op != LayerOp.hideFolder && op != LayerOp.showFolder) return false;
        const before = this;
        auto row = &rows[rank];
        final switch (op)
        {
            case LayerOp.add: return false;
            case LayerOp.folder: case LayerOp.unfile: case LayerOp.renameFolder:
            case LayerOp.dissolve: case LayerOp.collapse: case LayerOp.expand:
            case LayerOp.hideFolder: case LayerOp.showFolder:
                if (!organize(rank,op,name)) return false;
                if (op == LayerOp.collapse || op == LayerOp.expand || op == LayerOp.renameFolder) return true;
                // Joining or leaving a hidden folder also changes inherited visibility.
                foreach (ref s; items)
                {
                    const i = find(s.layer);
                    if (i < 0) return false;
                    s.layerHidden = hiddenAt(i);
                }
                return true;
            case LayerOp.raiseFolder: case LayerOp.lowerFolder:
                if (!moveFolder(rank,op == LayerOp.raiseFolder)) return false;
                break;
            case LayerOp.rename: row.name = name; break;
            case LayerOp.mask:
                if (count == maxLayers || row.mask != Mask.none || hasMask(rank)) return false;
                const idMask = freeId();
                const title = maskName();
                for (int j = count; j > rank+1; --j) rows[j] = rows[j-1];
                rows[rank+1] = Layer(idMask,title);
                rows[rank+1].mask = Mask.hide;
                ++count;
                break;
            case LayerOp.conceal: case LayerOp.reveal:
                if (row.mask == Mask.none) return false;
                row.mask = op == LayerOp.conceal ? Mask.hide : Mask.reveal;
                break;
            case LayerOp.releaseMask:
                if (row.mask == Mask.none || rows[rank-1].locked) return false;
                // Keep every path and avoid inserting paint into a clipping stack.
                auto detached = *row;
                detached.mask = Mask.none;
                detached.hidden = true;
                foreach (i; rank+1 .. count) rows[i-1] = rows[i];
                rows[count-1] = detached;
                break;
            case LayerOp.clip: case LayerOp.unclip:
                if (row.mask != Mask.none) return false;
                row.clipped = op == LayerOp.clip;
                break;
            case LayerOp.showOnly:
                const uint[1] choice = [id];
                const status = setVariants(items,choice[]);
                return status == Placement.ready || status == Placement.unchanged;
            case LayerOp.visibility: row.hidden = !row.hidden; break;
            case LayerOp.lock: row.locked = !row.locked; break;
            case LayerOp.remove:
                if (count == 1 || hasMask(rank) || (row.mask != Mask.none && rows[rank-1].locked)) return false;
                foreach (ref s; items) if (s.layer == id) return false;
                foreach (i; rank+1 .. count) rows[i-1] = rows[i];
                rows[--count] = Layer.init;
                break;
            case LayerOp.raise: case LayerOp.lower:
                if (!movePair(rank,op == LayerOp.raise)) return false;
                break;
            case LayerOp.assign:
                if (!ids.length || !writableAt(rank)) return false;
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
        // A folder move must preserve every clipping base, including those
        // outside both blocks. Ordinary layer moves still protect locked clips.
        const whole = op == LayerOp.raiseFolder || op == LayerOp.lowerFolder;
        foreach (i; 0 .. count)
            if ((whole || rows[i].locked) && rows[i].clipped && clipBase(i) != before.clipBase(before.find(rows[i].id)))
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
