// SPDX-License-Identifier: 0BSD
module studio.raster;
public import studio.finish;
public import studio.surface;
import studio.atlas : Camera,FaceView;

import core.sys.windows.winbase : VirtualAlloc, VirtualFree, GetProcessHeap, HeapAlloc, HeapFree;
import core.sys.windows.winnt : MEM_COMMIT, MEM_RESERVE, MEM_RELEASE, PAGE_READWRITE;

// Coordinates are document pixels. The origin is at the top left and pixel
// centers are half-integers. Right and bottom selection edges are exclusive.
enum maskBase = 24;
enum colorCount = 16;
enum groundBase = maskBase+colorCount;
enum planeCount = groundBase+8;
bool isMask(uint plane) { return plane>=maskBase && plane<groundBase; }
uint owner(uint plane) { return isMask(plane) ? plane-maskBase : plane; }
uint layerBit(uint plane) { return 1u<<(plane>=groundBase?plane-groundBase+maskBase:owner(plane)); }
bool validPlane(uint plane,bool maps)
{
    return plane<planeCount && (maps || plane<colorCount || isMask(plane));
}
enum sampleLimit = 65536;
enum maxSide = 8192;
enum maxRasterBytes = 1536UL << 20;
enum historyBytes = 128UL << 20;
enum Plane : uint { paint = 0, height = colorCount, roughness, metallic, occlusion,
                    opacity, emission, normalX, normalY }
enum Tip : uint { solid, soft, grain, liner, bristle, air, smudge, wet, rake, pencil }
bool projectionTip(uint tip)
{
    return tip==Tip.solid || tip==Tip.soft || tip==Tip.liner || tip==Tip.air;
}
enum Status { ok, invalid, busy, stale, locked, memory, empty, capacity, io, corrupt, versionError }
enum Action : uint { stroke = 1, undo, redo, extended, finish, patch, material, linked, project, projectLinked }

struct Area
{
    int left, top, right, bottom;
    bool valid(int w, int h) const
    {
        return left >= 0 && top >= 0 && right <= w && bottom <= h &&
               left < right && top < bottom;
    }
    bool contains(int x, int y) const
    {
        return x >= left && y >= top && x < right && y < bottom;
    }
}

struct Sample
{
    float x = 0, y = 0, pressure = 1;
    uint milliseconds;
}

enum RegionOp : uint { fill, clear, move, flipX, flipY, clockwise, counterClockwise, silhouette }
struct Patch
{
    uint plane;
    RegionOp op;
    Area area;
    int dx,dy;
    uint rgb, value=65535, feather, opacity=65535;
    Area destination() const
    {
        int w=area.right-area.left, h=area.bottom-area.top;
        if (op==RegionOp.clockwise || op==RegionOp.counterClockwise)
        {
            const temp=w; w=h; h=temp;
        }
        const x=area.left+dx,y=area.top+dy;
        return Area(x,y,x+w,y+h);
    }
    bool transform() const { return op>=RegionOp.move && op<=RegionOp.counterClockwise; }
    bool valid(int w,int h,bool maps) const
    {
        if (!validPlane(plane,maps) || op>RegionOp.max || !area.valid(w,h) ||
            dx < -w || dy < -h || dx>w || dy>h || rgb>0xffffff || value>65535 ||
            feather>4096 || opacity>65535 || !opacity) return false;
        if (op==RegionOp.silhouette && !isMask(plane)) return false;
        if (transform) return !feather && opacity==65535 && destination.valid(w,h) &&
            (op!=RegionOp.move || dx || dy);
        return !dx && !dy;
    }
}

// Only extended records carry these settings. The original 60-byte
// brush prefix stays readable without interpreting historical dabs anew.
struct Dynamics
{
    float pickup = .35f, scatter = 0, smooth = 0;
    uint angle, visible, teeth = 0xabad;
    bool valid() const
    {
        return pickup>=0 && pickup<=1 && scatter>=0 && scatter<=1 &&
               smooth>=0 && smooth<=.95f && angle<8 && visible<=65535 &&
               teeth>0 && teeth<=65535;
    }
}
struct Recipe
{
    uint plane, rgb = 0xFF8844, value = 65535;
    Tip tip;
    float size = 28, hardness = 0.88f, opacity = 1, flow = 1, spacing = 0.15f;
    uint erase, seed = 115;
    Area clip;
    Dynamics dynamics;

    bool extended() const { return tip>Tip.bristle || dynamics!=Dynamics.init; }

    bool valid(int width, int height, bool material) const
    {
        return validPlane(plane,material) &&
            rgb <= 0xffffff && value <= 65535 && erase <= 1 &&
            cast(uint)tip <= Tip.max && size >= 0.5f && size <= 1024 &&
            hardness >= 0 && hardness <= 1 && opacity > 0 && opacity <= 1 &&
            flow > 0 && flow <= 1 && spacing >= 0.025f && spacing <= 1 &&
            dynamics.valid && ((tip!=Tip.smudge && tip!=Tip.wet) || plane<colorCount || erase) &&
            clip.valid(width,height);
    }
}
static assert(Sample.sizeof == 16 && Recipe.dynamics.offsetof == 60 && Dynamics.sizeof==24);

