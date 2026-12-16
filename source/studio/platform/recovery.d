// SPDX-License-Identifier: 0BSD
module studio.platform.recovery;

import core.sys.windows.windef;
import core.sys.windows.winbase;
import core.sys.windows.winnt;
import studio.contour;
import studio.view : Page;
import studio.curves;
import studio.document;
import studio.editor;
import studio.platform.files;

enum draftFilter = "Draft-*.gasdraft"w;
private enum prefix = "Draft-"w;
private enum suffix = ".gasdraft"w;

// A draft wraps an ordinary native drawing. An optional leading section
// preserves the open Path without inventing closing edges in the drawing.
private bool decode(ref Reader r, ref Contour draft, ref Style style, out uint active)
{
    if (!r.take("GenesisArtStudioRecovery")) return false;
    const form = r.token();
    if (form != "1" && form != "2" && form != "3") return false;
    const alpha = form != "1";
    const pos = r.pos;
    if (r.take("active")) { active = r.number(uint.max-1); if (!active) return false; }
    else r.pos = pos;
    if (!r.take("pending")) return false;
    draft.count = r.number(maxNodes);
    if (r.failed) return false;
    if (draft.count)
    {
        if (!r.take("brush")) return false;
        style.width = r.lineWidth(form == "3");
        style.profile = cast(Profile)r.number(Profile.max);
        auto p = &style.paint;
        if (r.failed || !style.width || !r.paint(p.stroke,p.outline) ||
            !r.paint(p.fill,p.solid) || (!p.outline && !p.solid)) return false;
        if (alpha)
        {
            if (!r.take("opacity")) return false;
            p.strokeOpacity = r.number(100);
            p.fillOpacity = r.number(100);
            if (r.failed) return false;
        }
        foreach (i; 0 .. draft.count)
        {
            if (!r.take("point")) return false;
            auto n = &draft.nodes[i];
            n.anchor = r.point();
            n.incoming = r.point();
            n.outgoing = r.point();
            // The embedded document that follows the draft carries its page size.
            if (r.failed) return false;
        }
    }
    r.skip();
    return r.pos < r.text.length;
}

private bool fitsPage(ref const Contour draft, Page page)
{
    foreach (i; 0 .. draft.count) if (!inPage(draft.nodes[i].anchor,page)) return false;
    return true;
}

private bool encode(ref Writer w, ref const Editor e)
{
    const halves = e.plotting() && e.pen.width != cast(int)e.pen.width;
    const alpha = halves || (e.plotting() && e.pen.paint.translucent());
    w.add(halves ? "GenesisArtStudioRecovery 3\n" :
          alpha ? "GenesisArtStudioRecovery 2\n" : "GenesisArtStudioRecovery 1\n");
    if (e.activeLayer != 1 || e.layers.count > 1)
    {
        w.add("active "); w.number(e.activeLayer); w.put('\n');
    }
    w.add("pending ");
    w.number(e.draft.count);
    w.put('\n');
    if (e.plotting())
    {
        w.add("brush ");
        w.lineWidth(e.pen.width);
        w.put(' ');
        w.number(e.pen.profile);
        w.put(' ');
        const paint = e.pen.paint;
        w.color(paint.stroke);
        w.add(paint.outline ? " on " : " off ");
        w.color(paint.fill);
        w.add(paint.solid ? " on\n" : " off\n");
        if (alpha)
        {
            w.add("opacity "); w.number(paint.strokeOpacity); w.put(' ');
            w.number(paint.fillOpacity); w.put('\n');
        }
        foreach (i; 0 .. e.draft.count)
        {
            const n = &e.draft.nodes[i];
            w.add("point");
            w.point(n.anchor);
            w.point(n.incoming);
            w.point(n.outgoing);
            w.put('\n');
        }
    }
    const items = e.strokes[0..e.count];
    if (!serialize(w,items,e.layers)) return false;

    auto r = Reader(w.buffer[0..w.used]);
    Contour test;
    Style pen;
    uint active;
    if (!decode(r,test,pen,active) || (active && active != e.activeLayer) || test.count != e.draft.count) return false;
    if (!fitsPage(test,e.layers.page) || (test.count && e.pen != pen)) return false;
    foreach (i; 0 .. test.count) if (test.nodes[i] != e.draft.nodes[i]) return false;
    return matchesDocument(r.text[r.pos..$],items,e.layers);
}

private size_t length(const(wchar)* s)
{
    size_t i;
    while (i < pathLimit && s[i]) ++i;
    return i;
}

private bool append(ref FilePath path, const(wchar)[] s)
{
    const n = length(path.ptr);
    if (n+s.length >= path.length) return false;
    path[n..n+s.length] = s[];
    path[n+s.length] = 0;
    return true;
}

private bool regular(const(wchar)* path, bool directory)
{
    const attr = GetFileAttributesW(path);
    return attr != uint.max && !(attr & FILE_ATTRIBUTE_REPARSE_POINT) &&
           ((attr & FILE_ATTRIBUTE_DIRECTORY) != 0) == directory;
}

