// SPDX-License-Identifier: 0BSD
module studio.transform;

import core.math : sqrt, cos, sin;
import studio.curves;
import studio.view;

// Bound the actual curve by checking the extrema of each coordinate.
// A control hull is also useful when framing editable handles.
struct Bounds
{
    double left = double.max, right = -double.max, top = double.max, bottom = -double.max;

    Point center() const nothrow { return Point((left+right)*0.5,(top+bottom)*0.5); }
    double width() const nothrow { return right-left; }
    double height() const nothrow { return bottom-top; }

    bool frame(ref View v, double strokeWidth) const
    {
        if (!(left <= right && top <= bottom) || v.width <= 0 || v.height <= 0) return false;
        const pad = strokeWidth > 0 ? strokeWidth : 1;
        const horizontal = (v.width-84) / (width()+pad);
        const vertical = (v.height-84) / (height()+pad);
        v.center = center();
        v.zoom = clamp((horizontal < vertical ? horizontal : vertical)*v.pixelRatio, View.minZoom,View.maxZoom);
        v.fitted = false;
        return true;
    }

    void includePoint(Point p) nothrow
    {
        if (p.x < left) left = p.x;
        if (p.x > right) right = p.x;
        if (p.y < top) top = p.y;
        if (p.y > bottom) bottom = p.y;
    }

    private static void at(ref double lo, ref double hi, double p, double q, double r, double s, double t) nothrow
    {
        if (!(t > 0 && t < 1)) return;
        const u = 1-t;
        const v = p*u*u*u + 3*q*t*u*u + 3*r*t*t*u + s*t*t*t;
        if (v < lo) lo = v;
        if (v > hi) hi = v;
    }

    private static void extrema(ref double lo, ref double hi, double p, double q, double r, double s) nothrow
    {
        const a = (s-r)-2*(r-q)+(q-p);
        const b = 2*((r-q)-(q-p));
        const c = q-p;
        if (a == 0)
        {
            if (b != 0) at(lo,hi,p,q,r,s,-c/b);
            return;
        }
        const disc = b*b-4*a*c;
        if (disc < 0) return;
        const root = sqrt(disc);
        const n = -0.5*(b+(b < 0 ? -root : root));
        at(lo,hi,p,q,r,s,n/a);
        if (n != 0) at(lo,hi,p,q,r,s,c/n);
    }

    private void edge(Point p, Point q, Point r, Point s, bool hull) nothrow
    {
        includePoint(p);
        includePoint(s);
        if (hull) { includePoint(q); includePoint(r); return; }
        extrema(left,right,p.x,q.x,r.x,s.x);
        extrema(top,bottom,p.y,q.y,r.y,s.y);
    }
}

Bounds boundsOf(ref const Stroke s, bool hull = false) nothrow
{
    Bounds b;
    if (s.closed())
    {
        foreach (i; 0 .. s.loop.count)
        {
            const p = &s.loop.nodes[i], q = &s.loop.nodes[s.loop.next(i)];
            b.edge(p.anchor,p.outgoing,q.incoming,q.anchor,hull);
        }
    }
    else b.edge(s.a,s.h1,s.h2,s.b,hull);
    return b;
}

