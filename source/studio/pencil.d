// SPDX-License-Identifier: 0BSD
module studio.pencil;

import studio.curves;
import studio.selection : labelWithId, freshCoat;
import studio.view : Point, Sheet, Page;
import studio.transform : Mapping;
import studio.mirror : MirrorAxis;

enum Stabilizer { off, low, high, adaptive }

// A zero sector count selects reflection. All copies derive from the
// original geometry, so rounding cannot accumulate around the circle.
struct PencilGuide
{
    enum minSectors = 2, maxSectors = 16, defaultSectors = 6;
    enum minKaleidoscope = 4, defaultKaleidoscope = 8;
    MirrorAxis axis;
    int sectors;
    Point pivot = Sheet.middle;
    bool kaleidoscope;

    bool valid() const
    {
        if (kaleidoscope && (sectors < minKaleidoscope || sectors % 2)) return false;
        if (!sectors) return axis.position >= 0 && axis.position <= axis.extent();
        return sectors >= minSectors && sectors <= maxSectors && inPage(pivot,axis.page);
    }

    int instances() const { return sectors ? sectors : 2; }

    Mapping rotation(int index) const
    {
        Mapping m;
        m.page = axis.page;
        m.pivot = pivot;
        m.angle(360.0*index/sectors);
        return m;
    }

    Mapping mapping(int index) const
    {
        if (!sectors) return axis.reflection();
        if (!kaleidoscope || !(index % 2)) return rotation(index);
        // Measure clockwise from the upward ray. Reflect about the vertical
        // through the pivot, then rotate by twice the mirror line's angle.
        auto m = rotation(index+1);
        m.sx = -1;
        return m;
    }

    // If any reflection fixes every control point, every reflected copy
    // coincides with a rotation. Keep the rotations in their original order.
    int copyStep(const(Stroke)[] original) const
    {
        if (sectors && !kaleidoscope) return 1;
        for (int i = 1; i < instances(); i += 2)
        {
            const reflection = mapping(i);
            bool same = true;
            foreach (ref s; original)
            {
                foreach (p; [s.a,s.h1,s.h2,s.b])
                    if (length(minus(reflection.map(p),p)) > 1e-8) { same = false; break; }
                if (!same) break;
            }
            if (same) return 2;
        }
        return 1;
    }
}

// Integrate the polyline by distance, including the fractional edge at the
// window boundary. Each cursor advances only forward, even near the ends.
private struct DistanceIntegral
{
    size_t index;
    Point area;

    Point through(double end, const(Point)[] points, const(double)[] distance)
    {
        while (index+1 < points.length && distance[index+1] <= end)
        {
            const step = distance[index+1]-distance[index];
            area = plus(area,times(plus(points[index],points[index+1]),step*0.5));
            ++index;
        }
        if (index+1 == points.length || end <= distance[index]) return area;
        const step = end-distance[index];
        const fraction = step/(distance[index+1]-distance[index]);
        const half = plus(points[index],times(minus(points[index+1],points[index]),fraction*0.5));
        return plus(area,times(half,step));
    }
}

// Average over equal distances on either side. The window shrinks near
// both ends, keeping the pointer exactly on the latest preview endpoint.
private void stabilize(const(Point)[] points, const(double)[] distance,
                       double radius, Point[] dest, Page page, const(uint)[] stamps)
{
    DistanceIntegral left, right;
    double previous;
    const total = distance[$-1];
    dest[0] = points[0];
    dest[$-1] = points[$-1];
    foreach (i; 1 .. points.length-1)
    {
        const d = distance[i];
        double span = radius;
        if (stamps.length)
        {
            // A fast sweep needs less filtering than a slow, careful trace.
            // Keep both integration cursors monotone even across a pause.
            const elapsed = stamps[i+1]-stamps[i-1];
            const ms = elapsed && elapsed <= 2000 ? elapsed : 16u;
            const speed = (distance[i+1]-distance[i-1])*24/(ms*radius);
            const delta = d-distance[i-1];
            span = clamp(radius*(0.2+0.8/(1+speed*2)),previous-delta,previous+delta);
        }
        if (d < span) span = d;
        if (total-d < span) span = total-d;
        previous = span;
        // Leave isolated corners drawn with two long edges intact.
        if (span < 1e-6 || (d-distance[i-1] >= radius && distance[i+1]-d >= radius))
        {
            dest[i] = points[i];
            continue;
        }
        const a = left.through(d-span,points,distance);
        const b = right.through(d+span,points,distance);
        dest[i] = onPage(times(minus(b,a),0.5/span),page);
    }
}

// Keep pressure paired with its position. Preserve both ends when a
// long drag fills the buffer, then sample the rest at the coarser spacing.
struct PencilTrace
{
    enum capacity = 1024;
    enum maxPieces = 128;
    enum outsideGuide = -2;
    private Point[capacity] samples = void;
    private ubyte[capacity] force = void;
    private uint[capacity] stamps = void;
    private bool adaptive;
    private double spacing = 0;
    private double radius = 0;
    int count;

    private Page page;

