// SPDX-License-Identifier: 0BSD
module studio.curves;

import studio.palette : Paint;
import studio.contour : Contour;
import core.math : sqrt;
import studio.view : Point, Page;

enum Profile { even, start, end, both }
enum Mask : ubyte { none, hide, reveal }
enum string[3] maskNames = ["none","hide","reveal"];

enum Blend : ubyte { normal, multiply, screen }
enum string[3] blendNames = ["normal","multiply","screen"];

bool readBlend(const(char)[] token, out Blend mode)
{
    foreach (i; 0 .. blendNames.length)
    {
        const word = blendNames[i];
        if (token.length != word.length) continue;
        size_t k;
        while (k < word.length && word[k] == token[k]) ++k;
        if (k == word.length) { mode = cast(Blend)i; return true; }
    }
    return false;
}
enum minWidth = 0.5f;
enum maxWidth = 96;

// Half pixels are exactly representable. Keep the four-byte field in each
// active stroke and packed Undo record, including at the largest page size.
bool validWidth(float width) nothrow
{
    return width >= minWidth && width <= maxWidth && width*2 == cast(int)(width*2);
}
// Only the offscreen capacity experiment may use a wider layout.
version (CapacityProfile2048)
{
    version (WorkspaceTests) enum maxCurves = 2048;
    else static assert(0, "The larger layout is only for the offscreen capacity profile.");
}
else enum maxCurves = 1024;

// One index per stable drawing order. Never retain it across edits.
// A half-full table bounds storage even for sparse 32-bit object IDs.
struct ObjectIndex
{
    private enum slots = 2*maxCurves;
    static assert((slots & (slots-1)) == 0 && maxCurves < ushort.max);
    private ushort[slots] rows;
    private uint[slots] keys = void;

    private static uint bucket(uint id)
    {
        // Mix high bits too, including IDs from other tools with a fixed stride.
        id ^= id >> 16;
        id *= 0x7feb352du;
        id ^= id >> 15;
        return id & (slots-1);
    }

    bool add(uint id, int row)
    {
        if (row < 0 || row >= maxCurves) return false;
        uint at = bucket(id);
        foreach (probe; 0 .. slots)
        {
            if (!rows[at])
            {
                rows[at] = cast(ushort)(row+1);
                keys[at] = id;
                return true;
            }
            if (keys[at] == id) return false;
            at = (at+1) & (slots-1);
        }
        return false;
    }

    void build(const(Stroke)[] items)
    {
        rows[] = 0;
        foreach (i, ref s; items) add(s.id,cast(int)i);
    }

    int find(uint id) const
    {
        uint at = bucket(id);
        foreach (probe; 0 .. slots)
        {
            if (!rows[at]) break;
            if (keys[at] == id) return rows[at]-1;
            at = (at+1) & (slots-1);
        }
        return -1;
    }
}

struct Style
{
    float width = 16;
    Profile profile = Profile.both;
    Paint paint;

    // u is the fraction of total distance along the curve from anchor A.
    double radius(double u) const
    {
        const r = width * 0.5;
        final switch (profile)
        {
            case Profile.even:  return r;
            case Profile.start: return r * u * (2 - u);
            case Profile.end:   return r * (1 - u*u);
            case Profile.both:  return r * 4 * u * (1 - u);
        }
    }
}

Point plus(Point a, Point b) nothrow { return Point(a.x+b.x, a.y+b.y); }
Point minus(Point a, Point b) nothrow { return Point(a.x-b.x, a.y-b.y); }
Point times(Point a, double s) nothrow { return Point(a.x*s, a.y*s); }
double dot(Point a, Point b) nothrow { return a.x*b.x + a.y*b.y; }
double length(Point a) nothrow { return sqrt(dot(a,a)); }
double clamp(double n, double lo, double hi) nothrow { return n < lo ? lo : (n > hi ? hi : n); }
Point onPage(Point p, Page page = Page.init) nothrow { return Point(clamp(p.x,0,page.width), clamp(p.y,0,page.height)); }
bool inPage(Point p, Page page = Page.init) { return p.x >= 0 && p.x <= page.width && p.y >= 0 && p.y <= page.height; }

enum nameLimit = 48;
alias ObjectName = wchar[nameLimit+1];