// Preserve the previously visible part of every path, including hidden
// rows and masks. Ink can already extend past the old page boundary.
bool fitsResize(ref const Stroke s, Page before, Page after, Point offset)
{
    if (after.width >= before.width && after.height >= before.height) return true;
    auto b = boundsOf(s);
    if (s.style.paint.outline)
    {
        const radius = s.style.width * 0.5;
        b.left -= radius;
        b.right += radius;
        b.top -= radius;
        b.bottom += radius;
        // A closed path can have projecting joins. Bound the intersection
        // of the two offset tangent lines, up to the renderer's miter limit.
        if (s.closed()) foreach (i; 0 .. s.loop.count)
        {
            const n = &s.loop.nodes[i];
            const prev = &s.loop.nodes[i ? i-1 : s.loop.count-1];
            const next = &s.loop.nodes[s.loop.next(i)];
            Point direction(Point first, Point second, Point third)
            {
                auto d = minus(first,n.anchor);
                if (d == Point.init) d = minus(second,n.anchor);
                if (d == Point.init) d = minus(third,n.anchor);
                const len = length(d);
                return len > 0 ? times(d,1/len) : Point.init;
            }
            const a = direction(n.incoming,prev.outgoing,prev.anchor);
            const c = direction(n.outgoing,next.incoming,next.anchor);
            const den = 1-dot(a,c);
            if (den <= 0.02 || a == Point.init || c == Point.init)
            {
                // Very acute or degenerate joins can differ between renderers.
                // Keep the full miter allowance around that corner.
                const guard = Point(10*radius,10*radius);
                b.includePoint(plus(n.anchor,guard));
                b.includePoint(minus(n.anchor,guard));
                continue;
            }
            const tip = times(minus(c,a),radius/den);
            const delta = Point(-tip.y,tip.x);
            b.includePoint(plus(n.anchor,delta));
            b.includePoint(minus(n.anchor,delta));
        }
    }
    return clamp(b.left,0,before.width)+offset.x >= -1e-9 &&
           clamp(b.top,0,before.height)+offset.y >= -1e-9 &&
           clamp(b.right,0,before.width)+offset.x <= after.width+1e-9 &&
           clamp(b.bottom,0,before.height)+offset.y <= after.height+1e-9;
}

private double magnitude(double x) nothrow { return x < 0 ? -x : x; }

// The origin follows a parent joint. The axis follows its child. Do
// all angle math in page pixels, with no scaling when a guide shortens.
bool rigidLimb(Page page, Point from, Point oldTip, Point to, Point newTip, out Mapping map)
{
    if (!page.valid) return false;
    const a = minus(oldTip,from), b = minus(newTip,to);
    const u = length(a), v = length(b);
    if (!(u >= 0.01 && v >= 0.01)) return false;
    map.page = page;
    map.pivot = from;
    map.offset = minus(to,from);
    const cross = a.x*b.y-a.y*b.x;
    const along = dot(a,b);
    // Keep unchanged and opposite collinear axes exact.
    if (!cross) map.cosine = along < 0 ? -1 : 1;
    else
    {
        map.cosine = along/(u*v);
        map.sine = cross/(u*v);
    }
    return true;
}

struct LimbReference
{
    int joint = -1;
    LimbMode mode;
    int transition = 50;
    Point root, tip;
    Members parts;
}

enum LimbMode : int { rigid, fit, bend }
immutable string[3] limbModeKeys = ["rigid","fit","bend"];
immutable wstring[3] limbModeNames = ["Rigid","Fit","Bend"];

// A fit changes only the longitudinal component. Bend transitions
// from parent translation to the fitted frame across a band at the joint.
struct LimbWarp
{
    Mapping rigid;
    LimbMode mode;
    Point along, target, root;
    double span, scale, band;

    bool configure(Page page, Point origin, Point tip, Point dest, Point end, LimbMode kind, int percent)
    {
        if (percent < 10 || percent > 100 || kind < 0 || kind > LimbMode.max ||
            !rigidLimb(page,origin,tip,dest,end,rigid)) return false;
        foreach (p; [origin,tip,dest,end])
            if (!(p.x >= 0 && p.y >= 0 && p.x <= page.width && p.y <= page.height)) return false;
        mode = kind;
        root = dest;
        span = length(minus(tip,origin));
        const reach = length(minus(end,dest));
        scale = reach/span;
        along = times(minus(tip,origin),1/span);
        target = times(minus(end,dest),1/reach);
        band = span*percent/200;
        return mode == LimbMode.rigid || (scale >= 0.125 && scale <= 8 &&
               (mode != LimbMode.bend || rigid.cosine > -0.94));
    }

    private Point fit(Point local) const
    {
        const d = dot(local,along)*scale;
        const w = along.x*local.y-along.y*local.x;
        return Point(target.x*d-target.y*w,target.y*d+target.x*w);
    }

    private double weight(double x) const
    {
        if (mode == LimbMode.fit || x >= band) return 1;
        if (x <= -band) return 0;
        const u = (x+band)/(2*band);
        return u*u*(3-2*u);
    }

    Point map(Point p) const
    {
        if (mode == LimbMode.rigid) return rigid.map(p);
        const local = minus(p,rigid.pivot);
        const t = weight(dot(local,along));
        return plus(root,plus(times(local,1-t),times(fit(local),t)));
    }

