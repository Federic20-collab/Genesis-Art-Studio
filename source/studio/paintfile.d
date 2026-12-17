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
private struct LayerChange { uint layer; Finish style; }
static assert(LayerChange.sizeof<=60 && Patch.sizeof<=60 && Material.sizeof<=60);
private bool fullBrush(uint code) { return code==Action.extended || code==Action.linked ||
    code==Action.project || code==Action.projectLinked; }

struct StrokeRef
{
    uint id, points;
    Recipe brush;
    Sample first;
}

private Status replay(ref Raster image,ref const Entry item,const(Sample)[] input)
{
    if (item.revision!=image.revision) return Status.corrupt;
    if (item.action==Action.stroke || fullBrush(item.action))
        return image.apply(item.revision,item.recipe,input,item.action==Action.linked || item.action==Action.projectLinked,
            item.action==Action.project || item.action==Action.projectLinked);
    if (item.action==Action.undo || item.action==Action.redo)
        return image.step(item.action==Action.undo);
    Status s;
    if (item.action==Action.finish)
    {
        const change=*cast(const(LayerChange)*)&item.recipe;
        s=image.stageStyle(item.revision,change.layer,change.style);
    }
    else if (item.action==Action.material)
        s=image.stageMaterial(item.revision,*cast(const(Material)*)&item.recipe);
    else if (item.action==Action.patch)
    {
        s=image.stagePatch(item.revision,*cast(const(Patch)*)&item.recipe);
        if (s==Status.ok) s=image.seal();
    }
    else return Status.corrupt;
    if (s==Status.ok) image.accept();
    return s;
}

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
    bool imported;
    private HANDLE handle;
    private bool readonly;
    bool interrupted;
    ulong durable;
    uint lastTag;
    private Recipe recipe;
    private Patch patch;
    private bool previewing,linked,project;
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
        readonly = interrupted = previewing = imported = false;
        durable = lastTag = count = 0;
    }
    private bool allocate()
    {
        samples = cast(Sample*)VirtualAlloc(null,sampleLimit*Sample.sizeof,
                                          MEM_RESERVE | MEM_COMMIT,PAGE_READWRITE);
        return samples !is null;
    }
    private Status fail(Status s) { close(); return s; }

    package bool snapshot(ref Block data,size_t prefix=0)
    {
        if (!opened || image.active || !durable || durable > maxJournal) return false;
        if (prefix>4096 || !data.allocate(durable+prefix)) return false;
        LARGE_INTEGER start, resume;
        if (!SetFilePointerEx(handle,start,&resume,FILE_CURRENT) ||
            !SetFilePointerEx(handle,start,null,FILE_BEGIN)) return false;
        const ok = take(handle,data.bytes.ptr+prefix,cast(uint)durable);
        if (!SetFilePointerEx(handle,resume,null,FILE_BEGIN)) { readonly = true; return false; }
        return ok;
    }
    bool saveCopy(const(wchar)* path)
    {
        import studio.platform.files : writeFile;
        Block data;
        scope(exit) data.free();
        return snapshot(data) && writeFile(path,data.bytes,false);
    }

    // Collect the current branch, retaining absolute journal offsets even
    // for strokes older than the in-memory undo budget. Redo branches that
    // have been replaced by new work cannot be chosen for revision.
    private Status timeline(ref Block data,ref Block offsets,out uint[] active)
    {
        if (!snapshot(data)) return Status.io;
        if (!image.revision) return Status.empty;
        if (!offsets.allocate(image.revision*uint.sizeof)) return Status.memory;
        auto stack=(cast(uint*)offsets.bytes.ptr)[0..image.revision];
        uint n,tail,revision;
        size_t pos=Header.sizeof+source.bytes.length;
        while (pos<durable)
        {
            if (durable-pos<legacyPrefix+8 || revision>=image.revision) return Status.corrupt;
            auto item=cast(const(Entry)*)(data.bytes.ptr+pos);
            if (item.revision!=revision++ || item.action<Action.stroke || item.action>Action.projectLinked ||
                item.count>sampleLimit) return Status.corrupt;
            const prefix=fullBrush(item.action) ? Entry.sum.offsetof : legacyPrefix;
            const bytes=Sample.sizeof*item.count;
            if (prefix+8+bytes>durable-pos) return Status.corrupt;
            auto sum=cast(const(uint)*)(data.bytes.ptr+pos+prefix);
            if (digest(sum+1,bytes,digest(item,prefix))!=*sum ||
                *cast(const(uint)*)(data.bytes.ptr+pos+prefix+4+bytes)!=marker) return Status.corrupt;
            if (item.action==Action.undo) { if (!n) return Status.corrupt; --n; }
            else if (item.action==Action.redo) { if (n>=tail) return Status.corrupt; ++n; }
            else { stack[n++]=cast(uint)pos; tail=n; }
            pos+=prefix+8+bytes;
        }
        if (revision!=image.revision) return Status.corrupt;
        active=stack[0..n];
        return Status.ok;
    }

    Status findStroke(uint plane,uint pivot,bool newer,out StrokeRef found)
    {
        Block data,offsets;
        scope(exit) { data.free(); offsets.free(); }
        uint[] active;
        const status=timeline(data,offsets,active);
        if (status!=Status.ok) return status;
        foreach (j;0..active.length)
        {
            const index=newer?j:active.length-1-j;
            auto item=cast(const(Entry)*)(data.bytes.ptr+active[index]);
            if ((item.action!=Action.stroke && !fullBrush(item.action)) ||
                item.recipe.plane!=plane || item.recipe.erase) continue;
            const id=item.revision+1;
            if (pivot && (newer?id<=pivot:id>=pivot)) continue;
            const prefix=fullBrush(item.action) ? Entry.sum.offsetof : legacyPrefix;
            found.id=id; found.points=item.count;
            (cast(ubyte*)&found.brush)[0..prefix-Entry.recipe.offsetof]=
                (cast(const(ubyte)*)&item.recipe)[0..prefix-Entry.recipe.offsetof];
            found.first=*cast(const(Sample)*)(data.bytes.ptr+active[index]+prefix+4);
            return Status.ok;
        }
        return Status.empty;
    }

    // Validate a complete replay in independent storage before writing a
    // sibling file. The original, including redo and undo state, stays open.
    Status revise(const(wchar)* path,uint base,uint plane,uint id,ref const Recipe replacement)
    {
        import studio.platform.files : writeFile;
        if (!writable || image.locked) return Status.locked;
        if (image.active) return Status.busy;
        if (base!=image.revision) return Status.stale;
        if (!id || !path || !validPlane(plane,image.material)) return Status.invalid;
        Block data,offsets;
        scope(exit) { data.free(); offsets.free(); }
        uint[] active;
        const status=timeline(data,offsets,active);
        if (status!=Status.ok) return status;
        bool revised;
        foreach (pos;active)
        {
            auto item=cast(Entry*)(data.bytes.ptr+pos);
            if (item.revision+1!=id) continue;
            if ((item.action!=Action.stroke && !fullBrush(item.action)) ||
                item.recipe.plane!=plane || item.recipe.erase) return Status.invalid;
            if (plane<colorCount) item.recipe.rgb=replacement.rgb;
            else item.recipe.value=replacement.value;
            item.recipe.opacity=replacement.opacity;
            item.recipe.size=replacement.size;
            const prefix=fullBrush(item.action) ? Entry.sum.offsetof : legacyPrefix;
            auto sum=cast(uint*)(data.bytes.ptr+pos+prefix);
            const updated=digest(sum+1,item.count*Sample.sizeof,digest(item,prefix));
            if (*sum==updated) return Status.empty;
            *sum=updated;
            revised=true;
            break;
        }
        if (!revised) return Status.stale;
        Raster verify;
        if (!verify.init(image.width,image.height,image.material,image.side)) return Status.memory;
        scope(exit) verify.dispose();
        if (imported && verify.initializePaint(source.bytes)!=Status.ok) return Status.memory;
        size_t pos=Header.sizeof+source.bytes.length;
        while (pos<durable)
        {
            Entry record;
            auto next=cast(const(Entry)*)(data.bytes.ptr+pos);
            const prefix=fullBrush(next.action) ? Entry.sum.offsetof : legacyPrefix;
            (cast(ubyte*)&record)[0..prefix]=(cast(const(ubyte)*)next)[0..prefix];
            auto stroke=cast(const(Sample)*)(data.bytes.ptr+pos+prefix+4);
            const code=replay(verify,record,stroke[0..record.count]);
            if (code!=Status.ok) return code;
            pos+=prefix+8+Sample.sizeof*record.count;
        }
        if (verify.revision!=base) return Status.corrupt;
        return writeFile(path,data.bytes,false)?Status.ok:Status.io;
    }

    Status create(const(wchar)* path, int width, int height, bool material,
                  const(char)[] vectorSource = null, int side = 128,bool pixels=false)
    {
        if (opened) return Status.busy;
        if (!path || (!pixels && vectorSource.length > maxInput) || (material && vectorSource.length) ||
            (pixels && (material || vectorSource.length!=cast(long)width*height*4)))
            return Status.invalid;
        if (!image.init(width,height,material,side)) return Status.invalid;
        if (pixels && image.initializePaint(vectorSource)!=Status.ok) return fail(Status.memory);
        imported=pixels;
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
        file.width = width; file.height = height; file.side = side; file.flags = pixels?2:material;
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
        return readJournal(h,inspect,0);
    }

    // The background reader owns an independent Windows handle. Limit its
    // replay to the exact durable prefix selected when the task started.
    Status inspectPrefix(HANDLE h,ulong length)
    {
        if (!h || h==INVALID_HANDLE_VALUE) return Status.invalid;
        if (opened || length<Header.sizeof || length>maxJournal) { CloseHandle(h);return Status.invalid; }
        return readJournal(h,true,length);
    }
    private Status readJournal(HANDLE h,bool inspect,ulong until)
    {
        handle = h; readonly = inspect;
        LARGE_INTEGER size;
        Header file;
        if (!GetFileSizeEx(h,&size) || size.QuadPart < Header.sizeof || size.QuadPart > maxJournal ||
            !take(h,&file,Header.sizeof)) return fail(Status.io);
        if (until)
        {
            if (until>size.QuadPart) return fail(Status.io);
            size.QuadPart=until;
        }
        if (file.signature != magic || file.format != 1) return fail(Status.versionError);
        imported=file.flags==2;
        if (file.sum != digest(&file,Header.sum.offsetof) || file.flags > 2 ||
            (!imported && file.sourceSize > maxInput) || (file.flags==1 && file.sourceSize) ||
            (imported && file.sourceSize!=cast(ulong)file.width*file.height*4) ||
            Header.sizeof+file.sourceSize > size.QuadPart) return fail(Status.corrupt);
        if (!allocate() || !image.init(file.width,file.height,file.flags == 1,file.side))
            return fail(Status.invalid);
        if (file.sourceSize && !source.allocate(file.sourceSize)) return fail(Status.memory);
        if (!take(h,source.bytes.ptr,file.sourceSize) || digest(source.bytes.ptr,file.sourceSize) != file.sourceSum)
            return fail(Status.corrupt);
        if (imported && image.initializePaint(source.bytes)!=Status.ok) return fail(Status.memory);
        durable = Header.sizeof+file.sourceSize;
        const length = cast(ulong)size.QuadPart;
        while (durable < length)
        {
            Entry item;
            if (length-durable < legacyPrefix+4) { interrupted = true; break; }
            if (!take(h,&item,legacyPrefix)) return fail(Status.io);
            const extended = fullBrush(item.action);
            const stroke = extended || item.action==Action.stroke;
            const prefix = extended ? Entry.sum.offsetof : legacyPrefix;
            if (item.count > sampleLimit || item.revision != image.revision ||
                item.action < Action.stroke || item.action>Action.projectLinked ||
                stroke != (item.count != 0)) return fail(Status.corrupt);
            const bytes = item.count * cast(uint)Sample.sizeof;
            const total = prefix + bytes + 2*uint.sizeof;
            if (length-durable < total) { interrupted = true; break; }
            if ((extended && !take(h,&item.recipe.dynamics,Dynamics.sizeof)) ||
                !take(h,&item.sum,uint.sizeof)) return fail(Status.io);
            uint end;
            if (!take(h,samples,bytes) || !take(h,&end,uint.sizeof)) return fail(Status.io);
            if (end != marker || digest(samples,bytes,digest(&item,prefix)) != item.sum ||
                (stroke && item.action<Action.linked && item.recipe.extended!=extended))
                return fail(Status.corrupt);
            const status=replay(image,item,samples[0..item.count]);
            if (status != Status.ok) return fail(status);
            lastTag = item.tag;
            durable += total;
        }
        return Status.ok;
    }

    private Status persist(Action action, uint tag, const(void)* payload=null, size_t length=0)
    {
        if (!writable) return Status.locked;
        Entry item;
        item.action = action;
        item.revision = image.revision;
        item.tag = tag;
        if (length)
        {
            if (!payload || length>60) return Status.invalid;
            (cast(ubyte*)&item.recipe)[0..length]=(cast(const(ubyte)*)payload)[0..length];
        }
        if (action == Action.stroke) { item.recipe = recipe; item.count = count; }
        if (action==Action.stroke && project) item.action=linked?Action.projectLinked:Action.project;
        else if (action==Action.stroke && linked) item.action=Action.linked;
        else if (action==Action.stroke && recipe.extended) item.action=Action.extended;
        const prefix = fullBrush(item.action) ? Entry.sum.offsetof : legacyPrefix;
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

    Status finish(uint base,uint layer,ref const Finish style,uint tag=0)
    {
        if (!writable) return Status.locked;
        const status=image.stageStyle(base,layer,style);
        if (status!=Status.ok) return status;
        auto change=LayerChange(layer,style);
        const saved=persist(Action.finish,tag,&change,change.sizeof);
        if (saved==Status.ok) image.accept(); else image.cancel();
        return saved;
    }
    Status configure(uint base,ref const Material m)
    {
        if (!writable) return Status.locked;
        const status=image.stageMaterial(base,m);
        if (status!=Status.ok) return status;
        const saved=persist(Action.material,0,&m,m.sizeof);
        if (saved==Status.ok) image.accept(); else image.cancel();
        return saved;
    }
    bool preview() const { return previewing; }
    Status stage(uint base,ref const Patch edit)
    {
        if (!writable) return Status.locked;
        const status=image.stagePatch(base,edit);
        if (status==Status.ok) { previewing=true; patch=edit; }
        return status;
    }
    Status begin(uint base, ref const Recipe brush,bool linkMaps=false,bool projected=false)
    {
        if (!writable) return Status.locked;
        const status = image.begin(base,brush,linkMaps,projected);
        if (status == Status.ok) { count = 0; recipe = brush; linked=linkMaps; project=projected; }
        return status;
    }
    Status append(Sample sample)
    {
        if (previewing) return Status.busy;
        const status = image.append(sample);
        if (status == Status.ok) samples[count++] = sample;
        return status;
    }
    void cancel() { image.cancel(); count = 0; previewing=false; }
    Status commit(uint tag = 0)
    {
        auto result = image.seal();
        const region=previewing;
        previewing=false;
        if (result != Status.ok) return result;
        result = region ? persist(Action.patch,tag,&patch,patch.sizeof) : persist(Action.stroke,tag);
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