bool validName(const(wchar)[] s)
{
    if (!s.length || s.length > nameLimit || s[0] == ' ' || s[$-1] == ' ') return false;
    bool pair;
    foreach (c; s)
    {
        if (c < 32 || c == '"' || c == 127 || c >= 0xfffe) return false;
        if (pair != (c >= 0xdc00 && c <= 0xdfff)) return false;
        pair = c >= 0xd800 && c <= 0xdbff;
    }
    return !pair;
}

// A lighting recipe keeps the source paint separate from its editable
// output gradient. Linked color changes are explicit document edits.
enum Attachment : int { none, sleeve, seam, folds, pendant, hair, pin, instance }
enum string[8] attachmentKeys = ["none","sleeve","seam","folds","pendant","hair","pin","instance"];
enum PartAction : int { create, refresh, local, inherit, detach }
enum string[5] partKeys = ["create","refresh","local","inherit","detach"];

// Each generated path is still editable. Its recipe is consulted only on
// explicit refresh. Copies never depend on an external path or file name.
struct Component
{
    Attachment kind;
    uint source;
    int index;
    int pieces = 1;
    int width = 64;
    int spacing = 18;
    int density = 5;
    int gravity = 85;
    int dx = 80, dy;
    double rest = 0;
    bool local;

    bool valid() const nothrow
    {
        if (kind == Attachment.none) return this == Component.init;
        if (kind < Attachment.sleeve || kind > Attachment.max || !source || source == uint.max ||
            index < 0 || index >= pieces || pieces > 65 || width < 8 || width > 320 ||
            spacing < 4 || spacing > 160 || density < 1 || density > 12 || gravity < 0 || gravity > 100 ||
            dx < -8192 || dx > 8192 || dy < -8192 || dy > 8192 || !(rest >= 0 && rest <= 1e8)) return false;
        if (kind != Attachment.instance && rest < 1) return false;
        final switch (kind)
        {
            case Attachment.none: return false;
            case Attachment.sleeve: case Attachment.pendant: return pieces == 2;
            case Attachment.seam: return pieces >= 2;
            case Attachment.hair: return pieces == density+1;
            case Attachment.folds: return pieces == density;
            case Attachment.pin: case Attachment.instance: return pieces == 1;
        }
    }
}

enum Finish : int { none, cel, skin, hair, cloth, leather, metal, contact }
enum string[8] finishKeys = ["none","cel","skin","hair","cloth","leather","metal","contact"];
enum string[11] lightFields = ["angle","split","feather","shadow","shine","rim","bounce","texture","seed","link","grade"];
enum int[11] lightMin = [0,36,1,0,0,0,0,0,0,0,0];
enum int[11] lightMax = [359,68,16,100,100,100,100,100,100,99,100];

struct Lighting
{
    Finish material;
    uint base;
    int angle = 45;
    int split = 54;
    int feather = 2;
    int shadow = 48;
    int shine = 35;
    int rim = 44;
    int bounce = 18;
    int texture, seed, link;
    int grade = 50;

    bool valid() const nothrow
    {
        if (material == Finish.none) return this == Lighting.init;
        if (material < Finish.cel || material > Finish.max || base > 0xffffff) return false;
        static foreach (i,f; lightFields)
            if (__traits(getMember,this,f) < lightMin[i] || __traits(getMember,this,f) > lightMax[i]) return false;
        return true;
    }
}

enum FillKind { solid, linear, radial }

version (DetailProfileWide) enum maxStops = 16;
else enum maxStops = 8;
struct ColorStop
{
    int position;
    uint rgb;
    int opacity = 100;
}

// A fill shares the paint's first RGB and overall opacity. Geometry belongs to
// the shape, so the pen never copies an existing gradient to a new path.
struct Gradient
{
    FillKind kind;
    uint endColor;
    Point start, end;
    int startOpacity = 100, endOpacity = 100;
    int interior;
    // Explicit slots keep aggregate initialization independent of runtime array helpers.
    ColorStop[maxStops-2] middle = initialStops();
    private static ColorStop[maxStops-2] initialStops()
    {
        ColorStop[maxStops-2] stops = void;
        foreach (ref stop; stops) stop = ColorStop.init;
        return stops;
    }

    this(FillKind kind, uint endColor, Point start, Point end)
    {
        this.kind = kind;
        this.endColor = endColor;
        this.start = start;
        this.end = end;
    }

    int count() const { return interior+2; }
    bool extended() const { return interior != 0 || startOpacity != 100 || endOpacity != 100; }