    void start(Point first, double gap, Stabilizer setting = Stabilizer.off, double scale = 1, ubyte level = 100,
               Page canvas = Page.init, uint ms = 0)
    {
        adaptive = setting == Stabilizer.adaptive;
        stamps[0] = ms;
        page = canvas;
        samples[0] = first;
        force[0] = level;
        count = 1;
        spacing = gap;
        // Manual distances are screen DIPs. Live uses document pixels.
        radius = setting == Stabilizer.off ? 0 : (setting == Stabilizer.low ? 10.0 : 24.0)/scale;
    }

    bool append(Point p, ubyte level = 100, uint ms = 0)
    {
        if (!count || !inPage(p,page) || !level || level > 100) return false;
        if (p == samples[count-1])
        {
            if (level == force[count-1]) return false;
            force[count-1] = level;
            return true;
        }
        if (count > 1 && length(minus(samples[count-1],samples[count-2])) < spacing)
        {
            if (p == samples[count-2]) --count;
            else { samples[count-1] = p; stamps[count-1] = ms; }
            force[count-1] = level;
            return true;
        }
        if (count == capacity)
        {
            foreach (i; 1 .. capacity/2)
            {
                samples[i] = samples[2*i];
                force[i] = force[2*i];
                stamps[i] = stamps[2*i];
            }
            force[capacity/2] = force[capacity-1];
            stamps[capacity/2] = stamps[capacity-1];
            samples[capacity/2] = samples[capacity-1];
            count = capacity/2+1;
            spacing *= 2;
        }
        force[count] = level;
        stamps[count] = ms;
        samples[count++] = p;
        return true;
    }

    // Only the unused end of a private candidate is written. Return the
    // total pieces, zero for a tap, -1 for a limit or -2 for a copy
    // outside the page. A failed preview never consumes an ID.
    int fit(Stroke[] drawing, int base, Style pen, double tolerance, uint seed, out uint nextId,
            Pressure brush = Pressure.init, const(PencilGuide)* symmetry = null,
            Dynamics dynamics = Dynamics.init) const
    {
        nextId = seed;
        if (count < 2) return 0;
        if (base < 0 || base > drawing.length || drawing.length > maxCurves ||
            !inPage(samples[0],page) || !(tolerance > 0 && tolerance <= 100)) return -1;
        if (symmetry)
        {
            if (!symmetry.valid()) return outsideGuide;
            foreach (index; 1 .. symmetry.instances())
            {
                const mapping = symmetry.mapping(index);
                foreach (p; samples[0..count])
                    if (!mapping.fits(p)) return outsideGuide;
            }
        }
        Fitter f;
        f.page = page;
        if (!force[0] || force[0] > 100 || !brush.valid(false)) return -1;
        f.force = force[0..count];
        if (!dynamics.valid() || dynamics.start != 0 || dynamics.end != 1) return -1;
        f.dynamics = dynamics;
        f.brush = brush;
        f.points = samples[0..count];
        f.output = drawing[base..$];
        f.limit = tolerance*tolerance;
        if (f.measure() < 0.01) return 0;
        // Always start from the captured samples, never a previous preview.
        Point[capacity] filtered = void;
        if (radius > 0 && count > 2)
        {
            stabilize(f.points,f.distance[0..count],radius,filtered[0..count],page,adaptive ? stamps[0..count] : null);
            f.points = filtered[0..count];
            if (f.measure() < 0.01) return 0;
        }
        if (!f.fitSpan(0,count-1,0)) return -1;
        if (!f.used) return 0;

        // Fit once. Every sector shares one coat, even across the center.
        int total = f.used;
        if (symmetry)
        {
            const step = symmetry.copyStep(f.output[0..f.used]);
            const copies = symmetry.instances()/step;
            total = f.used*copies;
            if (total > f.output.length) return -1;
            foreach (index; 1 .. copies)
            {
                const mapping = symmetry.mapping(index*step);
                foreach (i; 0 .. f.used)
                    if (!mapping.apply(f.output[i],f.output[index*f.used+i])) return outsideGuide;
            }
        }
        ObjectName group = 0;
        const coat = total > 1 ? freshCoat(drawing[0..base]) : 0;
        pen.paint.outline = true;
        foreach (i; 0 .. total)
        {
            auto s = &drawing[base+i];
            // IDs can wrap in an externally edited project. A matching group
            // name also needs to be skipped, even if its old ID was removed.
            for (;; ++seed)
            {
                if (!seed || seed == uint.max) seed = 1;
                if (!i && total > 1) labelWithId("Pencil"w,group,seed);
                bool taken;
                foreach (ref other; drawing[0..base+i])
                    if (other.id == seed || (!i && total > 1 && other.group == group))
                    {
                        taken = true;
                        break;
                    }
                if (!taken) break;
            }
            s.id = seed++;
            s.group = group;
            s.coat = coat;
            labelWithId("Pencil"w,s.name,s.id);
            s.style = pen;
            // Keep the full width at internal joins. Only the two outside
            // ends inherit taper from the pen.
            if (f.used > 1)
            {
                const piece = i % f.used;
                const a = !piece && (pen.profile == Profile.both || pen.profile == Profile.start);
                const b = piece+1 == f.used && (pen.profile == Profile.both || pen.profile == Profile.end);
                s.style.profile = a ? Profile.start : b ? Profile.end : Profile.even;
            }
        }
        nextId = seed;
        return total;
    }
}

