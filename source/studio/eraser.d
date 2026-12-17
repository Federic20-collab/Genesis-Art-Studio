// SPDX-License-Identifier: 0BSD
module studio.eraser;

import studio.curves;
import studio.selection : labelWithId;
import studio.transform : Members, boundsOf;
import studio.view : Point, Page;

bool erasable(ref const Stroke s)
{
    return s.editable() && s.layerOpacity > 0 && !s.closed() &&
           s.style.paint.outline && s.style.paint.strokeOpacity > 0;
}

// A moving disk sweeps two end circles and the strip between them.
// On one sampled chord the stroke radius varies linearly. The overlap
// of these disks with the sweep is a single interval on that chord.
private struct Contact
{
    double lo = 1, hi = 0;

    void include(double a, double b)
    {
        if (b <= a) return;
        if (a < lo) lo = a;
        if (b > hi) hi = b;
    }

    private static double root(double a, double b, double c, double outside, double inside)
    {
        foreach (step; 0 .. 36)
        {
            const t = (outside+inside)*0.5;
            if ((a*t+b)*t+c < 0) inside = t;
            else outside = t;
        }
        return inside;
    }

    void circle(Point start, Point delta, double r, double dr)
    {
        const a = dot(delta,delta)-dr*dr;
        const b = 2*(dot(start,delta)-r*dr);
        const c = dot(start,start)-r*r;
        const atEnd = a+b+c;
        if (c < 0 && atEnd < 0) { include(0,1); return; }
        double inside = 0;
        if (atEnd < 0) inside = 1;
        else if (c >= 0)
        {
            if (a <= 0) return;
            inside = -b/(2*a);
            if (inside <= 0 || inside >= 1 || (a*inside+b)*inside+c >= 0) return;
        }
        include(c < 0 ? 0 : root(a,b,c,0,inside),
                atEnd < 0 ? 1 : root(a,b,c,1,inside));
    }

    // Intersect [a,b] with the portion where start + t*change > 0.
    private static bool positive(ref double a, ref double b, double start, double change)
    {
        if (change == 0) return start > 0;
        const t = -start/change;
        if (change > 0) { if (t > a) a = t; }
        else if (t < b) b = t;
        return a < b;
    }

    void strip(Point start, Point delta, double r, double dr, Point axis, double extent)
    {
        const x = dot(start,axis), dx = dot(delta,axis);
        const y = start.x*axis.y-start.y*axis.x;
        const dy = delta.x*axis.y-delta.y*axis.x;
        double a = 0, b = 1;
        if (positive(a,b,x,dx) && positive(a,b,extent-x,-dx) &&
            positive(a,b,r-y,dr-dy) && positive(a,b,r+y,dr+dy)) include(a,b);
    }
}

private struct Sweep
{
    Point a, b, axis;
    double radius, extent;

    this(Point start, Point end, int diameter)
    {
        a = start;
        b = end;
        radius = diameter*0.5;
        extent = length(minus(b,a));
        if (extent > 0) axis = times(minus(b,a),1/extent);
    }

    bool near(ref const Stroke s) const
    {
        const hull = boundsOf(s,true);
        const pad = radius+s.style.width*0.5;
        return !((a.x+pad < hull.left && b.x+pad < hull.left) ||
                 (a.x-pad > hull.right && b.x-pad > hull.right) ||
                 (a.y+pad < hull.top && b.y+pad < hull.top) ||
                 (a.y-pad > hull.bottom && b.y-pad > hull.bottom));
    }

    Contact hit(Point p, Point q, double r0, double r1) const
    {
        Contact interval;
        const d = minus(q,p), start = minus(p,a);
        interval.circle(start,d,radius+r0,r1-r0);
        if (extent > 0)
        {
            interval.circle(minus(p,b),d,radius+r0,r1-r0);
            interval.strip(start,d,radius+r0,r1-r0,axis,extent);
        }
        return interval;
    }
}

private Point mix(Point a, Point b, double t)
{
    if (t == 0) return a;
    if (t == 1) return b;
    return plus(times(a,1-t),times(b,t));
}

// de Casteljau with three parameters. Restricting the original cubic to
// [a,b] uses (a,a,a), (a,a,b), (a,b,b) and (b,b,b) as its control points.
private Point blossom(ref const Stroke s, double t, double u, double v)
{
    const p = mix(s.a,s.h1,t), q = mix(s.h1,s.h2,t), r = mix(s.h2,s.b,t);
    return mix(mix(p,q,u),mix(q,r,u),v);
}

// Retain both the cubic parameters and distances along the original
// centerline. Repeated passes never fit or resample a cut fragment.
private struct Piece
{
    int source;
    double a = 0, b = 1, from = 0, to = 1;