struct Transfer
{
    ushort[256] linear;
    ubyte[65536] srgb;
    void init()
    {
        // For the sRGB nonlinear segment, x^2.4 = x^2 * fifthRoot(x^2).
        foreach (i; 0 .. 256)
        {
            double c = i / 255.0;
            if (c <= 0.04045) c /= 12.92;
            else
            {
                double x = (c + 0.055) / 1.055;
                x *= x;
                double lo = 0, hi = 1;
                foreach (_; 0 .. 28)
                {
                    const m = (lo + hi) * 0.5;
                    if (m*m*m*m*m < x) lo = m;
                    else hi = m;
                }
                c = x * hi;
            }
            linear[i] = cast(ushort)(c * 65535 + 0.5);
        }
        uint k;
        foreach (i; 0 .. 65536)
        {
            if (k < 255 && 2*i >= linear[k] + linear[k+1]) ++k;
            srgb[i] = cast(ubyte)k;
        }
    }

    Pixel ink(uint rgb) const
    {
        return Pixel(linear[(rgb >> 16)&255],linear[(rgb >> 8)&255],linear[rgb&255],65535);
    }
    uint display(Pixel p) const
    {
        if (!p.a) return 0;
        return ((p.a / 257u) << 24) | (srgb[straight(p.r,p.a)] << 16) |
            (srgb[straight(p.g,p.a)] << 8) | srgb[straight(p.b,p.a)];
    }
}


private void* reserve(size_t bytes)
{
    return VirtualAlloc(null,bytes,MEM_RESERVE | MEM_COMMIT,PAGE_READWRITE);
}
private void release(void* ptr) { if (ptr) VirtualFree(ptr,0,MEM_RELEASE); }
private int min(int a, int b) { return a < b ? a : b; }
private int max(int a, int b) { return a > b ? a : b; }

private struct Tile
{
    ushort* pixels;
    ushort* original;
    ushort* coverage;
    Tile* next;
    Area dirty;
    bool fresh;
}
private struct Delta
{
    Tile* tile;
    Delta* next;
    Area bounds;
}
private struct Change
{
    Delta* first;
    Change* older;
    size_t bytes;
    Area bounds;
    uint plane;
}

private void freeStack(ref Change* stack, ref size_t used)
{
    auto heap = GetProcessHeap();
    while (stack)
    {
        auto c = stack;
        stack = c.older;
        used -= c.bytes;
        while (c.first)
        {
            auto d = c.first;
            c.first = d.next;
            HeapFree(heap,0,d);
        }
        HeapFree(heap,0,c);
    }
}

struct Raster
{
    @disable this(this);
    int width, height, side, columns, rows;
    bool material;
    Material surface;
    private bool linked;
    private Camera camera;
    private bool project;
    uint locked, revision;
    ulong occupied;
    private Finish[colorCount] finishes;
    private uint special;
    Finish style(uint layer) const { return layer<colorCount ? finishes[layer] : Finish.init; }
    size_t allocated, staging, cached, peak, copied;
    Area damage;
    // Keep display coordinates separate from journal and texture damage.
    // Two distant islands can share a single short mark in the camera.
    Area projectedDamage;
    private double screenGuard=0;
    Transfer transfer;
    private Tile* slots, touched;
    private Change* past, future, pending;
    private Recipe recipe;
    private Pixel source, pigment;
    private Sample previous, raw;
    private bool loaded;
    private uint count, seed, dabs;
    private double distanceLeft;
    private bool writing;
    private ulong work;

    bool init(int w, int h, bool maps, int tileSide = 128)
    {
        if (slots || w < 1 || h < 1 || w > maxSide || h > maxSide ||
            (tileSide != 128 && tileSide != 256)) return false;
        width = w; height = h; side = tileSide; material = maps;
        columns = (w+side-1)/side; rows = (h+side-1)/side;
        slots = cast(Tile*)reserve(columns*rows*planeCount*Tile.sizeof);
        if (!slots) return false;
        transfer.init();
        return true;
    }

    void dispose()
    {
        cancel();
        freeStack(past,cached);
        freeStack(future,cached);
        if (slots)
        {
            foreach (i; 0 .. columns*rows*planeCount) release(slots[i].pixels);
            release(slots);
        }
        slots = null;
        revision = locked = special = 0;
        occupied = 0;
        surface=Material.init;
        linked=false;
        foreach (ref f; finishes) f=Finish.init;
        allocated = staging = peak = copied = 0;
        width = height = 0;
    }