    ColorStop at(int index, uint first) const
    {
        if (index <= 0) return ColorStop(0,first,startOpacity);
        if (index > interior) return ColorStop(100,endColor,endOpacity);
        return middle[index-1];
    }

    void setAlpha(int index, int percent)
    {
        if (index <= 0) startOpacity = percent;
        else if (index > interior) endOpacity = percent;
        else middle[index-1].opacity = percent;
    }

    ColorStop sample(int pos, uint first) const
    {
        auto a = at(0,first);
        if (pos <= 0) return a;
        foreach (i; 1 .. count())
        {
            const b = at(i,first);
            if (pos == b.position) return b;
            if (pos < b.position)
            {
                const f = cast(double)(pos-a.position)/(b.position-a.position);
                uint rgb;
                foreach (shift; [0,8,16])
                {
                    const x = (a.rgb >> shift) & 255, y = (b.rgb >> shift) & 255;
                    rgb |= cast(uint)(x*(1-f)+y*f+0.5) << shift;
                }
                return ColorStop(pos,rgb,cast(int)(a.opacity*(1-f)+b.opacity*f+0.5));
            }
            a = b;
        }
        return a;
    }

    int insert(int pos, uint first)
    {
        if (!active() || count() >= maxStops || pos <= 0 || pos >= 100) return -1;
        int i;
        while (i < interior && middle[i].position < pos) ++i;
        if (i < interior && middle[i].position == pos) return -1;
        const stop = sample(pos,first);
        for (int j = interior; j > i; --j) middle[j] = middle[j-1];
        middle[i] = stop;
        ++interior;
        return i+1;
    }

    bool remove(int index)
    {
        if (index < 1 || index > interior) return false;
        foreach (i; index .. interior) middle[i-1] = middle[i];
        middle[--interior] = ColorStop.init;
        return true;
    }

    void moveStop(int index, int pos)
    {
        if (index < 1 || index > interior) return;
        const lo = at(index-1,0).position+1, hi = at(index+1,0).position-1;
        middle[index-1].position = pos < lo ? lo : pos > hi ? hi : pos;
    }

    void reverse(ref uint first)
    {
        const old = this;
        endColor = first;
        first = old.endColor;
        startOpacity = old.endOpacity;
        endOpacity = old.startOpacity;
        foreach (i; 0 .. interior)
        {
            middle[i] = old.middle[interior-1-i];
            middle[i].position = 100-middle[i].position;
        }
    }

    double positionAt(Point p) const
    {
        const d = minus(end,start), v = minus(p,start);
        const t = kind == FillKind.radial ? length(v)/radius() : dot(d,v)/dot(d,d);
        return 100*clamp(t,0,1);
    }

    bool visibleAt(Point p, bool opaque = false) const
    {
        if (!extended()) return true;
        const pos = positionAt(p);
        auto a = at(0,0);
        if (pos <= 0) return opaque ? a.opacity == 100 : a.opacity > 0;
        foreach (i; 1 .. count())
        {
            const b = at(i,0);
            if (pos == b.position) return opaque ? b.opacity == 100 : b.opacity > 0;
            if (pos < b.position) return opaque ? a.opacity == 100 && b.opacity == 100 :
                                                 a.opacity > 0 || b.opacity > 0;
            a = b;
        }
        return opaque ? endOpacity == 100 : endOpacity > 0;
    }

    bool active() const nothrow { return kind != FillKind.solid; }
    double radius() const nothrow { return length(minus(end,start)); }

    bool valid() const nothrow
    {
        if (!active()) return this == Gradient.init;
        if (kind != FillKind.linear && kind != FillKind.radial) return false;
        foreach (p; [start,end])
            if (!(p.x >= -100000 && p.x <= 100000 && p.y >= -100000 && p.y <= 100000)) return false;
        if (interior < 0 || interior > maxStops-2 || startOpacity < 0 || startOpacity > 100 ||
            endOpacity < 0 || endOpacity > 100) return false;
        int previous;
        foreach (i, ref stop; middle)
        {
            if (i >= interior) { if (stop != ColorStop.init) return false; continue; }
            if (stop.position <= previous || stop.position >= 100 || stop.rgb > 0xffffff ||
                stop.opacity < 0 || stop.opacity > 100) return false;
            previous = stop.position;
        }
        return endColor <= 0xffffff && radius() >= 0.01;
    }