    // Transport each handle with the derivative at its anchor. Mapping
    // a distant control as a separate point would twist a smooth join.
    Point control(Point anchor, Point handle) const
    {
        if (mode != LimbMode.bend) return map(handle);
        const p = minus(anchor,rigid.pivot), v = minus(handle,anchor);
        const x = dot(p,along), t = weight(x);
        const u = (x+band)/(2*band);
        const change = u > 0 && u < 1 ? 3*u*(1-u)*dot(v,along)/band : 0;
        const tangent = plus(plus(times(v,1-t),times(fit(v),t)),times(minus(fit(p),p),change));
        return plus(map(anchor),tangent);
    }

    bool apply(ref const Stroke original, ref Stroke dest) const
    {
        if (mode == LimbMode.rigid) return rigid.apply(original,dest);
        if (!original.editable()) return false;
        Stroke s = original;
        bool anchor(ref Point p)
        {
            p = map(p);
            if (!(p.x >= -1e-9 && p.x <= rigid.page.width+1e-9 &&
                  p.y >= -1e-9 && p.y <= rigid.page.height+1e-9)) return false;
            p = onPage(p,rigid.page);
            return true;
        }
        bool handle(ref Point p, Point a)
        {
            p = control(a,p);
            return magnitude(p.x) <= 1e8 && magnitude(p.y) <= 1e8;
        }
        if (s.closed())
        {
            foreach (ref n; s.loop.nodes[0 .. s.loop.count])
                if (!handle(n.incoming,n.anchor) || !handle(n.outgoing,n.anchor) || !anchor(n.anchor)) return false;
            if (s.gradient.active())
            {
                s.gradient.start = map(s.gradient.start);
                s.gradient.end = map(s.gradient.end);
                if (!s.gradient.valid()) return false;
            }
        }
        else if (!handle(s.h1,s.a) || !handle(s.h2,s.b) || !anchor(s.a) || !anchor(s.b)) return false;
        dest = s;
        return true;
    }
}

struct Mapping
{
    Point pivot;
    double sx = 1, sy = 1;
    double cosine = 1, sine = 0;
    Point offset;

    Page page;

    void snapAngle(double c, double s)
    {
        // Choose the closest multiple of 15 degrees on the unit circle.
        double best = -double.max;
        foreach (step; 0 .. 24)
        {
            Mapping sample;
            sample.angle(step*15);
            const score = sample.cosine*c + sample.sine*s;
            if (score > best)
            {
                best = score;
                cosine = sample.cosine;
                sine = sample.sine;
            }
        }
    }

    void angle(double degrees) nothrow
    {
        // Exact quarter turns avoid adding tiny residuals at the page edges.
        if (!(degrees >= -3600 && degrees <= 3600)) { cosine = double.nan; sine = double.nan; return; }
        while (degrees < 0) degrees += 360;
        while (degrees >= 360) degrees -= 360;
        if (degrees == 0) { cosine = 1; sine = 0; }
        else if (degrees == 90) { cosine = 0; sine = 1; }
        else if (degrees == 180) { cosine = -1; sine = 0; }
        else if (degrees == 270) { cosine = 0; sine = -1; }
        else
        {
            const rad = degrees * (3.14159265358979323846L/180);
            cosine = cast(double)cos(rad);
            sine = cast(double)sin(rad);
        }
    }

    Point map(Point p) const nothrow
    {
        if (cosine == 1 && sine == 0)
        {
            // Keep an untouched axis exact even with a distant pivot.
            return Point(sx == 1 ? p.x+offset.x : pivot.x+offset.x+(p.x-pivot.x)*sx,
                         sy == 1 ? p.y+offset.y : pivot.y+offset.y+(p.y-pivot.y)*sy);
        }
        const x = (p.x-pivot.x)*sx, y = (p.y-pivot.y)*sy;
        return Point(pivot.x+offset.x+(x*cosine-y*sine),pivot.y+offset.y+(x*sine+y*cosine));
    }

    // Use identical edge tolerance for cursor previews and final anchors.
    bool fits(Point p) const { return anchor(p); }