    Area page() const { return Area(0,0,width,height); }
    bool active() const { return writing; }
    bool canUndo() const { return past !is null; }
    bool canRedo() const { return future !is null; }
    bool has(uint plane) const { return plane < planeCount && (occupied & (1UL << plane)) != 0; }
    private int index(uint plane, int x, int y) const
    {
        return (cast(int)plane*rows+y/side)*columns+x/side;
    }
    private int address(int x, int y) const { return (y%side)*side+x%side; }
    private uint tilePlane(const(Tile)* t) const { return cast(uint)((t-slots)/(columns*rows)); }
    private int neighbor(int i,int extent) const
    {
        return surface.wraps ? periodic(i,extent) : i<0?0:i>=extent?extent-1:i;
    }
    Direction normal(int x,int y,bool original=false,bool includeOverrides=true) const
    {
        const dx=scalar(Plane.height,neighbor(x+1,width),y,original)-
                 scalar(Plane.height,neighbor(x-1,width),y,original);
        const dy=scalar(Plane.height,x,neighbor(y+1,height),original)-
                 scalar(Plane.height,x,neighbor(y-1,height),original);
        const scale=surface.slope(width);
        if (!includeOverrides) return Direction.fromSlopes(dx*scale,dy*scale);
        return Direction.fromSlopes(dx*scale,dy*scale,scalar(Plane.normalX,x,y,original),
                                   scalar(Plane.normalY,x,y,original));
    }
    // Code zero means "use the derived normal". Interpolating directly
    // from code zero would bend a soft positive dab in the wrong direction.
    private ushort mapMix(uint plane,int x,int y,uint before,uint target,uint amount) const
    {
        if ((plane==Plane.normalX || plane==Plane.normalY) && (!before || !target))
        {
            if (!amount || before==target) return cast(ushort)before;
            if (amount==65535) return cast(ushort)target;
            const n=normal(x,y,true,false);
            const value=cast(uint)(32768.5+(plane==Plane.normalX?n.x:n.y)*32767);
            if (!before) before=value;
            if (!target) target=value;
        }
        return mix(before,target,amount);
    }
    Status initializePaint(const(char)[] bytes)
    {
        if (!slots || occupied || material || writing || revision || bytes.length!=width*height*4)
            return Status.invalid;
        const colors=cast(const(uint)*)bytes.ptr;
        foreach (y;0..height) foreach (x;0..width)
        {
            const argb=colors[y*width+x];
            if (!(argb>>24)) continue;
            auto tile=slots+index(0,x,y);
            if (!tile.pixels)
            {
                const length=side*side*Pixel.sizeof;
                tile.pixels=cast(ushort*)reserve(length);
                if (!tile.pixels) return Status.memory;
                allocated+=length;
            }
            (cast(Pixel*)tile.pixels)[address(x,y)]=attenuate(transfer.ink(argb),(argb>>24)*257u);
            occupied|=1;
        }
        peak=allocated;
        return Status.ok;
    }
    Pixel pixel(uint layer, int x, int y, bool original = false) const
    {
        if (layer >= colorCount || !page.contains(x,y)) return Pixel.init;
        const tile = &slots[index(layer,x,y)];
        const p = original && tile.original ? tile.original : tile.pixels;
        return p ? (cast(const(Pixel)*)p)[address(x,y)] : Pixel.init;
    }
    ushort scalar(uint plane, int x, int y, bool original = false) const
    {
        if (plane < colorCount || plane >= planeCount || !page.contains(x,y)) return 0;
        const tile = &slots[index(plane,x,y)];
        const p = original && tile.original ? tile.original : tile.pixels;
        return p ? p[address(x,y)] : 0;
    }
    // Raw mask values measure how much paint to hide. A new plane is
    // transparent black in storage and leaves the whole layer visible.
    uint reveal(uint layer,int x,int y,bool original=false) const
    {
        if (layer>=colorCount || !finishes[layer].has(Effect.mask)) return 65535;
        const q=scalar(layer+maskBase,x,y,original);
        return finishes[layer].has(Effect.invert)?q:65535u-q;
    }
    Pixel isolated(uint layer,int x,int y,bool original=false) const
    {
        if (layer>=colorCount) return Pixel.init;
        const f=finishes[layer];
        if (f.has(Effect.adjustment)) return Pixel.init;
        auto p=pixel(layer,x,y,original);
        if (!p.a || !(special & (1u<<layer))) return p;
        return attenuate(grade(p,f),(reveal(layer,x,y,original)*f.opacity+50)/100);
    }
    Pixel composite(int x, int y, uint hidden = 0, bool original = false) const
    {
        Pixel result;
        uint mask=cast(uint)occupied & 65535u;
        if (!special)
        {
            mask&=~hidden;
            for (uint layer=0; mask; mask>>=1,++layer)
                if (mask & 1) result=over(pixel(layer,x,y,original),result);
            return result;
        }
        Pixel group;
        Mode mode;
        mask|=special;
        for (uint i=0; mask; mask>>=1,++i)
        {
            const f=finishes[i];
            const shown=!(hidden&(1u<<i)) && (mask&1);
            if (f.has(Effect.clipped))
            {
                if (shown && group.a) group=compositePair(isolated(i,x,y,original),group,f.mode,true);
                continue;
            }
            if (group.a) result=compositePair(group,result,mode);
            group=Pixel.init;
            if (!shown) continue;
            if (f.has(Effect.adjustment))
                result=grade(result,f,(reveal(i,x,y,original)*f.opacity+50)/100);
            else { group=isolated(i,x,y,original); mode=f.mode; }
        }
        return group.a ? compositePair(group,result,mode) : result;
    }

