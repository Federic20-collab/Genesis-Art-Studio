// SPDX-License-Identifier: 0BSD
module studio.ground;

import studio.raster;
import studio.paintfile : PaintFile;
import studio.platform.files : FilePath,Block,pathLimit;
import core.sys.windows.windef;
import core.sys.windows.winbase;
import core.sys.windows.winnt;
import core.math : sqrt;

enum Terrain : uint { rock=groundBase, earth, grass, wear, slope, scatter, erosion, wetness }
enum wstring[8] groundNames=["Rock"w,"Earth"w,"Grass"w,"Wear"w,"Slope override"w,
                             "Scatter"w,"Erosion"w,"Wetness"w];

struct Vertex
{
    ushort elevation,slope;
    ushort[4] weights;
    ushort scatter,erosion,wetness;

    // Cumulative rounding preserves the exact integer sum even at low weights.
    void normalize(uint[4] raw)
    {
        uint total;
        foreach (v;raw) total+=v;
        if (total<65535)
        {
            raw[1]+=65535-total;
            total=65535;
        }
        uint sum,last;
        foreach (i,v;raw)
        {
            sum+=v;
            const q=cast(uint)((sum*65535UL+total/2)/total);
            weights[i]=cast(ushort)(q-last);
            last=q;
        }
    }
    bool valid() const { return weights[0]+weights[1]+weights[2]+weights[3]==65535; }
}
static assert(Vertex.sizeof==18);

Vertex ground(ref const Raster r,int x,int y,bool original=false)
{
    Vertex p;
    p.elevation=r.scalar(Plane.height,x,y,original);
    p.slope=r.scalar(Terrain.slope,x,y,original);
    if (!p.slope)
    {
        const n=r.normal(x,y,original,false);
        p.slope=cast(ushort)(sqrt(n.x*n.x+n.y*n.y)*65535+.5);
    }
    else p.slope=cast(ushort)((p.slope-1)*65535u/65534u);
    uint[4] raw;
    foreach (i;0..4) raw[i]=r.scalar(groundBase+i,x,y,original);
    p.normalize(raw);
    p.scatter=r.scalar(Terrain.scatter,x,y,original);
    p.erosion=r.scalar(Terrain.erosion,x,y,original);
    p.wetness=r.scalar(Terrain.wetness,x,y,original);
    return p;
}

// A deterministic diagnostic palette in linear light. Data planes remain
// independent, and the diagnostic colors never enter the stored weights.
Pixel overview(ref const Raster r,int x,int y,bool original=false)
{
    const p=ground(r,x,y,original);
    enum uint[4] colors=[0x88939c,0x896341,0x568b50,0xe2b27a];
    uint red,green,blue;
    foreach (i,w;p.weights)
    {
        const c=r.transfer.ink(colors[i]);
        red+=mul(c.r,w); green+=mul(c.g,w); blue+=mul(c.b,w);
    }
    const shade=(1-.48*p.wetness/65535.0)*(1-.4*p.slope/65535.0);
    uint seed=cast(uint)x*0x7487a237u^cast(uint)y*0x2687127bu;
    seed=(seed^(seed>>16))*0x7feb352du;
    const grit=(seed>>16)*4<p.scatter ? .73:1;
    const k=shade*grit*(1-.35*p.erosion/65535.0);
    return Pixel(cast(ushort)(red*k),cast(ushort)(green*k),cast(ushort)(blue*k),65535);
}

private int coordinate(int p,int size,bool wrap)
{
    return wrap?periodic(p,size):p<0?0:p>=size?size-1:p;
}

// Each tile owns its border vertices. Evaluate the same global footprint
// on both sides, including the samples outside either tile at reduced scale.
Vertex vertexAt(ref const Raster r,int x,int y,uint level)
{
    const step=1<<level;
    uint height,slope,scatter,erosion,wet;
    uint[4] weights;
    foreach(j;0..step) foreach(i;0..step)
    {
        const p=ground(r,coordinate(x+i-step/2,r.width,r.surface.wraps),
                            coordinate(y+j-step/2,r.height,r.surface.wraps));
        height+=p.elevation; slope+=p.slope; scatter+=p.scatter; erosion+=p.erosion; wet+=p.wetness;
        foreach(k;0..4) weights[k]+=p.weights[k];
    }
    Vertex outVertex;
    const area=step*step;
    outVertex.elevation=cast(ushort)((height+area/2)/area);
    outVertex.slope=cast(ushort)((slope+area/2)/area);
    outVertex.scatter=cast(ushort)((scatter+area/2)/area);
    outVertex.erosion=cast(ushort)((erosion+area/2)/area);
    outVertex.wetness=cast(ushort)((wet+area/2)/area);
    outVertex.normalize(weights);
    return outVertex;
}