    private bool anchor(ref Point p) const nothrow
    {
        p = map(p);
        if (!(p.x >= -1e-9 && p.x <= page.width+1e-9 &&
              p.y >= -1e-9 && p.y <= page.height+1e-9)) return false;
        p = onPage(p,page);
        return true;
    }

    private bool control(ref Point p) const nothrow
    {
        p = map(p);
        return magnitude(p.x) <= 1e8 && magnitude(p.y) <= 1e8;
    }

    // Validate the entire candidate before modifying any object in place.
    bool apply(ref const Stroke source, ref Stroke dest) const nothrow
    {
        if (!(magnitude(sx) >= 0.001 && magnitude(sx) <= 64 &&
              magnitude(sy) >= 0.001 && magnitude(sy) <= 64)) return false;
        return mapStroke(source,dest);
    }

    private bool mapStroke(ref const Stroke source, ref Stroke dest) const nothrow
    {
        if (source.frozen()) return false;
        Stroke item = source;
        if (item.closed())
        {
            if (item.gradient.active())
            {
                item.gradient.start = map(item.gradient.start);
                item.gradient.end = map(item.gradient.end);
                if (!item.gradient.valid()) return false;
            }
            foreach (i; 0 .. item.loop.count)
            {
                auto n = &item.loop.nodes[i];
                if (!anchor(n.anchor) || !control(n.incoming) || !control(n.outgoing)) return false;
            }
        }
        else if (!anchor(item.a) || !anchor(item.b) || !control(item.h1) || !control(item.h2)) return false;
        dest = item;
        return true;
    }
}

// Fit the whole page, including its margins. The two valid page sizes
// bound this scale independently of the interactive transform limits.
struct CanvasFit
{
    private Mapping mapping;
    private PageFit fit;

    this(Page before, Page after, ResizeAnchor anchor)
    {
        fit = PageFit(before,after,anchor);
        mapping.page = after;
        mapping.sx = mapping.sy = fit.scale();
        mapping.offset = fit.offset;
    }

    float width(ref const Stroke s) const
    {
        if (!s.style.paint.outline) return s.style.width;
        // Round once in half-pixel units. Exact quarter-pixel ties go up.
        const units = cast(int)(s.style.width*2);
        const scaled = (units*fit.numerator + fit.denominator/2)/fit.denominator;
        return scaled < 1 ? minWidth : scaled*0.5f;
    }

    bool apply(ref const Stroke source, ref Stroke dest) const
    {
        const w = width(source);
        if (w > maxWidth || !mapping.mapStroke(source,dest)) return false;
        dest.style.width = w;
        return true;
    }
}

// The membership mask belongs to one fixed drawing order. Make a new
// mask after changing the object order or accepting a different revision.
struct Members
{
    private bool[maxCurves] flags;
    int count;

    bool has(int i) const nothrow { return i >= 0 && i < maxCurves && flags[i]; }

    bool add(int i)
    {
        if (i < 0 || i >= maxCurves || flags[i]) return false;
        flags[i] = true;
        ++count;
        return true;
    }

    bool remove(int i)
    {
        if (!has(i)) return false;
        flags[i] = false;
        --count;
        return true;
    }

    Bounds bounds(const(Stroke)[] items, bool hull = false) const
    {
        Bounds result;
        foreach (i, ref s; items)
        {
            if (!flags[i]) continue;
            const b = boundsOf(s,hull);
            result.includePoint(Point(b.left,b.top));
            result.includePoint(Point(b.right,b.bottom));
        }
        return result;
    }

    // A validation pass permits in-place application and prevents a
    // partially updated drawing when the last part would leave the page.
    bool apply(const(Stroke)[] items, Stroke[] dest, Mapping m) const nothrow
    {
        if (!count || items.length > maxCurves || items.length != dest.length) return false;
        int valid;
        Stroke scratch;
        foreach (i, ref s; items) if (flags[i])
        {
            if (!m.apply(s,scratch)) return false;
            ++valid;
        }
        if (valid != count) return false;
        foreach (i, ref s; items)
        {
            if (flags[i]) m.apply(s,dest[i]);
            else dest[i] = s;
        }
        return true;
    }
}