private bool ensure(ref FilePath folder, wstring part)
{
    if (!append(folder,part)) return false;
    CreateDirectoryW(folder.ptr,null);
    return regular(folder.ptr,true);
}

private void digits(ref FilePath path, uint n, int places)
{
    size_t i = length(path.ptr);
    foreach_reverse (k; 0 .. places)
    {
        path[i+k] = cast(wchar)('0'+n%10);
        n /= 10;
    }
    path[i+places] = 0;
}

private bool allowed(wchar c)
{
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
           (c >= '0' && c <= '9') || c == '_' || c == '-' || c == ' ';
}

// Use UTC and process identity. Keep just a short, safe hint of the
// drawing's basename. The recovery file contains no source path.
private void makeName(ref FilePath path, const(wchar)* title, uint serial)
{
    SYSTEMTIME now;
    GetSystemTime(&now);
    append(path,prefix);
    const end = length(title);
    size_t first = end;
    while (first && title[first-1] != '\\' && title[first-1] != '/') --first;
    if (first == end) append(path,"Untitled"w);
    else
    {
        auto n = length(path.ptr);
        const limit = end-first > 7 ? end-7 : end;
        for (auto k = first; k < limit && k < first+36; ++k)
            path[n++] = allowed(title[k]) ? title[k] : '_';
        path[n] = 0;
    }
    append(path,"-"w);
    digits(path,now.wYear,4);
    digits(path,now.wMonth,2);
    digits(path,now.wDay,2);
    append(path,"-"w);
    digits(path,now.wHour,2);
    digits(path,now.wMinute,2);
    digits(path,now.wSecond,2);
    append(path,"-"w);
    digits(path,now.wMilliseconds,3);
    append(path,"-"w);
    digits(path,GetCurrentProcessId(),10);
    append(path,"-"w);
    digits(path,serial,5);
    append(path,suffix);
}

private bool validLeaf(const(wchar)[] name)
{
    // Reject extra separators, streams, unrelated files and overlong names.
    enum layout = "-00000000-000000-000-0000000000-00000"w;
    enum fixed = prefix.length+layout.length+suffix.length;
    if (name.length <= fixed || name.length > fixed+36) return false;
    foreach (i,c; prefix) if (name[i] != c) return false;
    foreach (i,c; suffix) if (name[name.length-suffix.length+i] != c) return false;
    const start = name.length-layout.length-suffix.length;
    foreach (i,c; layout)
        if (c == '0' ? name[start+i] < '0' || name[start+i] > '9' : name[start+i] != c) return false;
    foreach (c; name[prefix.length..start]) if (!allowed(c)) return false;
    return true;
}

private struct Slot
{
    FilePath path = 0;
    Block baseline;
    HANDLE lock;

    bool claim()
    {
        FilePath marker = path;
        if (!append(marker,".lock"w)) return false;
        auto h = CreateFileW(marker.ptr,GENERIC_WRITE | DELETE,0,null,CREATE_NEW,
            FILE_ATTRIBUTE_TEMPORARY | FILE_FLAG_DELETE_ON_CLOSE,null);
        if (h == INVALID_HANDLE_VALUE) return false;
        lock = h;
        return true;
    }

    bool close(bool discard)
    {
        bool ok = true;
        if (lock)
        {
            // Only retire a recovery file whose bytes are still our own.
            if (discard && baseline.bytes.length)
                ok = regular(path.ptr,false) && unchanged(path.ptr,baseline) && DeleteFileW(path.ptr) != 0;
            CloseHandle(lock);
            lock = null;
        }
        baseline.free();
        return ok;
    }

    bool publish(const(char)[] data)
    {
        const exists = baseline.bytes.length != 0;
        if (exists && !regular(path.ptr,false)) return false;
        return writeFile(path.ptr,data,exists,exists ? &baseline : null);
    }
}

// Read into separate storage before asking the user to leave their canvas.
struct Pending
{
    private Slot slot;
    private Document drawing;
    private uint activeLayer;
    private Contour draft;
    private Style pen;

    void cancel() { slot.close(false); }
}

struct Recovery
{
    private FilePath folder = 0;
    private size_t base;
    private Slot active;
    private ulong lastRevision;
    private Style lastPen;
    private Contour lastPath;
    private bool attempted, rotate;
    private uint serial;
    bool failed, available;

    const(wchar)* directory() const { return folder.ptr; }
    const(wchar)* current() const { return active.lock ? active.path.ptr : null; }

    bool initialize()
    {
        FilePath path = 0;
        const n = GetEnvironmentVariableW("LOCALAPPDATA"w.ptr,path.ptr,path.length);
        if (n < 3 || n >= pathLimit-160 || path[1] != ':' || path[2] != '\\') return false;
        if (!ensure(path,"\\Genesis Art Studio"w) || !ensure(path,"\\Recovery"w)) return false;
        return atFolder(path.ptr);
    }