    bool extract(ref const Stroke s, ref Stroke dest, Page page) const
    {
        dest = s;
        if (a == 0 && b == 1) return true;
        dest.a = blossom(s,a,a,a);
        dest.h1 = blossom(s,a,a,b);
        dest.h2 = blossom(s,a,b,b);
        dest.b = blossom(s,b,b,b);
        if (!inPage(dest.a,page) || !inPage(dest.b,page)) return false;
        if (s.dynamics != Dynamics.init)
        {
            dest.dynamics.start = s.dynamics.position(from);
            dest.dynamics.end = s.dynamics.position(to);
            if (!dest.dynamics.valid()) return false;
        }
        if (!s.pressure.flat())
        {
            dest.pressure.start = s.pressure.position(from);
            dest.pressure.end = s.pressure.position(to);
            if (!dest.pressure.valid(false)) return false;
        }
        if (s.style.profile != Profile.even)
        {
            dest.taperFrom = s.taperAt(from);
            dest.taperTo = s.taperAt(to);
            if (!dest.validTaper()) return false;
        }
        return true;
    }
}

private struct Kept
{
    Piece[maxCurves] pieces = void;
    int count;

    bool add(Piece part)
    {
        if (count >= maxCurves) return false;
        pieces[count++] = part;
        return true;
    }
}

enum EraseError { none, capacity, boundary }

struct Eraser
{
    private Kept kept;
    private Samples samples, mask;
    EraseError error;
    bool changed;

    int count() const { return kept.count; }

    void start(int size)
    {
        error = EraseError.none;
        changed = false;
        kept.count = size;
        foreach (i; 0 .. size) kept.pieces[i] = Piece(i);
    }

    // A one-point gesture has coincident endpoints. Between pointer events
    // use the entire swept disk so a fast drag cannot skip a thin curve.
    void sweep(const(Stroke)[] items, Point a, Point b, int diameter, const(Members)* targets = null)
    {
        if (error != EraseError.none) return;
        const brush = Sweep(a,b,diameter);
        Kept next;
        int previous = -1;
        bool check;
        foreach (ref part; kept.pieces[0..kept.count])
        {
            auto s = &items[part.source];
            if (previous != part.source)
            {
                previous = part.source;
                const n = s.divisions(16);
                check = (!targets || targets.has(previous)) && erasable(*s) && brush.near(*s) &&
                        samples.sample(*s,(s.clipBase || s.layerMask != Mask.none) && n < 256 ? 256 : n);
            }
            if (!(check ? cut(*s,part,brush,next,items) : next.add(part)))
            {
                error = EraseError.capacity;
                return;
            }
        }
        kept.count = next.count;
        foreach (i; 0 .. next.count) kept.pieces[i] = next.pieces[i];
    }

    private bool cut(ref const Stroke s, Piece part, ref const Sweep brush, ref Kept next,
                     const(Stroke)[] scene)
    {
        const n = samples.count;
        const total = samples.distance[n];
        foreach (i; 0 .. n)
        {
            if (i+1 <= part.a*n) continue;
            if (i >= part.b*n) break;
            const from = samples.distance[i]/total, to = samples.distance[i+1]/total;
            const hit = brush.hit(samples.points[i],samples.points[i+1],s.radius(from),s.radius(to));
            if (hit.hi <= hit.lo) continue;
            const lo = (i+hit.lo)/n, hi = (i+hit.hi)/n;
            if (hi <= part.a || lo >= part.b) continue;
            if (s.clipBase || s.layerMask != Mask.none)
            {
                // Check the contacted span before cutting it. An empty or
                // hidden base protects the entire clipped curve.
                const t = (hit.lo+hit.hi)*0.5;
                const p = mix(samples.points[i],samples.points[i+1],t);
                if (!mask.maskAllows(scene,s,p,16) ||
                    (s.clipBase && !mask.coveredBy(scene,s.clipBase,p,s.radius(from+(to-from)*t),16))) continue;
            }
            changed = true;
            const left = from+(to-from)*hit.lo, right = from+(to-from)*hit.hi;
            if (lo > part.a && (left-part.from)*total > 1e-6 &&
                !next.add(Piece(part.source,part.a,lo,part.from,left))) return false;
            if (hi >= part.b) return true;
            part.a = hi;
            part.from = right;
        }
        return (part.a > 0 && (part.to-part.from)*total <= 1e-6) || next.add(part);
    }

    // First surviving piece keeps the ID and name. The others get fresh
    // IDs, skipping even objects fully removed by this same gesture.
    bool build(const(Stroke)[] items, Stroke[] dest, uint seed, out uint nextId, Page page = Page.init)
    {
        nextId = seed;
        if (error != EraseError.none || kept.count > dest.length) return false;
        int previous = -1;
        foreach (i, ref part; kept.pieces[0..kept.count])
        {
            auto source = &items[part.source];
            if (!part.extract(*source,dest[i],page))
            {
                error = EraseError.boundary;
                return false;
            }
            if (part.source != previous) { previous = part.source; continue; }
            for (;; ++seed)
            {
                if (!seed || seed == uint.max) seed = 1;
                bool taken;
                foreach (ref old; items) if (old.id == seed) { taken = true; break; }
                if (!taken) foreach (ref made; dest[0..i]) if (made.id == seed) { taken = true; break; }
                if (!taken) break;
            }
            labelWithId(source.label(),dest[i].name,seed);
            dest[i].id = seed++;
        }
        nextId = seed;
        return true;
    }
}