// A clipped row and its base, and a mask and its target, must
// travel together. Never silently include unselected objects.
bool limbScope(const(Stroke)[] items, ref const Members parts)
{
    int used;
    foreach (i, ref s; items)
    {
        const selected = parts.has(cast(int)i);
        if (selected)
        {
            if (!s.editable()) return false;
            ++used;
        }
        if (!s.maskFor && !s.clipBase) continue;
        foreach (j, ref other; items)
            if ((other.layer == s.maskFor || other.layer == s.clipBase || other.layer == s.layer) &&
                 selected != parts.has(cast(int)j)) return false;
    }
    return used && used == parts.count;
}

enum ObjectAlignment { none, left, centerX, right, top, centerY, bottom, center }
enum AlignResult { invalid, outside, unchanged, moved, crowded, degenerate }
enum SizeMatch { none, width, height, both }

// A missing dimension follows the entered one at the original aspect ratio.
// With both dimensions set, scale each axis independently about the same pivot.
struct SelectionSize
{
    int width, height;

    AlignResult plan(Bounds bounds, Page page, out Mapping m) const nothrow
    {
        if (width < 0 || height < 0 || width > maxPageEdge || height > maxPageEdge ||
            (!width && !height)) return AlignResult.invalid;
        const w = bounds.width(), h = bounds.height();
        if ((width && w <= 1e-9) || (height && h <= 1e-9)) return AlignResult.degenerate;
        m.page = page;
        m.pivot = bounds.center();
        if (width && magnitude(width-w) > 1e-9) m.sx = width/w;
        if (height && magnitude(height-h) > 1e-9) m.sy = height/h;
        if (!width) m.sx = m.sy;
        if (!height) m.sy = m.sx;
        return m.sx == 1 && m.sy == 1 ? AlignResult.unchanged : AlignResult.moved;
    }

    AlignResult apply(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                      Bounds bounds, Page page) const nothrow
    {
        if (!parts.count || items.length > maxCurves || items.length != dest.length)
            return AlignResult.invalid;
        foreach (i, ref s; items)
            if (parts.has(cast(int)i) && (!s.editable() || s.maskFor)) return AlignResult.invalid;
        Mapping m;
        const status = plan(bounds,page,m);
        if (status != AlignResult.moved && status != AlignResult.unchanged) return status;
        return parts.apply(items,dest,m) ? status : AlignResult.outside;
    }
}

// Match actual path extents independently, preserving each path's center.
// A flat path can still be resized along its nonzero axis.
AlignResult matchObjectSizes(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                             int reference, SizeMatch dimensions, Page page)
{
    if (items.length != dest.length || items.length > maxCurves || parts.count < 2 ||
        !parts.has(reference) || reference >= items.length ||
        dimensions <= SizeMatch.none || dimensions > SizeMatch.max) return AlignResult.invalid;
    const fixed = boundsOf(items[reference]);
    const width = dimensions != SizeMatch.height;
    const height = dimensions != SizeMatch.width;
    if ((width && fixed.width() <= 1e-9) || (height && fixed.height() <= 1e-9))
        return AlignResult.degenerate;
    // Only selected non-reference rows have plans. Initialize those individually
    // so the freestanding build needs no runtime array initializer.
    Mapping[maxCurves] plans = void;
    Stroke scratch;
    bool changed;
    int seen;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
    {
        if (!s.editable() || s.maskFor) return AlignResult.invalid;
        ++seen;
        const b = boundsOf(s);
        if ((width && b.width() <= 1e-9) || (height && b.height() <= 1e-9))
            return AlignResult.degenerate;
        if (i == reference) continue;
        auto m = &plans[i];
        *m = Mapping.init;
        m.page = page;
        m.pivot = b.center();
        if (width && magnitude(fixed.width()-b.width()) > 1e-9) m.sx = fixed.width()/b.width();
        if (height && magnitude(fixed.height()-b.height()) > 1e-9) m.sy = fixed.height()/b.height();
        if (m.sx == 1 && m.sy == 1) continue;
        if (!m.apply(s,scratch)) return AlignResult.outside;
        changed = true;
    }
    if (seen != parts.count) return AlignResult.invalid;
    foreach (i, ref s; items)
    {
        if (!parts.has(cast(int)i) || i == reference) dest[i] = s;
        else
        {
            const m = &plans[i];
            if (m.sx == 1 && m.sy == 1) dest[i] = s;
            else m.apply(s,dest[i]);
        }
    }
    return changed ? AlignResult.moved : AlignResult.unchanged;
}