    Status begin(uint base, ref const Recipe brush,bool linkMaps=false,bool projected=false)
    {
        if (!slots || !brush.valid(width,height,material)) return Status.invalid;
        if (writing) return Status.busy;
        if (base != revision) return Status.stale;
        if (locked & layerBit(brush.plane)) return Status.locked;
        if (linkMaps && (!material || brush.plane!=0 || !surface.links)) return Status.invalid;
        if (linkMaps && (locked & (surface.links<<colorCount))) return Status.locked;
        if (projected && (!material || brush.plane>=groundBase || brush.dynamics.visible ||
            !projectionTip(brush.tip) ||
            !camera.setup(width,height,brush.dynamics.angle))) return Status.invalid;
        project=projected;
        if (project)
        {
            projectedDamage=Area(width,height,0,0);
            screenGuard=2;
            foreach(ref side;camera.sides)
            {
                // A changed texel affects its footprint and up to one more
                // texel in either direction through the height derivative.
                const guard=2+2*camera.size/min(side.cell.w,side.cell.h);
                if (guard>screenGuard) screenGuard=guard;
            }
        }
        linked=linkMaps;
        if (brush.plane<colorCount && (finishes[brush.plane].has(Effect.adjustment) ||
            (brush.erase && finishes[brush.plane].has(Effect.keepAlpha)))) return Status.locked;
        recipe = brush;
        source = brush.erase ? Pixel.init : transfer.ink(brush.rgb);
        loaded = brush.tip != Tip.smudge;
        pigment = source;
        count = dabs = 0; seed = brush.seed; distanceLeft = 0; work = 0;
        damage = Area(width,height,0,0);
        writing = true;
        return Status.ok;
    }

    private bool prepare(Tile* tile)
    {
        if (tile.coverage) return true;
        const plane=tilePlane(tile);
        const bytes = side*side*(plane < colorCount ? Pixel.sizeof : ushort.sizeof);
        const area = side*side*ushort.sizeof;
        const cost = bytes+area+(tile.pixels ? 0 : bytes);
        if (allocated+staging+cost > maxRasterBytes) return false;
        auto block = cast(ushort*)reserve(bytes+area);
        if (!block) return false;
        tile.fresh = !tile.pixels;
        if (tile.fresh)
        {
            tile.pixels = cast(ushort*)reserve(bytes);
            if (!tile.pixels) { release(block); return false; }
            allocated += bytes;
        }
        else
        {
            foreach (i; 0 .. bytes/2) block[i] = tile.pixels[i];
            copied += bytes;
        }
        staging += bytes + area;
        if (peak < allocated+staging) peak = allocated+staging;
        tile.original = block;
        tile.coverage = block + bytes/2;
        tile.dirty = Area(side,side,0,0);
        tile.next = touched; touched = tile;
        occupied |= 1UL << plane;
        return true;
    }

    private uint random()
    {
        seed = 1664525u*seed + 1013904223u;
        return seed >> 16;
    }

    private void pickup(double x,double y,double radius)
    {
        uint red,green,blue,alpha;
        const step = radius*.36;
        // Use the pre-stroke pixels, including across dirty tile boundaries.
        // Never consult a pixel outside the granted rectangle.
        for (int j=-1;j<=1;++j) for (int i=-1;i<=1;++i)
        {
            const u=x+i*step, v=y+j*step;
            if (!surface.wraps && (u<0 || v<0)) continue;
            const px=surface.wraps?periodic(cast(int)u-(u<cast(int)u),width):cast(int)u;
            const py=surface.wraps?periodic(cast(int)v-(v<cast(int)v),height):cast(int)v;
            if (!recipe.clip.contains(px,py)) continue;
            if (!reveal(recipe.plane,px,py,true)) continue;
            const c=recipe.dynamics.visible ?
                composite(px,py,~recipe.dynamics.visible,true) : isolated(recipe.plane,px,py,true);
            red+=c.r; green+=c.g; blue+=c.b; alpha+=c.a;
        }
        if (!alpha) return;
        const t = loaded ? cast(uint)(recipe.dynamics.pickup*65535+.5) : 65535u;
        const r=cast(uint)((red*65535UL+alpha/2)/alpha);
        const g=cast(uint)((green*65535UL+alpha/2)/alpha);
        const b=cast(uint)((blue*65535UL+alpha/2)/alpha);
        source=Pixel(mix(source.r,r,t),mix(source.g,g,t),mix(source.b,b,t),65535);
        if (recipe.tip==Tip.wet)
        {
            const fresh = cast(uint)(.12*(65535-t));
            source=Pixel(mix(source.r,pigment.r,fresh),mix(source.g,pigment.g,fresh),
                         mix(source.b,pigment.b,fresh),65535);
        }
        loaded=true;
    }

