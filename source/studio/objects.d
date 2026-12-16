// SPDX-License-Identifier: 0BSD
module studio.objects;

import studio.curves;
import studio.editor;
import studio.view;
import studio.groups;
import studio.layers;

enum ChangeKind { added, changed, reordered, removed }

struct ObjectChange
{
    uint id;
    int current, saved;
    ChangeKind kind;
}

// Match stable IDs first. An insertion by itself moves indices but does
// not change the order of any two surviving objects.
struct VersionChanges
{
    ObjectChange[2*maxCurves] rows;
    int count;

    void compare(const(Stroke)[] current, const(Stroke)[] saved)
    {
        count = 0;
        if (current.length > maxCurves || saved.length > maxCurves) return;
        bool[maxCurves] retained, crossed;
        int[maxCurves] prior = void;
        int high = -1;
        foreach (i, ref s; current)
        {
            prior[i] = -1;
            foreach (j, ref old; saved) if (s.id == old.id)
            {
                prior[i] = cast(int)j;
                retained[j] = true;
                if (prior[i] < high) crossed[i] = true;
                else high = prior[i];
                break;
            }
        }
        int low = cast(int)saved.length;
        foreach_reverse (i; 0 .. current.length)
        {
            if (prior[i] < 0) continue;
            if (prior[i] > low) crossed[i] = true;
            else low = prior[i];
        }
        foreach (i, ref s; current)
        {
            const j = prior[i];
            ChangeKind kind;
            if (j < 0) kind = ChangeKind.added;
            else if (!s.equivalent(saved[j])) kind = ChangeKind.changed;
            else if (crossed[i]) kind = ChangeKind.reordered;
            else continue;
            rows[count++] = ObjectChange(s.id,cast(int)i,j,kind);
        }
        foreach (j, ref s; saved) if (!retained[j])
            rows[count++] = ObjectChange(s.id,-1,cast(int)j,ChangeKind.removed);
    }

    int step(uint last, bool previous) const
    {
        if (!count) return -1;
        foreach (i; 0 .. count)
            if (rows[i].id == last) return (i+(previous ? count-1 : 1))%count;
        return previous ? count-1 : 0;
    }
}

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

private bool matches(ref const Stroke s, const(wchar)[] query, bool groups)
{
    size_t i;
    while (i < query.length)
    {
        while (i < query.length && query[i] == ' ') ++i;
        const begin = i;
        while (i < query.length && query[i] != ' ') ++i;
        if (begin == i) return true;
        const word = query[begin..i];
        if (groups)
        {
            if (!contains(s.group[0] ? s.groupName() : "Ungrouped"w,word)) return false;
        }
        else if (word[0] == '#')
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
        else if (!contains(s.label(),word) && !contains(s.groupName(),word)) return false;
    }
    return true;
}

struct ObjectList
{
    enum width = 336;
    enum top = 96;
    enum row = 34;
    enum footer = 94;
    // On a short canvas share the search row with the opacity control
    // and use one line of actions, keeping at least one layer reachable.
    bool tight(double height) const { return layers && height < top+row+footer+80; }
    int firstY(double height) const { return tight(height) ? 73 : top; }
    int footerHeight(double height) const { return tight(height) ? 36 : footer+(layers ? 80 : 0); }

    bool opened, typing, groups, layers;
    GroupIndex indexByGroup;

    void showGroups(bool show)
    {
        if (groups == show && !layers) return;
        reset();
        layers = false;
        groups = show;
    }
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
        if (groups) index = indexByGroup.row(index);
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

    // A folder header encodes its bottom artwork rank outside the real
    // layer range. The header has its own eye and no layer ID or lock.
    bool isFolder(int index) const { return layers && index >= maxLayers; }

    bool foldedActive(ref const Editor e) const
    {
        return layers && !size && e.layers.rows[e.folderOwner()].collapsed;
    }

    private int layerIndex(ref const Editor e, int rank) const
    {
        if (rank >= 0 && !size && e.layers.rows[e.layers.artwork(rank)].collapsed)
            return maxLayers+e.layers.folderBottom(rank);
        return rank;
    }

    // Convert a back-to-front insertion boundary into the gap above a
    // displayed row. A collapsed folder occupies exactly one list row.
    int orderGap(ref const Editor e, int boundary, LayerOrder move) const
    {
        if (!layers || size || boundary < 0 || boundary > e.layers.count) return -1;
        if (!boundary) return count;
        const rank = boundary-1;
        const owner = &e.layers.rows[e.layers.artwork(rank)];
        if (owner.folder[0] && e.layers.folderTop(rank) == rank &&
            (move.folder || !e.layers.rows[e.layers.find(move.source)].folder[0]))
            return position(maxLayers+e.layers.folderBottom(rank));
        return position(layerIndex(e,rank));
    }

