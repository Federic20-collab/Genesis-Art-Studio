// SPDX-License-Identifier: 0BSD
module studio.raster;

import core.sys.windows.winbase : VirtualAlloc, VirtualFree, GetProcessHeap, HeapAlloc, HeapFree;
import core.sys.windows.winnt : MEM_COMMIT, MEM_RESERVE, MEM_RELEASE, PAGE_READWRITE;

// Coordinates are document pixels. The origin is at the top left and pixel
// centers are half-integers. Right and bottom selection edges are exclusive.
enum planeCount = 24;
enum colorCount = 16;
enum sampleLimit = 65536;
enum maxSide = 8192;
enum maxRasterBytes = 1536UL << 20;
enum historyBytes = 128UL << 20;
enum Plane : uint { paint = 0, height = colorCount, roughness, metallic, occlusion,
                    opacity, emission, normalX, normalY }
enum Tip : uint { solid, soft, grain, liner, bristle, air, smudge, wet, rake, pencil }
enum Status { ok, invalid, busy, stale, locked, memory, empty, capacity, io, corrupt, versionError }
enum Action : uint { stroke = 1, undo, redo, extended }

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
        return plane < (material ? planeCount : colorCount) &&
            rgb <= 0xffffff && value <= 65535 && erase <= 1 &&
            cast(uint)tip <= Tip.max && size >= 0.5f && size <= 1024 &&
            hardness >= 0 && hardness <= 1 && opacity > 0 && opacity <= 1 &&
            flow > 0 && flow <= 1 && spacing >= 0.025f && spacing <= 1 &&
            dynamics.valid && ((tip!=Tip.smudge && tip!=Tip.wet) || plane<colorCount || erase) &&
            clip.valid(width,height);
    }
}
static assert(Sample.sizeof == 16 && Recipe.dynamics.offsetof == 60 && Dynamics.sizeof==24);

// Linear premultiplied RGBA. Numerical planes never go through the color LUT.
struct Pixel { ushort r, g, b, a; }
static assert(Pixel.sizeof == 8);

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

private uint straight(uint c, uint a) { return c >= a ? 65535u : (c*65535u+a/2)/a; }
private uint mul(uint a, uint b) { return (a*b + 32767u)/65535u; }
private ushort mix(uint a, uint b, uint t)
{
    return cast(ushort)((a*(65535u-t)+b*t+32767u)/65535u);
}

Pixel over(Pixel top, Pixel bottom)
{
    const k = 65535u-top.a;
    return Pixel(cast(ushort)(top.r+mul(k,bottom.r)),cast(ushort)(top.g+mul(k,bottom.g)),
                 cast(ushort)(top.b+mul(k,bottom.b)),cast(ushort)(top.a+mul(k,bottom.a)));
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
    uint locked, revision, occupied;
    size_t allocated, staging, cached, peak, copied;
    Area damage;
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
        revision = locked = occupied = 0;
        allocated = staging = peak = copied = 0;
        width = height = 0;
    }

    Area page() const { return Area(0,0,width,height); }
    bool active() const { return writing; }
    bool canUndo() const { return past !is null; }
    bool canRedo() const { return future !is null; }
    bool has(uint plane) const { return plane < planeCount && (occupied & (1u << plane)) != 0; }
    private int index(uint plane, int x, int y) const
    {
        return (cast(int)plane*rows+y/side)*columns+x/side;
    }
    private int address(int x, int y) const { return (y%side)*side+x%side; }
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
    Pixel composite(int x, int y, uint hidden = 0, bool original = false) const
    {
        Pixel result;
        uint mask = occupied & ~hidden & ((1u << colorCount)-1);
        for (uint layer=0; mask; mask>>=1,++layer)
            if (mask & 1) result = over(pixel(layer,x,y,original),result);
        return result;
    }

    Status begin(uint base, ref const Recipe brush)
    {
        if (!slots || !brush.valid(width,height,material)) return Status.invalid;
        if (writing) return Status.busy;
        if (base != revision) return Status.stale;
        if (locked & (1u << brush.plane)) return Status.locked;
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
        const bytes = side*side*(recipe.plane < colorCount ? Pixel.sizeof : ushort.sizeof);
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
        occupied |= 1u << recipe.plane;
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
            if (u<0 || v<0) continue;
            const px=cast(int)u, py=cast(int)v;
            if (!recipe.clip.contains(px,py)) continue;
            const c=recipe.dynamics.visible ?
                composite(px,py,~recipe.dynamics.visible,true) : pixel(recipe.plane,px,py,true);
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
        const rr = r*r;
        const x0 = max(recipe.clip.left,cast(int)(cx-r-1));
        const y0 = max(recipe.clip.top,cast(int)(cy-r-1));
        const x1 = min(recipe.clip.right,cast(int)(cx+r+1));
        const y1 = min(recipe.clip.bottom,cast(int)(cy+r+1));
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
        for (int y=y0; y<y1; ++y)
        {
            const dy = y+0.5-cy;
            for (int x=x0; x<x1; ++x)
            {
                const dx = x+0.5-cx, d = (dx*dx+dy*dy)/rr;
                if (d >= 1) continue;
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
                auto tile = slots + index(recipe.plane,x,y);
                if (!prepare(tile)) return Status.memory;
                const i = address(x,y);
                const old = tile.coverage[i];
                const coverage = old + mul(65535-old,alpha);
                if (coverage == old) continue;
                tile.coverage[i] = cast(ushort)coverage;
                const amount = mul(ceiling,coverage);
                if (recipe.plane < colorCount)
                {
                    const p = (cast(Pixel*)tile.original)[i];
                    (cast(Pixel*)tile.pixels)[i] = Pixel(mix(p.r,source.r,amount),mix(p.g,source.g,amount),
                        mix(p.b,source.b,amount),mix(p.a,source.a,amount));
                }
                else tile.pixels[i] = mix(tile.original[i],recipe.erase ? 0 : recipe.value,amount);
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
        if (!(p.x >= -1024 && p.x <= width+1024 && p.y >= -1024 && p.y <= height+1024 &&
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
        const bytes = side*side*(recipe.plane < colorCount ? Pixel.sizeof : ushort.sizeof);
        while (touched)
        {
            auto t = touched;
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
        const channels = recipe.plane < colorCount ? 4 : 1;
        for (auto t=touched;t;t=t.next)
        {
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

    void accept()
    {
        if (!pending) return;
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

    Status apply(uint base, ref const Recipe brush, const(Sample)[] samples)
    {
        auto result = begin(base,brush);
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
        if (locked & (1u << c.plane)) return Status.locked;
        const channels = c.plane < colorCount ? 4 : 1;
        for (auto d=c.first;d;d=d.next)
        {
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