    private Status dab(double cx, double cy, double pressure)
    {
        if (++dabs > 1_000_000) return Status.capacity;
        if (pressure <= 0) return Status.ok;
        const radius = 0.5 * recipe.size * (0.12 + 0.88*pressure) *
            (recipe.tip == Tip.liner ? 0.32 : 1);
        const r = radius < 0.72 ? 0.72 : radius;
        if (recipe.dynamics.scatter>0)
        {
            cx+=(random()/32767.5-1)*r*recipe.dynamics.scatter;
            cy+=(random()/32767.5-1)*r*recipe.dynamics.scatter;
        }
        if (project)
        {
            const extent=r+screenGuard;
            projectedDamage.left=max(0,min(projectedDamage.left,cast(int)(cx-extent)));
            projectedDamage.top=max(0,min(projectedDamage.top,cast(int)(cy-extent)));
            projectedDamage.right=min(width,max(projectedDamage.right,cast(int)(cx+extent)+1));
            projectedDamage.bottom=min(height,max(projectedDamage.bottom,cast(int)(cy+extent)+1));
            foreach(ref side;camera.sides)
            {
                if (!side.visible) continue;
                const bounds=side.bounds(cx,cy,r);
                if (!bounds.valid) continue;
                const x0=max(recipe.clip.left,bounds.left),y0=max(recipe.clip.top,bounds.top);
                const x1=min(recipe.clip.right,bounds.right),y1=min(recipe.clip.bottom,bounds.bottom);
                const status=deposit(cx,cy,r,pressure,x0,y0,x1,y1,false,&side);
                if (status!=Status.ok) return status;
            }
            return Status.ok;
        }
        const wrap=surface.wraps;
        const x0 = wrap?cast(int)(cx-r-1):max(recipe.clip.left,cast(int)(cx-r-1));
        const y0 = wrap?cast(int)(cy-r-1):max(recipe.clip.top,cast(int)(cy-r-1));
        const x1 = wrap?cast(int)(cx+r+1):min(recipe.clip.right,cast(int)(cx+r+1));
        const y1 = wrap?cast(int)(cy+r+1):min(recipe.clip.bottom,cast(int)(cy+r+1));
        return deposit(cx,cy,r,pressure,x0,y0,x1,y1,wrap,null);
    }

    private Status deposit(double cx,double cy,double r,double pressure,int x0,int y0,int x1,int y1,
                           bool wrap,const(FaceView)* face)
    {
        const rr=r*r;
        if (x1 <= x0 || y1 <= y0) return Status.ok;
        work += (x1-x0)*(y1-y0);
        if (work > 300_000_000UL) return Status.capacity;
        const wet = !recipe.erase && (recipe.tip==Tip.smudge || recipe.tip==Tip.wet);
        if (wet)
        {
            pickup(cx,cy,r);
            if (!loaded) return Status.ok;
        }
        const air = recipe.tip==Tip.air;
        const hard = recipe.tip == Tip.soft ? 0.0 : air ? .06*recipe.hardness :
                     wet ? .25*recipe.hardness : recipe.hardness*recipe.hardness;
        const ceiling = cast(uint)(recipe.opacity*65535+0.5);
        const rate = recipe.flow*pressure*(recipe.tip == Tip.soft ? 0.21 : air ? .055 : wet ? .35 : 1);
        enum double[8] sn = [0,.382683432,.707106781,.923879533,1,.923879533,.707106781,.382683432];
        enum double[8] cs = [1,.923879533,.707106781,.382683432,0,-.382683432,-.707106781,-.923879533];
        const angle=recipe.dynamics.angle;
        const style=recipe.plane<colorCount?finishes[recipe.plane]:Finish.init;
        const keep=style.has(Effect.keepAlpha);
        const protect=style.has(Effect.protectMask) && style.has(Effect.mask);
        for (int row=y0; row<y1; ++row)
        {
            const rowDelta = row+0.5-cy;
            const y=wrap?periodic(row,height):row;
            for (int col=x0; col<x1; ++col)
            {
                double dx=col+.5-cx,dy=rowDelta;
                if (face)
                {
                    face.position(col,row,dx,dy);
                    dx-=cx;dy-=cy;
                }
                const d = (dx*dx+dy*dy)/rr;
                if (d >= 1) continue;
                const x=wrap?periodic(col,width):col;
                if (wrap && !recipe.clip.contains(x,y)) continue;
                double f = d <= hard ? 1 : (1-d)/(1-hard);
                f *= f;
                if (recipe.tip==Tip.rake || recipe.tip==Tip.pencil)
                {
                    const axis=(dx*sn[angle]+dy*cs[angle])/r;
                    const slot=cast(uint)((axis+1)*8);
                    if (!(recipe.dynamics.teeth & (1u<<slot))) f*=.10;
                    if (recipe.tip==Tip.pencil)
                    {
                        uint grain = (cast(uint)x*0x7feb352du) ^ (cast(uint)y*0x846ca68bu) ^ recipe.seed;
                        grain=(grain^(grain>>16))*0x7feb352du;
                        f*=(grain>>16)/65535.0;
                    }
                    else if ((dx*cs[angle]-dy*sn[angle])^^2 > rr*.12) continue;
                }
                if (recipe.tip == Tip.grain) f *= (random() < 28000 ? 0 : random()/65535.0);
                if (recipe.tip == Tip.bristle && ((x+2*y)%7 == 0)) f *= 0.14;
                const alpha = cast(uint)(f*rate*65535+0.5);
                if (!alpha) continue;
                const gate=protect?reveal(recipe.plane,x,y,true):65535u;
                if (!gate || (keep && !pixel(recipe.plane,x,y,true).a)) continue;
                auto tile = slots + index(recipe.plane,x,y);
                if (!prepare(tile)) return Status.memory;
                const i = address(x,y);
                const old = tile.coverage[i];
                const coverage = old + mul(65535-old,alpha);
                if (coverage == old) continue;
                tile.coverage[i] = cast(ushort)coverage;
                const amount = mul(mul(ceiling,coverage),gate);
                if (recipe.plane < colorCount)
                {
                    const p = (cast(Pixel*)tile.original)[i];
                    const target=keep?attenuate(source,p.a):source;
                    (cast(Pixel*)tile.pixels)[i] = Pixel(mix(p.r,target.r,amount),mix(p.g,target.g,amount),
                        mix(p.b,target.b,amount),keep?p.a:mix(p.a,target.a,amount));
                    if (linked)
                    {
                        foreach (n;0..6)
                        {
                            if (!(surface.links&(1u<<n))) continue;
                            auto map=slots+index(colorCount+n,x,y);
                            if (!prepare(map)) return Status.memory;
                            map.pixels[i]=mix(map.original[i],recipe.erase?0:surface.values[n],amount);
                            const a=x%side,b=y%side;
                            map.dirty.left=min(map.dirty.left,a); map.dirty.right=max(map.dirty.right,a+1);
                            map.dirty.top=min(map.dirty.top,b); map.dirty.bottom=max(map.dirty.bottom,b+1);
                        }
                    }
                }
                else tile.pixels[i] = mapMix(recipe.plane,x,y,tile.original[i],recipe.erase ? 0 : recipe.value,amount);
                const u = x%side, v = y%side;
                tile.dirty.left = min(tile.dirty.left,u); tile.dirty.right = max(tile.dirty.right,u+1);
                tile.dirty.top = min(tile.dirty.top,v); tile.dirty.bottom = max(tile.dirty.bottom,v+1);
                damage.left = min(damage.left,x); damage.top = min(damage.top,y);
                damage.right = max(damage.right,x+1); damage.bottom = max(damage.bottom,y+1);
            }
        }
        return Status.ok;
    }

