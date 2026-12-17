// SPDX-License-Identifier: 0BSD
module studio.paintfile;

import core.sys.windows.windef;
import core.sys.windows.winbase;
import core.sys.windows.winnt;
import studio.raster;
import studio.platform.files : Block, maxInput;

// Paint version 1 is an append-only little endian journal. Paper may include
// an immutable native vector source. Check the source using the vector reader
// before displaying it. Never write into a source document.
enum maxJournal = 512UL << 20;
private enum magic = 0x31544e4941505347UL; // GSPAINT1
private enum marker = 0x21444e45u;
private struct Header
{
    ulong signature = magic;
    uint format = 1, width, height, side, flags, sourceSize, sourceSum, sum;
}
private struct Entry
{
    uint action, revision, count, tag;
    Recipe recipe;
    uint sum;
}
static assert(Header.sizeof == 40 && Header.sum.offsetof == 36);
private enum legacyPrefix = Entry.recipe.offsetof + Recipe.dynamics.offsetof;
static assert(legacyPrefix == 76 && Entry.sizeof == 104 && Entry.sum.offsetof == 100);

private uint digest(const(void)* p, size_t count, uint hash = 2166136261)
{
    auto input = cast(const(ubyte)*)p;
    foreach (i; 0 .. count) hash = (hash ^ input[i])*16777619u;
    return hash;
}
private bool take(HANDLE file, void* dest, uint bytes)
{
    DWORD got;
    return !bytes || (ReadFile(file,dest,bytes,&got,null) && got == bytes);
}
private bool put(HANDLE file, const(void)* data, uint bytes)
{
    DWORD wrote;
    return !bytes || (WriteFile(file,data,bytes,&wrote,null) && wrote == bytes);
}

struct PaintFile
{
    @disable this(this);
    Raster image;
    Block source;
    private HANDLE handle;
    private bool readonly;
    bool interrupted;
    ulong durable;
    uint lastTag;
    private Recipe recipe;
    private uint count;
    private Sample* samples;

    bool opened() const { return handle !is null; }
    bool writable() const { return opened && !readonly && !interrupted; }
    void close()
    {
        if (handle) CloseHandle(handle);
        handle = null;
        source.free();
        image.dispose();
        if (samples) VirtualFree(samples,0,MEM_RELEASE);
        samples = null;
        readonly = interrupted = false;
        durable = lastTag = count = 0;
    }
    private bool allocate()
    {
        samples = cast(Sample*)VirtualAlloc(null,sampleLimit*Sample.sizeof,
                                          MEM_RESERVE | MEM_COMMIT,PAGE_READWRITE);
        return samples !is null;
    }
    private Status fail(Status s) { close(); return s; }

    bool saveCopy(const(wchar)* path)
    {
        import studio.platform.files : writeFile;
        if (!opened || image.active || !durable || durable > maxJournal) return false;
        Block data;
        if (!data.allocate(durable)) return false;
        scope(exit) data.free();
        LARGE_INTEGER start, resume;
        if (!SetFilePointerEx(handle,start,&resume,FILE_CURRENT) ||
            !SetFilePointerEx(handle,start,null,FILE_BEGIN)) return false;
        const ok = take(handle,data.bytes.ptr,cast(uint)durable);
        if (!SetFilePointerEx(handle,resume,null,FILE_BEGIN)) { readonly = true; return false; }
        return ok && writeFile(path,data.bytes,false);
    }

    Status create(const(wchar)* path, int width, int height, bool material,
                  const(char)[] vectorSource = null, int side = 128)
    {
        if (opened) return Status.busy;
        if (!path || vectorSource.length > maxInput || (material && vectorSource.length))
            return Status.invalid;
        if (!image.init(width,height,material,side)) return Status.invalid;
        if (!allocate()) return fail(Status.memory);
        if (vectorSource.length)
        {
            if (!source.allocate(vectorSource.length)) return fail(Status.memory);
            foreach (i,c; vectorSource) source.bytes[i] = c;
        }
        auto h = CreateFileW(path,GENERIC_READ | GENERIC_WRITE,FILE_SHARE_READ,null,
                             CREATE_NEW,FILE_ATTRIBUTE_NORMAL,null);
        if (h == INVALID_HANDLE_VALUE) return fail(Status.io);
        handle = h;
        Header file;
        file.width = width; file.height = height; file.side = side; file.flags = material;
        file.sourceSize = cast(uint)source.bytes.length;
        file.sourceSum = digest(source.bytes.ptr,file.sourceSize);
        file.sum = digest(&file,Header.sum.offsetof);
        if (!put(h,&file,Header.sizeof) || !put(h,source.bytes.ptr,file.sourceSize) || !FlushFileBuffers(h))
            return fail(Status.io);
        durable = Header.sizeof + file.sourceSize;
        return Status.ok;
    }