private uint checksum(const(void)* p,size_t length,uint h=2166136261)
{
    auto bytes=cast(const(ubyte)*)p;
    foreach (i;0..length) h=(h^bytes[i])*16777619u;
    return h;
}
private enum signature=0x3153454c49545347UL; // GSTILES1
enum levels=3;
struct Grid
{
    ulong magic=signature;
    uint width,height,widthMm,reliefUm,zeroLevel,wrap,revision,sum;
    bool valid() const
    {
        return magic==signature && width>=8 && width<=maxSide && height>=8 && height<=maxSide &&
            !(width%8) && !(height%8) && widthMm>0 && widthMm<=10000000 && reliefUm<=100000000 &&
            zeroLevel<=65535 && wrap<=1 && sum==checksum(&this,Grid.sum.offsetof);
    }
    uint columns(uint level) const { return (width>>(level+1))+1; }
    uint rows(uint level) const { return (height>>(level+1))+1; }
    uint rowBytes(uint level) const { return cast(uint)(columns(level)*Vertex.sizeof+4); }
    ulong offset(uint level,uint tile,uint row) const
    {
        ulong pos=Grid.sizeof;
        foreach (i;0..level) pos+=4UL*rows(i)*rowBytes(i);
        return pos+(tile*rows(level)+row)*cast(ulong)rowBytes(level);
    }
    ulong size() const {return offset(levels-1,4,0);}
}
static assert(Grid.sizeof==40 && Grid.sum.offsetof==36);

private Grid describe(ref const Raster r)
{
    Grid g;
    g.width=r.width;g.height=r.height;g.widthMm=r.surface.widthMm;
    g.reliefUm=r.surface.reliefUm;g.zeroLevel=r.surface.zeroLevel;
    g.wrap=r.surface.wraps;g.revision=r.revision;
    g.sum=checksum(&g,Grid.sum.offsetof);
    return g;
}
private uint rowSum(ref const Grid g,uint level,uint tile,uint row,const(Vertex)* p)
{
    uint[3] coords=[level,tile,row];
    return checksum(p,g.columns(level)*Vertex.sizeof,checksum(coords.ptr,coords.sizeof,g.sum));
}
private Vertex at(ref const Raster r,uint level,uint tile,uint x,uint y)
{
    const u=(tile&1)*(r.width/2)+(x<<level),v=(tile>>1)*(r.height/2)+(y<<level);
    return vertexAt(r,u,v,level);
}
private bool put(HANDLE h,const(void)* data,uint length)
{
    DWORD n;
    return WriteFile(h,data,length,&n,null) && n==length;
}
private bool take(HANDLE h,void* data,uint length)
{
    DWORD n;
    return ReadFile(h,data,length,&n,null) && n==length;
}
struct TileStream
{
    @disable this(this);
    Grid grid;
    private HANDLE handle;
    private Block scratch;
    void close()
    {
        if (handle) CloseHandle(handle);
        handle=null; scratch.free();
    }
    bool open(const(wchar)* path)
    {
        if (!path || handle) return false;
        auto h=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ,null,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,null);
        if(h==INVALID_HANDLE_VALUE) return false;
        handle=h;
        LARGE_INTEGER size;
        if (!GetFileSizeEx(h,&size) || !take(h,&grid,Grid.sizeof) || !grid.valid ||
            size.QuadPart!=grid.size || !scratch.allocate(grid.rowBytes(0))) {close();return false;}
        return true;
    }
    // A row borrow lasts until the next read. Check the coordinates
    // and samples against a checksum before handing the data to the caller.
    const(Vertex)[] read(uint level,uint tile,uint row) return
    {
        if (!handle || level>=levels || tile>=4 || row>=grid.rows(level)) return null;
        LARGE_INTEGER pos;pos.QuadPart=grid.offset(level,tile,row);
        auto p=cast(Vertex*)scratch.bytes.ptr;
        if (!SetFilePointerEx(handle,pos,null,FILE_BEGIN) || !take(handle,p,grid.rowBytes(level))) return null;
        const n=grid.columns(level);
        if (rowSum(grid,level,tile,row,p)!=*cast(uint*)(p+n)) return null;
        foreach(i;0..n) if (!p[i].valid) return null;
        return p[0..n];
    }
}
bool matchesTerrain(ref const Raster r,const(wchar)* path)
{
    if (!r.material || r.active) return false;
    TileStream stream;
    scope(exit) stream.close();
    if (!stream.open(path) || stream.grid!=describe(r)) return false;
    foreach_reverse(level;0u..levels) foreach_reverse(tile;0u..4u)
        foreach(y;0u..stream.grid.rows(level))
        {
            auto row=stream.read(level,tile,y);
            if (!row.length) return false;
            foreach(x;0u..stream.grid.columns(level))
                if (row[x]!=at(r,level,tile,x,y)) return false;
        }
    return true;
}

