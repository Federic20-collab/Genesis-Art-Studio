// SPDX-License-Identifier: 0BSD
module studio.groups;

import studio.curves;
import studio.transform : Members;

// "Iris / outer rim" supplies a group only when the artist requests it.
const(wchar)[] namePrefix(ref const Stroke s)
{
    const label = s.label();
    foreach (i,c; label) if (c == '/')
    {
        size_t end = i, after = i+1;
        while (end && label[end-1] == ' ') --end;
        while (after < label.length && label[after] == ' ') ++after;
        if (end && after < label.length) return label[0..end];
        break;
    }
    return null;
}

struct GroupRow
{
    int count, hidden, locked, selected;

    bool allHidden() const { return count && hidden == count; }
    bool allLocked() const { return count && locked == count; }
}

struct GroupIndex
{
    // One representative per exact name. The frontmost member owns
    // the displayed row. Object order in the drawing never changes.
    int[maxCurves] representative;
    GroupRow[maxCurves] rows;
    int count, total;
    bool prefixes;

    void rebuild(const(Stroke)[] items, ref const Members selected)
    {
        enum capacity = maxCurves*2;
        int[capacity] buckets;
        count = cast(int)items.length;
        total = 0;
        prefixes = false;
        foreach_reverse (i; 0 .. count)
        {
            const s = &items[i];
            uint h = 2166136261;
            foreach (c; s.groupName()) h = (h^c)*16777619;
            uint slot = h%capacity;
            while (buckets[slot] && items[buckets[slot]-1].group != s.group)
                slot = (slot+1)%capacity;
            if (!buckets[slot])
            {
                buckets[slot] = i+1;
                rows[i] = GroupRow.init;
                ++total;
            }
            const first = buckets[slot]-1;
            representative[i] = first;
            auto row = &rows[first];
            ++row.count;
            if (s.invisible()) ++row.hidden;
            if (s.frozen()) ++row.locked;
            if (selected.has(i)) ++row.selected;
            if (!s.group[0] && !s.frozen() && namePrefix(*s).length) prefixes = true;
        }
    }

    int row(int index) const
    {
        return index >= 0 && index < count ? representative[index] : -1;
    }
}

ObjectName suggestGroup(const(Stroke)[] items, ref const Members selection)
{
    ObjectName common = 0;
    bool first = true;
    foreach (i,ref s; items)
    {
        if (!selection.has(cast(int)i)) continue;
        if (first) { common = s.group; first = false; }
        else if (common != s.group) { common[] = 0; break; }
    }
    if (common[0]) return common;
    foreach (i; 1 .. maxCurves+2)
    {
        ObjectName value = 0;
        size_t n;
        foreach (c; "Group "w) value[n++] = c;
        int div = i >= 100 ? 100 : i >= 10 ? 10 : 1;
        for (; div; div /= 10) value[n++] = cast(wchar)('0'+i/div%10);
        bool taken;
        foreach (ref s; items) if (s.group == value) { taken = true; break; }
        if (!taken) return value;
    }
    return common;
}