    bool atFolder(const(wchar)* path)
    {
        const n = length(path);
        if (n == 0 || n >= pathLimit-120 || !regular(path,true)) return false;
        folder[0..n] = path[0..n];
        folder[n] = 0;
        if (folder[n-1] != '\\') append(folder,"\\"w);
        base = length(folder.ptr);
        available = find();
        return true;
    }

    bool find() const
    {
        if (!base) return false;
        FilePath glob = folder;
        append(glob,draftFilter);
        WIN32_FIND_DATAW data;
        auto h = FindFirstFileW(glob.ptr,&data);
        if (h == INVALID_HANDLE_VALUE) return false;
        scope(exit) FindClose(h);
        do
        {
            if (data.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) continue;
            const name = data.cFileName[0..length(data.cFileName.ptr)];
            if (!validLeaf(name)) continue;
            FilePath marker = folder;
            if (append(marker,name) && append(marker,".lock"w) &&
                GetFileAttributesW(marker.ptr) == uint.max) return true;
        } while (FindNextFileW(h,&data));
        return false;
    }

    private bool reserve(ref Slot next, const(wchar)* title)
    {
        if (!base) return false;
        foreach (attempt; 0 .. 8)
        {
            next.path = folder;
            makeName(next.path,title,++serial);
            if (GetFileAttributesW(next.path.ptr) == uint.max && next.claim()) return true;
        }
        return false;
    }

    private bool save(ref const Editor e, const(wchar)* title)
    {
        if (!base) return false;
        Block data;
        if (!data.allocate(maxInput)) return false;
        scope(exit) data.free();
        auto w = Writer(data.bytes);
        if (!encode(w,e)) return false;
        data.bytes = data.bytes[0..w.used];
        if (!active.lock || rotate)
        {
            Slot next;
            if (!reserve(next,title)) return false;
            if (!next.publish(data.bytes)) { next.close(false); return false; }
            // After a crash a previous staging file might still exist.
            // Write to a new slot before retiring the recovered snapshot.
            if (!active.close(true)) available = find();
            active = next;
            rotate = false;
        }
        else if (!active.publish(data.bytes)) return false;
        active.baseline.free();
        active.baseline = data;
        data.bytes = null;
        return true;
    }

    // Refresh can run on every pointer event. File access is limited to
    // completed edits, placed nodes and explicit retries.
    void sync(ref const Editor e, const(wchar)* title, bool retry = false)
    {
        if (e.busy()) return;
        if (!e.dirty())
        {
            if (active.lock && !active.close(true)) available = find();
            attempted = rotate = failed = false;
            return;
        }
        if (!retry && attempted && lastRevision == e.revision() &&
            lastPath.count == e.draft.count && (!e.plotting() ||
            (lastPen == e.pen && lastPath == e.draft))) return;
        if (retry && !base) initialize();
        attempted = true;
        lastRevision = e.revision();
        lastPath = e.draft;
        lastPen = e.pen;
        failed = !save(e,title);
    }

    bool read(const(wchar)* path, ref Pending candidate)
    {
        candidate.cancel();
        const n = length(path);
        if (!base || n <= base || n >= pathLimit || !validLeaf(path[base..n])) return false;
        foreach (i; 0 .. base) if (path[i] != folder[i]) return false;
        if (!regular(path,false)) return false;
        auto slot = &candidate.slot;
        slot.path[0..n] = path[0..n];
        slot.path[n] = 0;
        if (!slot.claim()) return false;
        if (readProject(path,slot.baseline))
        {
            auto r = Reader(slot.baseline.bytes);
            if (decode(r,candidate.draft,candidate.pen,candidate.activeLayer) &&
                parse(r.text[r.pos..$],candidate.drawing) &&
                fitsPage(candidate.draft,candidate.drawing.layers.page) &&
                (!candidate.activeLayer || candidate.drawing.layers.find(candidate.activeLayer) >= 0) &&
                (!candidate.draft.count || candidate.drawing.layers.writable(candidate.activeLayer ? candidate.activeLayer : 1)) &&
                (!candidate.draft.count || candidate.drawing.count < maxCurves)) return true;
        }
        candidate.cancel();
        return false;
    }

    bool install(ref Pending candidate, ref Editor e)
    {
        if (!candidate.slot.lock || !unchanged(candidate.slot.path.ptr,candidate.slot.baseline)) return false;
        close(true);
        active = candidate.slot;
        candidate.slot.lock = null;
        candidate.slot.baseline.bytes = null;
        rotate = attempted = true;
        failed = false;
        e.recover(candidate.drawing.content(),candidate.draft,candidate.pen,candidate.drawing.layers);
        if (candidate.activeLayer) e.activeLayer = candidate.activeLayer;
        lastRevision = e.revision();
        lastPath = e.draft;
        lastPen = e.pen;
        available = find();
        return true;
    }

    // The host discards only after an accepted close or document change.
    // Error exits release ownership while retaining the last valid bytes.
    void close(bool discard)
    {
        active.close(discard);
        attempted = rotate = failed = false;
    }
}