    // Open into a spare PaintFile. A short final frame exposes the last valid
    // state for inspection or salvage only. A complete invalid frame fails.
    Status open(const(wchar)* path, bool inspect = false)
    {
        if (opened) return Status.busy;
        if (!path) return Status.invalid;
        auto h = CreateFileW(path,GENERIC_READ | (inspect ? 0 : GENERIC_WRITE),
            FILE_SHARE_READ | (inspect ? FILE_SHARE_WRITE : 0),null,OPEN_EXISTING,
            FILE_ATTRIBUTE_NORMAL,null);
        if (h == INVALID_HANDLE_VALUE) return Status.io;
        handle = h; readonly = inspect;
        LARGE_INTEGER size;
        Header file;
        if (!GetFileSizeEx(h,&size) || size.QuadPart < Header.sizeof || size.QuadPart > maxJournal ||
            !take(h,&file,Header.sizeof)) return fail(Status.io);
        if (file.signature != magic || file.format != 1) return fail(Status.versionError);
        if (file.sum != digest(&file,Header.sum.offsetof) || file.flags > 1 ||
            file.sourceSize > maxInput || (file.flags && file.sourceSize) ||
            Header.sizeof+file.sourceSize > size.QuadPart) return fail(Status.corrupt);
        if (!allocate() || !image.init(file.width,file.height,file.flags == 1,file.side))
            return fail(Status.invalid);
        if (file.sourceSize && !source.allocate(file.sourceSize)) return fail(Status.memory);
        if (!take(h,source.bytes.ptr,file.sourceSize) || digest(source.bytes.ptr,file.sourceSize) != file.sourceSum)
            return fail(Status.corrupt);
        durable = Header.sizeof+file.sourceSize;
        const length = cast(ulong)size.QuadPart;
        while (durable < length)
        {
            Entry item;
            if (length-durable < legacyPrefix+4) { interrupted = true; break; }
            if (!take(h,&item,legacyPrefix)) return fail(Status.io);
            const extended = item.action==Action.extended;
            const stroke = extended || item.action==Action.stroke;
            const prefix = extended ? Entry.sum.offsetof : legacyPrefix;
            if (item.count > sampleLimit || item.revision != image.revision ||
                item.action < Action.stroke || item.action > Action.extended ||
                stroke != (item.count != 0)) return fail(Status.corrupt);
            const bytes = item.count * cast(uint)Sample.sizeof;
            const total = prefix + bytes + 2*uint.sizeof;
            if (length-durable < total) { interrupted = true; break; }
            if ((extended && !take(h,&item.recipe.dynamics,Dynamics.sizeof)) ||
                !take(h,&item.sum,uint.sizeof)) return fail(Status.io);
            uint end;
            if (!take(h,samples,bytes) || !take(h,&end,uint.sizeof)) return fail(Status.io);
            if (end != marker || digest(samples,bytes,digest(&item,prefix)) != item.sum ||
                (stroke && item.recipe.extended!=extended))
                return fail(Status.corrupt);
            const status = stroke ?
                image.apply(item.revision,item.recipe,samples[0..item.count]) :
                image.step(item.action == Action.undo);
            if (status != Status.ok) return fail(status);
            lastTag = item.tag;
            durable += total;
        }
        return Status.ok;
    }

    private Status persist(Action action, uint tag)
    {
        if (!writable) return Status.locked;
        Entry item;
        item.action = action;
        item.revision = image.revision;
        item.tag = tag;
        if (action == Action.stroke) { item.recipe = recipe; item.count = count; }
        if (action==Action.stroke && recipe.extended) item.action=Action.extended;
        const prefix = item.action==Action.extended ? Entry.sum.offsetof : legacyPrefix;
        const bytes = item.count * cast(uint)Sample.sizeof;
        const total = prefix+bytes+2*uint.sizeof;
        if (total + durable > maxJournal) return Status.capacity;
        item.sum = digest(samples,bytes,digest(&item,prefix));
        uint end = marker;
        if (!put(handle,&item,prefix) || !put(handle,&item.sum,uint.sizeof) || !put(handle,samples,bytes) ||
            !put(handle,&end,uint.sizeof) || !FlushFileBuffers(handle))
        {
            // Durability is uncertain. Refuse all further writes until reopened.
            readonly = true;
            return Status.io;
        }
        durable += total; lastTag = tag;
        return Status.ok;
    }

    Status begin(uint base, ref const Recipe brush)
    {
        if (!writable) return Status.locked;
        const status = image.begin(base,brush);
        if (status == Status.ok) { count = 0; recipe = brush; }
        return status;
    }
    Status append(Sample sample)
    {
        const status = image.append(sample);
        if (status == Status.ok) samples[count++] = sample;
        return status;
    }
    void cancel() { image.cancel(); count = 0; }
    Status commit(uint tag = 0)
    {
        auto result = image.seal();
        if (result != Status.ok) return result;
        result = persist(Action.stroke,tag);
        if (result == Status.ok) image.accept();
        else image.cancel();
        count = 0;
        return result;
    }
    Status stroke(uint base, ref const Recipe brush, const(Sample)[] input, uint tag = 0)
    {
        auto result = begin(base,brush);
        if (result != Status.ok) return result;
        foreach (p; input)
        {
            result = append(p);
            if (result != Status.ok) return result;
        }
        return commit(tag);
    }
    Status step(bool back, uint base, uint tag = 0)
    {
        if (!writable) return Status.locked;
        if (image.active) return Status.busy;
        if (base != image.revision) return Status.stale;
        if (!(back ? image.canUndo : image.canRedo)) return Status.empty;
        if (image.locked) return Status.locked;
        const result = persist(back ? Action.undo : Action.redo,tag);
        if (result != Status.ok) return result;
        return image.step(back);
    }
}