    bool shift(Point d)
    {
        if (!active()) return true;
        auto next = this;
        next.start = plus(start,d);
        next.end = plus(end,d);
        if (!next.valid()) return false;
        this = next;
        return true;
    }
}

// Nine percentages, equally spaced by arc length. Crops keep the source
// interval so repeated erasing never re-fits the original pressure curve.
struct Pressure
{
    enum size = 9;
    ubyte[size] levels = 100;
    double start = 0, end = 1;

    bool flat() const
    {
        foreach (p; levels) if (p != 100) return false;
        return true;
    }

    bool valid(bool closed) const
    {
        if (!(start >= 0 && start < end && end <= 1)) return false;
        foreach (p; levels) if (!p || p > 100) return false;
        if (flat()) return start == 0 && end == 1;
        return !closed;
    }

    double position(double u) const
    {
        return u <= 0 ? start : u >= 1 ? end : start+(end-start)*u;
    }

    double at(double u) const
    {
        const x = position(u)*(size-1);
        const i = cast(int)x;
        if (i >= size-1) return levels[$-1];
        return levels[i]+(levels[i+1]-levels[i])*(x-i);
    }

    Pressure local() const
    {
        if (start == 0 && end == 1) return this;
        Pressure p;
        foreach (i; 0 .. size) p.levels[i] = cast(ubyte)(at(cast(double)i/(size-1))+0.5);
        return p;
    }
}

// Width controls follow distance along a gesture. A cut retains the
// source interval, including the phase of the deterministic variation.
struct Dynamics
{
    ubyte[5] levels = 100;
    ubyte[3] stops = [25,50,75];
    ubyte response = 50;
    ubyte floor, entry, exit, variation, seed;
    double start = 0, end = 1;

    bool valid(bool closed = false) const
    {
        if (closed) return this == Dynamics.init;
        if (!(start >= 0 && start < end && end <= 1) || response > 100 || floor > 100 ||
            entry > 100 || exit > 100 || variation > 100 || seed > 100) return false;
        foreach (p; levels) if (!p || p > 100) return false;
        return stops[0] > 0 && stops[0] < stops[1] && stops[1] < stops[2] && stops[2] < 100;
    }

    bool active() const
    {
        return entry || exit || variation || floor || response != 50 ||
               levels != Dynamics.init.levels || stops != Dynamics.init.stops || seed;
    }

    double position(double u) const
    {
        return u <= 0 ? start : u >= 1 ? end : start+(end-start)*u;
    }

    double stop(int i) const { return i <= 0 ? 0 : i >= 4 ? 100 : stops[i-1]; }

    double width(double x) const
    {
        int i;
        while (i < 3 && x > stop(i+1)) ++i;
        const t = (x-stop(i))/(stop(i+1)-stop(i));
        return (levels[i]+(levels[i+1]-levels[i])*t)/100;
    }

    private double noise(uint index) const
    {
        uint h = seed*0x9e3779b9u + (index+1)*0x85ebca6bu;
        h = (h^(h>>16))*0x7feb352du;
        h = (h^(h>>15))*0x846ca68bu;
        return ((h^(h>>16))&65535)/65535.0;
    }

    double factor(double u, double pressure) const
    {
        if (!active()) return pressure;
        const x = position(u);
        const p = pressure+(50.0-response)*0.02*pressure*(1-pressure);
        double value = width(x*100)*(floor+(100-floor)*p)/100;
        if (entry && x*100 < entry) value *= x*100/entry;
        if (exit && (1-x)*100 < exit) value *= (1-x)*100/exit;
        if (variation)
        {
            const i = cast(uint)(x*16);
            const t = x*16-i;
            const a = noise(i), b = noise(i+1);
            value *= 1-variation*0.01*(a+(b-a)*t*t*(3-2*t));
        }
        return value;
    }
}

struct Stroke
{
    ObjectName name = 0;
    ObjectName group = 0;

    const(wchar)[] groupName() const
    {
        size_t n;
        while (n < nameLimit && group[n]) ++n;
        return group[0..n];
    }

    bool setGroup(const(wchar)[] value)
    {
        if (value.length && !validName(value)) return false;
        ObjectName next = 0;
        foreach (i,c; value) next[i] = c;
        group = next;
        return true;
    }

    const(wchar)[] label() const
    {
        size_t n;
        while (n < nameLimit && name[n]) ++n;
        return name[0..n];
    }