private Point unit(Point p)
{
    const d = length(p);
    return d > 1e-10 ? times(p,1/d) : Point();
}

// Parameterize by distance along the samples, so slow hand movement does
// not consume more of the curve's parameter range than fast movement.
private struct Fitter
{
    Page page;
    const(Point)[] points;
    const(ubyte)[] force;
    Pressure brush;
    Dynamics dynamics;
    double[PencilTrace.capacity] distance = void;
    Stroke[] output;
    int used;
    double limit;

    double measure()
    {
        distance[0] = 0;
        foreach (i; 1 .. points.length)
            distance[i] = distance[i-1]+length(minus(points[i],points[i-1]));
        return distance[points.length-1];
    }

    private Point direction(int i, int neighbor) const
    {
        const along = unit(minus(points[neighbor],points[i]));
        if (!i || i+1 == points.length) return along;
        const other = unit(minus(points[2*i-neighbor],points[i]));
        if (dot(along,other) > -0.25) return along;
        return unit(minus(along,other));
    }

    // Solve the two-variable least squares problem for handle lengths.
    // The endpoints stay fixed. Neighboring smooth spans share a tangent.
    private void controls(ref Stroke s, int lo, int hi, double span) const
    {
        const u = direction(lo,lo+1), v = direction(hi,hi-1);
        double aa = 0, ab = 0, bb = 0, ax = 0, bx = 0;
        foreach (i; lo+1 .. hi)
        {
            const t = (distance[i]-distance[lo])/span, k = 1-t;
            const a = times(u,3*k*k*t), b = times(v,3*k*t*t);
            const base = plus(times(s.a,k*k*(1+2*t)),times(s.b,t*t*(1+2*k)));
            const residual = minus(points[i],base);
            aa += dot(a,a);
            ab += dot(a,b);
            bb += dot(b,b);
            ax += dot(a,residual);
            bx += dot(b,residual);
        }
        const det = aa*bb-ab*ab;
        double left = span/3, right = span/3;
        if (det > 1e-10)
        {
            const a = (ax*bb-bx*ab)/det, b = (bx*aa-ax*ab)/det;
            if (a > 0 && b > 0 && a <= span && b <= span) { left = a; right = b; }
        }
        s.h1 = onPage(plus(s.a,times(u,left)),page);
        s.h2 = onPage(plus(s.b,times(v,right)),page);
    }

    // Sample force by distance along the fitted span, but use distance along
    // the whole gesture for the artist's brush. At a join both pieces read
    // the very same force and brush position, including after stabilization.
    private void accept(int lo, int hi)
    {
        auto s = &output[used++];
        const length = distance[hi]-distance[lo];
        const total = distance[points.length-1];
        if (dynamics.active())
        {
            s.dynamics = dynamics;
            s.dynamics.start = distance[lo]/total;
            s.dynamics.end = distance[hi]/total;
        }
        int k = lo;
        foreach (j; 0 .. Pressure.size)
        {
            const d = j == Pressure.size-1 ? distance[hi] : distance[lo]+length*j/(Pressure.size-1);
            while (k+1 < hi && distance[k+1] <= d) ++k;
            const step = distance[k+1]-distance[k];
            const f = j == 0 ? force[lo] : j == Pressure.size-1 ? force[hi] : step > 0 ?
                force[k]+(force[k+1]-force[k])*((d-distance[k])/step) : force[k];
            const value = f*brush.at(d/total)/100;
            s.pressure.levels[j] = cast(ubyte)clamp(value+0.5,1,100);
        }
    }

    bool fitSpan(int lo, int hi, int depth)
    {
        const span = distance[hi]-distance[lo];
        if (span < 1e-8) return true;
        if (used >= output.length || used == PencilTrace.maxPieces) return false;
        auto s = &output[used];
        *s = Stroke.init;
        s.span(points[lo],points[hi]);
        if (hi == lo+1) { accept(lo,hi); return true; }
        controls(*s,lo,hi,span);
        double worst = 0;
        int split = lo+1;
        foreach (i; lo+1 .. hi)
        {
            const t = (distance[i]-distance[lo])/span;
            const d = minus(s.at(t),points[i]);
            const error = dot(d,d);
            if (error > worst) { worst = error; split = i; }
            // Do not round a deliberate corner between widely spaced samples.
            const a = minus(points[i],points[i-1]), b = minus(points[i+1],points[i]);
            if (dot(a,a) > 4*limit && dot(b,b) > 4*limit && dot(a,b) <= 0)
            {
                split = i;
                worst = limit+1;
                break;
            }
        }
        if (worst <= limit && length(minus(s.a,s.b)) > 1e-8)
        {
            accept(lo,hi);
            return true;
        }
        // Bound stack use even for adversarial input with repeated turns.
        if (depth >= 10) split = (lo+hi)/2;
        return fitSpan(lo,split,depth+1) && fitSpan(split,hi,depth+1);
    }
}