// Measure each path separately, using extrema of the actual cubics. The
// reference never moves. No target is touched until all translations fit.
AlignResult alignObjects(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                         int reference, ObjectAlignment target, Page page)
{
    if (items.length != dest.length || items.length > maxCurves || parts.count < 2 ||
        !parts.has(reference) || reference >= items.length ||
        target <= ObjectAlignment.none || target > ObjectAlignment.max) return AlignResult.invalid;
    const fixed = boundsOf(items[reference]);
    Point[maxCurves] offsets;
    foreach (i, ref s; items)
    {
        if (!parts.has(cast(int)i) || i == reference) continue;
        const b = boundsOf(s);
        final switch (target)
        {
            case ObjectAlignment.left: offsets[i].x = fixed.left-b.left; break;
            case ObjectAlignment.centerX: offsets[i].x = fixed.center().x-b.center().x; break;
            case ObjectAlignment.right: offsets[i].x = fixed.right-b.right; break;
            case ObjectAlignment.top: offsets[i].y = fixed.top-b.top; break;
            case ObjectAlignment.centerY: offsets[i].y = fixed.center().y-b.center().y; break;
            case ObjectAlignment.bottom: offsets[i].y = fixed.bottom-b.bottom; break;
            case ObjectAlignment.center: offsets[i] = minus(fixed.center(),b.center()); break;
            case ObjectAlignment.none: return AlignResult.invalid;
        }
    }
    return moveObjects(items,dest,parts,offsets[],page);
}

enum ObjectSpacing { none, horizontal, vertical, horizontalGaps, verticalGaps }

AlignResult distributeObjects(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                              ObjectSpacing axis, Page page)
{
    if (items.length != dest.length || items.length > maxCurves || parts.count < 3 ||
        axis <= ObjectSpacing.none || axis > ObjectSpacing.max) return AlignResult.invalid;
    const gaps = axis == ObjectSpacing.horizontalGaps || axis == ObjectSpacing.verticalGaps;
    const horizontal = axis == ObjectSpacing.horizontal || axis == ObjectSpacing.horizontalGaps;
    // The drawing order breaks ties between coincident centers. Only the
    // temporary index list is sorted, never the objects in the document.
    struct Position { double coordinate, extent; size_t index; }
    Position[maxCurves] order = void;
    int count;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
    {
        if (!s.editable() || s.maskFor) return AlignResult.invalid;
        const bounds = boundsOf(s);
        const value = horizontal ? bounds.center().x : bounds.center().y;
        int j = count++;
        while (j > 0 && order[j-1].coordinate > value)
        {
            order[j] = order[j-1];
            --j;
        }
        order[j] = Position(value,horizontal ? bounds.width() : bounds.height(),i);
    }
    if (count != parts.count) return AlignResult.invalid;
    const start = order[0].coordinate;
    const span = order[count-1].coordinate-start;
    // The available interval begins after the first path and ends before
    // the last. Reserve every interior width before dividing the free space.
    double free = span;
    double occupied = 0;
    if (gaps)
    {
        occupied = order[0].extent/2;
        free -= occupied+order[count-1].extent/2;
        foreach (i; 1 .. count-1) free -= order[i].extent;
        if (free < -1e-9) return AlignResult.crowded;
        if (free < 0) free = 0;
    }
    Point[maxCurves] offsets;
    foreach (i; 1 .. count-1)
    {
        const target = start+free*i/(count-1)+(gaps ? occupied+order[i].extent/2 : 0);
        const delta = target-order[i].coordinate;
        if (gaps) occupied += order[i].extent;
        if (horizontal) offsets[order[i].index].x = delta;
        else offsets[order[i].index].y = delta;
    }
    return moveObjects(items,dest,parts,offsets[],page);
}