    void defaultName()
    {
        auto prefix = closed() ? "Shape "w : "Curve "w;
        size_t n;
        foreach (c; prefix) name[n++] = c;
        uint div = 1;
        while (id/div >= 10) div *= 10;
        for (; div; div /= 10) name[n++] = cast(wchar)('0'+id/div%10);
        name[n] = 0;
    }

    uint id; // 0 is reserved for an absent stroke in the change history.
    uint coat; // 1..maxCurves share paint independently of names and selection groups.
    Point a, h1, h2, b;
    Style style;
    Gradient gradient;
    Lighting lighting;
    Component component;
    Contour loop;
    bool hidden, locked;
    uint layer = 1;
    bool layerHidden, layerLocked;
    int layerOpacity = 100;
    Blend layerBlend;
    uint maskFor;     // Nonzero only on the dedicated mask row.
    Mask layerMask;   // Enabled effect on ordinary artwork, even with no mask paths.
    uint clipBase; // Resolved from the layer stack. Zero means independent.

    bool invisible() const nothrow { return hidden || layerHidden; }
    bool frozen() const nothrow { return locked || layerLocked; }

    // A surviving part of a tapered stroke keeps its original width profile.
    double taperFrom = 0, taperTo = 1;
    Pressure pressure;
    Dynamics dynamics;

    bool clippedTaper() const { return taperFrom != 0 || taperTo != 1; }
    void resetTaper() { taperFrom = 0; taperTo = 1; }

    bool validTaper() const
    {
        return taperFrom >= 0 && taperFrom < taperTo && taperTo <= 1 &&
               (!clippedTaper() || (!closed() && style.profile != Profile.even));
    }

    double taperAt(double u) const
    {
        return u == 0 ? taperFrom : u == 1 ? taperTo : taperFrom+(taperTo-taperFrom)*u;
    }

    double radius(double u) const
    {
        return style.radius(taperAt(u)) * dynamics.factor(u,pressure.at(u)/100);
    }

    bool closed() const nothrow { return loop.count != 0; }
    bool editable() const nothrow { return !invisible() && !frozen(); }

    bool sameInk(ref const Stroke other) const
    {
        return !closed() && !other.closed() && style.paint.outline && other.style.paint.outline &&
            style.paint.stroke == other.style.paint.stroke &&
            style.paint.strokeOpacity == other.style.paint.strokeOpacity;
    }

    // Compare only the fields stored for this kind of drawing object.
    // Box construction corners and unused path slots are transient.
    bool equivalent(ref const Stroke other) const
    {
        if (dynamics != other.dynamics || pressure != other.pressure || taperFrom != other.taperFrom || taperTo != other.taperTo ||
            layer != other.layer || layerHidden != other.layerHidden || layerLocked != other.layerLocked ||
            layerOpacity != other.layerOpacity || layerBlend != other.layerBlend || clipBase != other.clipBase ||
            maskFor != other.maskFor || layerMask != other.layerMask ||
            id != other.id || coat != other.coat || name != other.name || group != other.group || style != other.style ||
            component != other.component || lighting != other.lighting || gradient != other.gradient || hidden != other.hidden || locked != other.locked || loop.count != other.loop.count)
            return false;
        if (!closed()) return a == other.a && b == other.b && h1 == other.h1 && h2 == other.h2;
        foreach (i; 0 .. loop.count) if (loop.nodes[i] != other.loop.nodes[i]) return false;
        return true;
    }

    void span(Point start, Point end)
    {
        a = start;
        b = end;
        const third = times(minus(b,a), 1.0/3);
        h1 = plus(a,third);
        h2 = minus(b,third);
    }

    Point at(double t) const
    {
        const u = 1 - t;
        return plus(plus(times(a,u*u*u), times(h1,3*u*u*t)),
                    plus(times(h2,3*u*t*t), times(b,t*t*t)));
    }

    // Bound the deviation of each linear span by max |B''| / (8 * n^2).
    // Keep a minimum density for wide, tapered strokes and quantize for reuse.
    int divisions(double zoom) const
    {
        const d0 = minus(minus(h2,h1), minus(h1,a));
        const d1 = minus(minus(b,h2), minus(h2,h1));
        const l0 = length(d0), l1 = length(d1);
        const curvature = 6 * (l0 > l1 ? l0 : l1);
        const widthChange = style.profile == Profile.even ? 0 : style.width * 4;
        int n = dynamics.active() ? 256 : pressure.flat() ? 32 : 128;
        while (n < Samples.capacity && (curvature + widthChange) * zoom > n*n * 1.2)
            n *= 2;
        return n;
    }