    Status append(Sample p)
    {
        if (!writing || pending) return Status.invalid;
        const marginX=surface.wraps?width+1024:1024,marginY=surface.wraps?height+1024:1024;
        if (!(p.x >= -marginX && p.x <= width+marginX && p.y >= -marginY && p.y <= height+marginY &&
              p.pressure >= 0 && p.pressure <= 1) || (count && p.milliseconds < previous.milliseconds))
            return abort(Status.invalid);
        if (count >= sampleLimit) return abort(Status.capacity);
        raw=p;
        if (count && recipe.dynamics.smooth)
        {
            const k=recipe.dynamics.smooth;
            p.x+=k*(previous.x-p.x);
            p.y+=k*(previous.y-p.y);
        }
        const pitch = recipe.size*recipe.spacing*(recipe.tip == Tip.liner ? 0.32 : 1);
        const step = pitch > 0.4 ? pitch : 0.4;
        if (!count)
        {
            const result = dab(p.x,p.y,p.pressure);
            if (result != Status.ok) return abort(result);
            distanceLeft = step;
        }
        else
        {
            const dx = cast(double)p.x-previous.x, dy = cast(double)p.y-previous.y;
            import core.math : sqrt;
            double length = sqrt(dx*dx+dy*dy);
            if (recipe.tip==Tip.air)
            {
                const byTime=(p.milliseconds-previous.milliseconds)*step*.06;
                if (byTime>length) length=byTime;
            }
            // The same exact 60 Hz tick can fall a few ulps past a sample
            // boundary when an elapsed interval is split into many packets.
            const tolerance=recipe.tip==Tip.air ? step*1e-8 : 0;
            while (distanceLeft <= length+tolerance && length > 0)
            {
                const t = distanceLeft>length ? 1 : distanceLeft / length;
                const status = dab(previous.x+t*dx,previous.y+t*dy,
                                   previous.pressure+t*(p.pressure-previous.pressure));
                if (status != Status.ok) return abort(status);
                distanceLeft += step;
            }
            distanceLeft -= length;
        }
        previous = p; ++count;
        return Status.ok;
    }

    private Status abort(Status error) { cancel(); return error; }

    private void finishTiles(bool revert)
    {
        while (touched)
        {
            auto t = touched;
            const bytes = side*side*(tilePlane(t)<colorCount ? Pixel.sizeof : ushort.sizeof);
            touched = t.next;
            if (revert && t.fresh) { release(t.pixels); t.pixels = null; allocated -= bytes; }
            else if (revert) foreach (i; 0 .. bytes/2) t.pixels[i] = t.original[i];
            release(t.original);
            t.coverage = t.original = null; t.next = null;
        }
        staging = 0;
        writing = false;
    }