private AlignResult moveObjects(const(Stroke)[] items, Stroke[] dest, ref const Members parts,
                                Point[] offsets, Page page)
{
    Mapping m;
    m.page = page;
    Stroke scratch;
    bool changed;
    int seen;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
    {
        if (!s.editable() || s.maskFor) return AlignResult.invalid;
        ++seen;
        auto delta = offsets[i];
        // Ignore noise from evaluating the same extrema after translation.
        if (magnitude(delta.x) < 1e-9) delta.x = 0;
        if (magnitude(delta.y) < 1e-9) delta.y = 0;
        offsets[i] = delta;
        if (delta == Point.init) continue;
        m.offset = delta;
        if (!m.apply(s,scratch)) return AlignResult.outside;
        changed = true;
    }
    if (seen != parts.count) return AlignResult.invalid;
    foreach (i, ref s; items)
    {
        if (!parts.has(cast(int)i) || offsets[i] == Point.init)
            dest[i] = s;
        else
        {
            m.offset = offsets[i];
            m.apply(s,dest[i]);
        }
    }
    return changed ? AlignResult.moved : AlignResult.unchanged;
}

enum FigureTarget { none, front, side, back, threeQuarter, top, shoulders, waist, hips, knees, ground,
                    eyes, nose, mouth, leftEye, rightEye }

static assert(guideNames.length == FigureTarget.rightEye);

// A negative coordinate means this target is unavailable on the sheet.
double guideCoordinate(Page page, ref const FigureGuides g, ref const Landmarks marks, FigureTarget target,
                       FaceGuides face = FaceGuides.init)
{
    if (!page.valid() || !g.valid() || !marks.valid() ||
        target < FigureTarget.front || target > FigureTarget.rightEye) return -1;
    if (target >= FigureTarget.leftEye)
        return face.valid() ? face.eyeX(page,g,target == FigureTarget.rightEye) : -1;
    if (target >= FigureTarget.eyes)
        return face.valid() ? face.level(page,g,target-FigureTarget.eyes) : -1;
    if (target <= FigureTarget.threeQuarter)
    {
        const col = target-FigureTarget.front;
        return col < g.columns ? g.axis(page,col) : -1;
    }
    if (target == FigureTarget.top) return g.level(page,0);
    if (target == FigureTarget.ground) return g.level(page,g.halves);
    return marks.level(page,g,target-FigureTarget.shoulders);
}

// Measure path extrema, independent of stroke thickness, zoom and PNG rounding.
// Return a zero offset when the selection already meets the requested guide.
bool guideOffset(Bounds box, Page page, ref const FigureGuides g, ref const Landmarks marks,
                 FigureTarget target, out Point offset, FaceGuides face = FaceGuides.init)
{
    const position = guideCoordinate(page,g,marks,target,face);
    if (position < 0 || !(box.left <= box.right && box.top <= box.bottom)) return false;
    const horizontal = target <= FigureTarget.threeQuarter || target >= FigureTarget.leftEye;
    const delta = position-(horizontal ? box.center().x : target == FigureTarget.top ? box.top :
                            target == FigureTarget.ground ? box.bottom : box.center().y);
    if (!(delta >= -double.max && delta <= double.max)) return false;
    if (magnitude(delta) > 1e-9) offset = horizontal ? Point(delta,0) : Point(0,delta);
    return true;
}

// Project onto the nearest 15-degree ray and shorten along that ray
// at the page edge. Clamping the two axes separately would skew it.
Point angleEndpoint(Point start, Point cursor, Page page)
{
    const d = minus(cursor,start);
    Mapping direction;
    direction.snapAngle(d.x,d.y);
    const unit = Point(direction.cosine,direction.sine);
    double span = dot(d,unit);
    void limit(double p, double step, double edge)
    {
        if (step == 0) return;
        const remaining = ((step < 0 ? 0 : edge)-p)/step;
        if (remaining < span) span = remaining;
    }
    limit(start.x,unit.x,page.width);
    limit(start.y,unit.y,page.height);
    return onPage(plus(start,times(unit,span)),page);
}

enum Grip { none, body, rotate, nw, n, ne, e, se, s, sw, w }

private int horizontal(Grip g)
{
    return g == Grip.nw || g == Grip.w || g == Grip.sw ? -1 :
           g == Grip.ne || g == Grip.e || g == Grip.se ? 1 : 0;
}

private int vertical(Grip g)
{
    return g == Grip.nw || g == Grip.n || g == Grip.ne ? -1 :
           g == Grip.sw || g == Grip.s || g == Grip.se ? 1 : 0;
}