    // Skip distant objects before sampling. The cubic stays in its control hull.
    bool nearby(Point p, double tolerance) const
    {
        const r = style.width * 0.5 + tolerance;
        return !(p.x+r < a.x && p.x+r < b.x && p.x+r < h1.x && p.x+r < h2.x) &&
               !(p.y+r < a.y && p.y+r < b.y && p.y+r < h1.y && p.y+r < h2.y) &&
               !(p.x-r > a.x && p.x-r > b.x && p.x-r > h1.x && p.x-r > h2.x) &&
               !(p.y-r > a.y && p.y-r > b.y && p.y-r > h1.y && p.y-r > h2.y);
    }
}

// One reusable scratch buffer. Only cubic controls and style belong to the document.
struct Samples
{
    enum capacity = 1024;
    Point[capacity+1] points = void;
    double[capacity+1] distance = void;
    int count;

    bool sample(ref const Stroke s, int n)
    {
        count = n;
        points[0] = s.a;
        distance[0] = 0;
        foreach (i; 1 .. n+1)
        {
            points[i] = s.at(cast(double)i/n);
            distance[i] = distance[i-1] + length(minus(points[i],points[i-1]));
        }
        return distance[n] > 1e-8;
    }

    // Use one-sided secants at stationary points and the centered tangent elsewhere.
    Point normal(int i) const
    {
        const p = points[i ? i-1 : 0];
        const q = points[i == count ? i : i+1];
        auto d = minus(q,p);
        if (dot(d,d) <= 1e-20) d = minus(q,points[i]);
        const len = length(d);
        return len <= 1e-10 ? Point(0,1) : Point(-d.y/len,d.x/len);
    }

    Point edge(int i, int side, ref const Stroke s) const
    {
        return plus(points[i], times(normal(i), side * s.radius(distance[i]/distance[count])));
    }

    Point edge(int i, int side, Style style) const
    {
        return plus(points[i], times(normal(i), side * style.radius(distance[i]/distance[count])));
    }

    // Only fully opaque Hide paint makes a path unpickable. A soft mask
    // must still allow the artist to reach the partially visible artwork.
    bool maskAllows(const(Stroke)[] items, ref const Stroke art, Point p, double zoom)
    {
        if (art.layerMask == Mask.none) return true;
        const hide = art.layerMask == Mask.hide;
        foreach (ref s; items)
            if (s.maskFor == art.layer && !s.invisible() && hit(s,p,0,zoom,hide)) return !hide;
        return hide;
    }

    // A locked shape can supply a mask just like an editable one.
    bool coveredBy(const(Stroke)[] items, uint base, Point p, double tolerance, double zoom)
    {
        foreach_reverse (ref s; items)
            if (s.layer == base && !s.invisible() && hit(s,p,tolerance,zoom) &&
                maskAllows(items,s,p,zoom)) return true;
        return false;
    }

    bool hit(ref const Stroke s, Point p, double tolerance, double zoom, bool opaque = false)
    {
        const paint = s.style.paint;
        const threshold = opaque ? 100 : 1;
        if (s.layerOpacity < threshold) return false;
        const line = paint.outline && paint.strokeOpacity >= threshold;
        const fill = s.closed() && paint.solid && paint.fillOpacity >= threshold && s.gradient.visibleAt(p,opaque);
        if (!line && !fill) return false;
        if (s.closed())
            return s.loop.hit(p,tolerance + (line ? s.style.width*0.5 : 0),fill,zoom);
        if (!s.nearby(p,tolerance) || !sample(s,s.divisions(zoom))) return false;
        foreach (i; 0 .. count)
        {
            const v = minus(points[i+1],points[i]);
            const w = minus(p,points[i]);
            const len2 = dot(v,v);
            const t = len2 > 0 ? clamp(dot(w,v)/len2,0,1) : 0;
            const diff = minus(w,times(v,t));
            const dist = distance[i] + t*(distance[i+1]-distance[i]);
            const r = tolerance + s.radius(dist/distance[count]);
            if (dot(diff,diff) <= r*r) return true;
        }
        return false;
    }
}