    void cancel()
    {
        if (!writing) return;
        freeStack(pending,cached);
        finishTiles(true);
    }

    // Complete a stabilized stroke before showing a proposal so that
    // applying it cannot add unreviewed pixels.
    Status finishPath()
    {
        if (!writing || pending) return Status.invalid;
        if (recipe.dynamics.smooth && count && (previous.x!=raw.x || previous.y!=raw.y))
        {
            recipe.dynamics.smooth=0;
            --count;
            if (!count) return abort(Status.invalid);
            const q=append(raw);
            if (q!=Status.ok) return q;
            const end=dab(raw.x,raw.y,raw.pressure);
            if (end!=Status.ok) return abort(end);
        }
        return Status.ok;
    }

    // Reserve reversible deltas before the journal can acknowledge a stroke.
    // XOR stores only changed rectangles. Undo and redo never allocate memory.
    Status seal()
    {
        const status=finishPath();
        if (status!=Status.ok) return status;
        if (!touched) return abort(Status.empty);
        auto heap = GetProcessHeap();
        pending = cast(Change*)HeapAlloc(heap,0,Change.sizeof);
        if (!pending) return abort(Status.memory);
        *pending = Change(null,null,Change.sizeof,damage,recipe.plane);
        cached += Change.sizeof;
        for (auto t=touched;t;t=t.next)
        {
            const channels = tilePlane(t)<colorCount ? 4 : 1;
            const b = t.dirty;
            const bytes = Delta.sizeof + (b.right-b.left)*(b.bottom-b.top)*channels*ushort.sizeof;
            if (bytes + pending.bytes > historyBytes) return abort(Status.capacity);
            auto d = cast(Delta*)HeapAlloc(heap,0,bytes);
            if (!d) return abort(Status.memory);
            *d = Delta(t,pending.first,b);
            pending.first = d; pending.bytes += bytes; cached += bytes;
            auto p = cast(ushort*)(d+1);
            foreach (y; b.top .. b.bottom)
                foreach (x; b.left*channels .. b.right*channels)
                {
                    const i = y*side*channels+x;
                    *p++ = cast(ushort)(t.pixels[i]^t.original[i]);
                }
        }
        return Status.ok;
    }

    // Keep old Change sizes fixed so the history budget on existing
    // journals drops the same edits when replayed by a newer build.
    private void swapStyle(Change* c)
    {
        if (c.plane==planeCount+colorCount)
        {
            auto saved=cast(Material*)(c+1);
            const old=surface; surface=*saved; *saved=old;
            return;
        }
        const at=c.plane-planeCount;
        auto saved=cast(Finish*)(c+1);
        const old=finishes[at];
        finishes[at]=*saved;
        *saved=old;
        if (finishes[at]==Finish.init) special&=~(1u<<at);
        else special|=1u<<at;
    }
    Status stageMaterial(uint base,ref const Material m)
    {
        if (!slots || !material || !m.valid) return Status.invalid;
        if (base!=revision) return Status.stale;
        if (writing) return Status.busy;
        if (m==surface) return Status.empty;
        enum length=Change.sizeof+Material.sizeof;
        pending=cast(Change*)HeapAlloc(GetProcessHeap(),0,length);
        if (!pending) return Status.memory;
        *pending=Change(null,null,length,page,planeCount+colorCount);
        *cast(Material*)(pending+1)=m;
        cached+=length; damage=page; writing=true;
        return Status.ok;
    }
    Status stageStyle(uint base,uint layer,ref const Finish f)
    {
        if (!slots || !f.valid(layer)) return Status.invalid;
        if (base!=revision) return Status.stale;
        if (writing) return Status.busy;
        if (locked & (1u<<layer)) return Status.locked;
        if (finishes[layer]==f) return Status.empty;
        enum length=Change.sizeof+Finish.sizeof;
        pending=cast(Change*)HeapAlloc(GetProcessHeap(),0,length);
        if (!pending) return Status.memory;
        *pending=Change(null,null,length,page,planeCount+layer);
        *cast(Finish*)(pending+1)=f;
        cached+=length; damage=page; writing=true;
        return Status.ok;
    }