bool exportTerrain(ref const Raster r,const(wchar)* path)
{
    if (!path || r.active || !r.material || GetFileAttributesW(path)!=uint.max) return false;
    auto g=describe(r);
    if (!g.valid) return false;
    FilePath temp=0;
    size_t i;
    for (;path[i];++i)
    {
        if (i>=pathLimit-12) return false;
        temp[i]=path[i];
    }
    foreach(c;".writing"w) temp[i++]=c;
    Block scratch;
    if (!scratch.allocate(g.rowBytes(0))) return false;
    scope(exit) scratch.free();
    auto h=CreateFileW(temp.ptr,GENERIC_WRITE,0,null,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,null);
    if (h==INVALID_HANDLE_VALUE) return false;
    bool moved;
    scope(exit) { if(h) CloseHandle(h); if(!moved) DeleteFileW(temp.ptr); }
    if (!put(h,&g,Grid.sizeof)) return false;
    auto p=cast(Vertex*)scratch.bytes.ptr;
    foreach(level;0u..levels) foreach(tile;0u..4u)
        foreach(y;0u..g.rows(level))
        {
            const n=g.columns(level);
            foreach(x;0u..n) p[x]=at(r,level,tile,x,y);
            *cast(uint*)(p+n)=rowSum(g,level,tile,y,p);
            if (!put(h,p,g.rowBytes(level))) return false;
        }
    if (!FlushFileBuffers(h)) return false;
    const closed=CloseHandle(h);
    h=null;
    if (!closed) return false;
    if (!matchesTerrain(r,temp.ptr)) return false;
    moved=MoveFileExW(temp.ptr,path,MOVEFILE_WRITE_THROUGH)!=0;
    return moved;
}

// Keep this object at a fixed address until finish returns. The worker
// never uses the GUI document, any shared drawing state or its file offset.
struct TerrainTask
{
    @disable this(this);
    private HANDLE thread,reader;
    private FilePath target=0;
    private ulong length;
    uint revision;
    bool output;
    bool busy() const { return thread !is null; }
    bool start(ref const PaintFile file,const(wchar)* name,const(wchar)* destination,bool save)
    {
        if (busy || !name || !destination || !file.opened || !file.image.material ||
            file.image.active || (save && GetFileAttributesW(destination)!=uint.max)) return false;
        size_t i;
        while (i<pathLimit && destination[i]) {target[i]=destination[i];++i;}
        if (!i || i>=pathLimit) return false;
        target[i]=0; output=save; length=file.durable; revision=file.image.revision;
        reader=CreateFileW(name,GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_WRITE,null,
            OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,null);
        if (reader==INVALID_HANDLE_VALUE) return false;
        thread=CreateThread(null,0,&run,&this,0,null);
        if (!thread) { CloseHandle(reader);return false; }
        return true;
    }
    private static extern(Windows) DWORD run(void* context)
    {
        auto task=cast(TerrainTask*)context;
        PaintFile file;
        scope(exit) file.close();
        if (file.inspectPrefix(task.reader,task.length)!=Status.ok ||
            file.interrupted || file.image.revision!=task.revision) return 1;
        const ok=task.output?exportTerrain(file.image,task.target.ptr):matchesTerrain(file.image,task.target.ptr);
        return ok?0:2;
    }
    bool finish(out bool success,bool wait=false)
    {
        if (!thread || WaitForSingleObject(thread,wait?INFINITE:0)!=WAIT_OBJECT_0) return false;
        DWORD code;
        success=GetExitCodeThread(thread,&code) && !code;
        CloseHandle(thread); thread=reader=null;
        return true;
    }
}