    void sync(ref const Editor e, double height, bool force = false)
    {
        if (!opened) return;
        const n = cast(int)(height-firstY(height)-footerHeight(height))/row;
        rows = n > 0 ? n : 1;
        count = 0;
        if (layers)
        {
            foreach_reverse (i; 0 .. e.layers.count)
            {
                const owner = &e.layers.rows[e.layers.artwork(i)];
                if (size)
                {
                    // Show individual matches even inside closed folders.
                    if (contains(e.layers.rows[i].label(),query()) || contains(owner.folderLabel(),query()))
                        indices[count++] = i;
                    continue;
                }
                if (owner.folder[0] && e.layers.folderTop(i) == i)
                    indices[count++] = maxLayers+e.layers.folderBottom(i);
                if (!owner.collapsed) indices[count++] = i;
            }
            scrollTo(first);
            const current = layerIndex(e,e.layers.find(e.activeLayer));
            if (force || previousId != e.activeLayer || previousIndex != current) reveal(position(current));
            previousId = e.activeLayer;
            previousIndex = current;
            return;
        }
        if (groups) indexByGroup.rebuild(e.strokes[0..e.count],e.selectedMask());
        foreach_reverse (i; 0 .. e.count)
        {
            if (groups && indexByGroup.row(i) != i) continue;
            if (!size || matches(e.strokes[i],query(),groups)) indices[count++] = i;
        }
        scrollTo(first);
        const id = e.selected < 0 ? 0 : e.strokes[e.selected].id;
        if (force || (id && (previousId != id || previousIndex != e.selected)))
            reveal(position(e.selected));
        previousId = id;
        previousIndex = e.selected;
    }

    private bool chooseGroups(ref Editor e, int start, int end, int primary, bool toggle)
    {
        bool[maxCurves] chosen;
        foreach (i; start .. end) chosen[indices[i]] = true;
        bool remove = toggle;
        if (toggle)
            foreach (i; 0 .. e.count)
                if (chosen[indexByGroup.row(i)] && e.strokes[i].editable() && !e.selectedAt(i)) remove = false;
        int[maxCurves] result = void;
        int used, focus = -1;
        foreach (i; 0 .. e.count)
        {
            const row = indexByGroup.row(i);
            if (!e.strokes[i].editable()) continue;
            if (!(chosen[row] ? !remove : toggle && e.selectedAt(i))) continue;
            if (row == primary) focus = i;
            result[used++] = i;
        }
        return e.selectRows(result[0..used],focus);
    }

    bool selectMatches(ref Editor e)
    {
        if (layers)
        {
            if (e.busy() || e.plotting()) return false;
            int[maxCurves] matches = void;
            int n;
            foreach (i; 0 .. e.count)
                if (position(layerIndex(e,e.layers.find(e.strokes[i].layer))) >= 0 && e.strokes[i].editable()) matches[n++] = i;
            return n && e.selectRows(matches[0..n],matches[n-1]);
        }
        if (groups) return chooseGroups(e,0,count,count ? indices[0] : -1,false);
        return e.selectRows(indices[0..count],count ? indices[0] : -1);
    }

    bool choose(ref Editor e, int index, bool toggle = false, bool extend = false)
    {
        if (isFolder(index))
        {
            const bottom = index-maxLayers;
            if (bottom >= e.layers.count || size) return false;
            const owner = &e.layers.rows[bottom];
            return e.changeLayer(owner.collapsed ? LayerOp.expand : LayerOp.collapse,owner.id);
        }
        if (layers) return index >= 0 && index < e.layers.count && e.chooseLayer(e.layers.rows[index].id);
        if (index < 0 || index >= e.count || e.busy() || e.plotting()) return false;
        if (groups)
        {
            const hit = position(index);
            if (hit < 0) return false;
            const prev = extend && !toggle ? position(e.selected) : -1;
            const first = prev >= 0 && prev < hit ? prev : hit;
            const last = prev > hit ? prev : hit;
            return chooseGroups(e,first,last+1,indices[hit],toggle);
        }
        if (toggle) return e.toggleMember(index);
        if (extend)
        {
            const a = position(e.selected), b = position(index);
            if (a >= 0 && b >= 0)
                return e.selectRows(indices[(a < b ? a : b) .. (a > b ? a : b)+1],index);
        }
        e.use(Tool.edit);
        if (!e.selectId(e.strokes[index].id)) return false;
        reveal(position(index));
        return true;
    }

    bool step(ref Editor e, int direction)
    {
        if (!count) return false;
        const current = position(layers ? layerIndex(e,e.layers.find(e.activeLayer)) : e.selected);
        int next = current < 0 ? (direction < 0 ? count-1 : 0) : (current+direction+count)%count;
        // Keyboard navigation selects artwork and never changes the file.
        while (isFolder(indices[next]))
        {
            const bottom = indices[next]-maxLayers;
            if (e.layers.rows[bottom].collapsed)
                return e.chooseLayer(e.layers.rows[e.layers.artwork(e.layers.folderTop(bottom))].id);
            next = (next+direction+count)%count;
        }
        return choose(e,indices[next]);
    }
}

// Include both controls in the frame, even when they extend beyond the page.
bool frameSelection(ref const Editor e, ref View v)
{
    return e.selected >= 0 && !e.strokes[e.selected].invisible() &&
           e.selectionBounds(true).frame(v,e.selectionWidth());
}