    // Transform destinations always read the pre-edit image. Scan once so
    // overlapping source and destination rectangles cannot feed each other.
    Status stagePatch(uint base,ref const Patch q)
    {
        if (!slots || !q.valid(width,height,material)) return Status.invalid;
        if (base!=revision) return Status.stale;
        if (writing) return Status.busy;
        const moving=q.transform, src=q.area, dst=q.destination;
        const plane=q.plane;
        const f=style(plane);
        if (f.has(Effect.keepAlpha) && q.op!=RegionOp.fill) return Status.locked;
        if (moving && f.has(Effect.protectMask) && f.has(Effect.mask)) return Status.locked;
        Recipe brush;
        brush.plane=plane; brush.clip=page; brush.rgb=q.rgb;
        const start=begin(base,brush);
        if (start!=Status.ok) return start;
        const region=Area(min(src.left,dst.left),min(src.top,dst.top),
                          max(src.right,dst.right),max(src.bottom,dst.bottom));
        const w=src.right-src.left, h=src.bottom-src.top;
        const clear=q.op==RegionOp.clear;
        const target=clear ? Pixel.init : transfer.ink(q.rgb);
        for (int y=region.top;y<region.bottom;++y) for (int x=region.left;x<region.right;++x)
        {
            const original=src.contains(x,y), receive=dst.contains(x,y);
            if (!original && !receive) continue;
            uint amount=q.opacity;
            if (q.feather)
            {
                const edge=min(min(x-src.left,src.right-1-x),min(y-src.top,src.bottom-1-y));
                if (edge<q.feather) amount=mul(amount,(2*edge+1)*65535u/(2*q.feather));
            }
            if (f.has(Effect.protectMask)) amount=mul(amount,reveal(plane,x,y,true));
            if (!amount) continue;
            int u=x-dst.left,v=y-dst.top;
            if (moving && receive)
            {
                const a=u,b=v;
                if (q.op==RegionOp.flipX) u=w-1-a;
                if (q.op==RegionOp.flipY) v=h-1-b;
                if (q.op==RegionOp.clockwise) { u=b; v=h-1-a; }
                if (q.op==RegionOp.counterClockwise) { u=w-1-b; v=a; }
                u+=src.left; v+=src.top;
            }
            Pixel next;
            ushort data;
            if (plane<colorCount)
            {
                const p=pixel(plane,x,y,true);
                if (moving)
                {
                    if (receive) next=over(pixel(plane,u,v,true),original?Pixel.init:p);
                }
                else
                {
                    const t=f.has(Effect.keepAlpha)?attenuate(target,p.a):target;
                    next=Pixel(mix(p.r,t.r,amount),mix(p.g,t.g,amount),mix(p.b,t.b,amount),mix(p.a,t.a,amount));
                }
                if (next==p) continue;
            }
            else
            {
                const before=scalar(plane,x,y,true);
                uint value=clear?0:q.value;
                if (q.op==RegionOp.silhouette) value=65535u-pixel(owner(plane),x,y,true).a;
                data=moving?(receive?scalar(plane,u,v,true):cast(ushort)0):mapMix(plane,x,y,before,value,amount);
                if (before==data) continue;
            }
            auto tile=slots+index(plane,x,y);
            if (!prepare(tile)) return abort(Status.memory);
            if (plane<colorCount) (cast(Pixel*)tile.pixels)[address(x,y)]=next;
            else tile.pixels[address(x,y)]=data;
            const a=x%side,b=y%side;
            tile.dirty.left=min(tile.dirty.left,a); tile.dirty.right=max(tile.dirty.right,a+1);
            tile.dirty.top=min(tile.dirty.top,b); tile.dirty.bottom=max(tile.dirty.bottom,b+1);
        }
        damage=region;
        if (!touched) return abort(Status.empty);
        return Status.ok;
    }
    void accept()
    {
        if (!pending) return;
        if (pending.plane>=planeCount) swapStyle(pending);
        finishTiles(false);
        freeStack(future,cached);
        pending.older = past; past = pending; pending = null;
        if (cached > historyBytes)
        {
            auto c = past;
            auto budget = historyBytes-c.bytes;
            while (c.older && c.older.bytes <= budget)
            {
                budget -= c.older.bytes; c = c.older;
            }
            freeStack(c.older,cached);
        }
        ++revision;
    }

    Status apply(uint base, ref const Recipe brush, const(Sample)[] samples,bool linkMaps=false,bool projected=false)
    {
        auto result = begin(base,brush,linkMaps,projected);
        if (result != Status.ok) return result;
        foreach (p; samples)
        {
            result = append(p);
            if (result != Status.ok) return result;
        }
        result = seal();
        if (result == Status.ok) accept();
        return result;
    }

    Status step(bool back)
    {
        if (writing) return Status.busy;
        auto a = back ? &past : &future;
        auto b = back ? &future : &past;
        auto c = *a;
        if (!c) return Status.empty;
        if (c.plane>=planeCount && c.plane<planeCount+colorCount &&
            (locked & layerBit(c.plane-planeCount))) return Status.locked;
        if (locked)
            for (auto d=c.first;d;d=d.next)
                if (locked & layerBit(tilePlane(d.tile))) return Status.locked;
        if (c.plane>=planeCount) swapStyle(c);
        for (auto d=c.first;d;d=d.next)
        {
            const channels = tilePlane(d.tile)<colorCount ? 4 : 1;
            const bounds = d.bounds;
            auto p = cast(ushort*)(d+1);
            foreach (y; bounds.top .. bounds.bottom)
                foreach (x; bounds.left*channels .. bounds.right*channels)
                    d.tile.pixels[y*side*channels+x] ^= *p++;
        }
        damage = c.bounds;
        *a = c.older; c.older = *b; *b = c;
        ++revision;
        return Status.ok;
    }
}