// Frame positions are in viewport DIPs. A minimum screen size keeps
// straight lines and tiny details usable without changing the model.
struct TransformFrame
{
    Point center, u, v;
    double rx = 0, ry = 0;
    bool flatX, flatY;

    Point handle(Grip g) const
    {
        const x = horizontal(g)*rx;
        const y = g == Grip.rotate ? -ry-25 : vertical(g)*ry;
        return plus(plus(center,times(u,x)),times(v,y));
    }

    bool enabled(Grip g) const
    {
        return !(flatX && (g == Grip.e || g == Grip.w)) &&
               !(flatY && (g == Grip.n || g == Grip.s));
    }

    Grip hit(Point p) const
    {
        foreach (i; cast(int)Grip.rotate .. cast(int)Grip.max+1)
        {
            const g = cast(Grip)i;
            if (enabled(g) && length(minus(p,handle(g))) <= 8) return g;
        }
        const d = minus(p,center);
        if (magnitude(dot(d,u)) <= rx && magnitude(dot(d,v)) <= ry) return Grip.body;
        return Grip.none;
    }
}

TransformFrame makeFrame(ref const View view, ref const Stroke s, Bounds b, Mapping m = Mapping.init)
{
    return makeFrame(view,s.style.paint.outline ? s.style.width : 0,b,m);
}

TransformFrame makeFrame(ref const View view, float width, Bounds b, Mapping m = Mapping.init)
{
    const pad = 8.0+width*view.scale()/2;
    const x = b.width()*magnitude(m.sx)*view.scale()/2+pad;
    const y = b.height()*magnitude(m.sy)*view.scale()/2+pad;
    return TransformFrame(view.screen(m.map(b.center())),Point(m.cosine,m.sine),Point(-m.sine,m.cosine),
                          x < 21 ? 21 : x,y < 21 ? 21 : y,b.width() < 1e-8,b.height() < 1e-8);
}

struct TransformDrag
{
    Grip grip;
    Bounds bounds;
    Mapping mapping;
    bool rejected;
    Point start;

    void begin(Grip g, Point p, Bounds box, Page page = Page.init)
    {
        grip = g;
        start = p;
        rejected = false;
        bounds = box;
        mapping = Mapping.init;
        mapping.page = page;
        mapping.pivot = bounds.center();
        if (g != Grip.rotate)
        {
            mapping.pivot.x -= horizontal(g)*bounds.width()/2;
            mapping.pivot.y -= vertical(g)*bounds.height()/2;
        }
    }

    private bool rotate(ref Mapping m, Point p, bool snap) const
    {
        const a = minus(start,m.pivot), b = minus(p,m.pivot);
        const denominator = length(a)*length(b);
        if (denominator < 1e-12) return false;
        const c = dot(a,b)/denominator, s = (a.x*b.y-a.y*b.x)/denominator;
        if (!snap)
        {
            m.cosine = c;
            m.sine = s;
            return true;
        }
        m.snapAngle(c,s);
        return true;
    }

    private void scale(ref Mapping m, Point p, bool uniform) const
    {
        const delta = minus(p,start);
        const w = horizontal(grip)*bounds.width(), h = vertical(grip)*bounds.height();
        const wide = magnitude(w) > 1e-8, tall = magnitude(h) > 1e-8;
        if (uniform && (wide || tall))
            m.sx = m.sy = 1+dot(delta,Point(w,h))/(w*w+h*h);
        else
        {
            if (wide) m.sx = 1+delta.x/w;
            if (tall) m.sy = 1+delta.y/h;
        }
    }

    void update(const(Stroke)[] original, Stroke[] dest, ref const Members members, Point p, bool shift)
    {
        Mapping next;
        next.page = mapping.page;
        next.pivot = mapping.pivot;
        rejected = true;
        if (p != start)
        {
            if (grip == Grip.rotate)
            {
                if (!rotate(next,p,shift)) return;
            }
            else
            {
                scale(next,p,shift);
                if (next.sx <= 0 || next.sy <= 0) return;
            }
        }
        if (!members.apply(original,dest,next)) return;
        mapping = next;
        rejected = false;
    }
}
