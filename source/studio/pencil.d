// SPDX-License-Identifier: 0BSD
module studio.pencil;

import studio.curves;
import studio.selection : labelWithId, freshCoat;
import studio.view : Point;

// A live gesture owns only drawing coordinates. Preserve both ends when a
// long drag fills the buffer, then sample the rest at the coarser spacing.
struct PencilTrace
{
    enum capacity = 1024;
    enum maxPieces = 128;
    private Point[capacity] samples = void;
    private double spacing = 0;
    int count;

    void start(Point first, double gap)
    {
        samples[0] = first;
        count = 1;
        spacing = gap;
    }

    bool append(Point p)
    {
        if (!count || !inPage(p) || p == samples[count-1]) return false;
        if (count > 1 && length(minus(samples[count-1],samples[count-2])) < spacing)
        {
            if (p == samples[count-2]) --count;
            else samples[count-1] = p;
            return true;
        }
        if (count == capacity)
        {
            foreach (i; 1 .. capacity/2) samples[i] = samples[2*i];
            samples[capacity/2] = samples[capacity-1];
            count = capacity/2+1;
            spacing *= 2;
        }
        samples[count++] = p;
        return true;
    }

    // Only the unused end of a private candidate is written. Return the
    // number of pieces, zero for a tap, or -1 if the whole line cannot fit.
    int fit(Stroke[] drawing, int base, Style pen, double tolerance, uint seed, out uint nextId) const
    {
        nextId = seed;
        if (count < 2) return 0;
        if (base < 0 || base > drawing.length || drawing.length > maxCurves ||
            !inPage(samples[0]) || !(tolerance > 0 && tolerance <= 100)) return -1;
        Fitter f;
        f.points = samples[0..count];
        f.output = drawing[base..$];
        f.limit = tolerance*tolerance;
        f.distance[0] = 0;
        foreach (i; 1 .. count)
            f.distance[i] = f.distance[i-1]+length(minus(samples[i],samples[i-1]));
        if (f.distance[count-1] < 0.01) return 0;
        if (!f.fitSpan(0,count-1,0)) return -1;
        if (!f.used) return 0;

        ObjectName group = 0;
        const coat = f.used > 1 ? freshCoat(drawing[0..base]) : 0;
        pen.paint.outline = true;
        foreach (i; 0 .. f.used)
        {
            auto s = &drawing[base+i];
            // IDs can wrap in an externally edited project. A matching group
            // name also needs to be skipped, even if its old ID was removed.
            for (;; ++seed)
            {
                if (!seed || seed == uint.max) seed = 1;
                if (!i && f.used > 1) labelWithId("Pencil"w,group,seed);
                bool taken;
                foreach (ref other; drawing[0..base+i])
                    if (other.id == seed || (!i && f.used > 1 && other.group == group))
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
                const a = !i && (pen.profile == Profile.both || pen.profile == Profile.start);
                const b = i+1 == f.used && (pen.profile == Profile.both || pen.profile == Profile.end);
                s.style.profile = a ? Profile.start : b ? Profile.end : Profile.even;
            }
        }
        nextId = seed;
        return f.used;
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
    const(Point)[] points;
    double[PencilTrace.capacity] distance = void;
    Stroke[] output;
    int used;
    double limit;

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
        s.h1 = onPage(plus(s.a,times(u,left)));
        s.h2 = onPage(plus(s.b,times(v,right)));
    }

    bool fitSpan(int lo, int hi, int depth)
    {
        const span = distance[hi]-distance[lo];
        if (span < 1e-8) return true;
        if (used >= output.length || used == PencilTrace.maxPieces) return false;
        auto s = &output[used];
        *s = Stroke.init;
        s.span(points[lo],points[hi]);
        if (hi == lo+1) { ++used; return true; }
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
            ++used;
            return true;
        }
        // Bound stack use even for adversarial input with repeated turns.
        if (depth >= 10) split = (lo+hi)/2;
        return fitSpan(lo,split,depth+1) && fitSpan(split,hi,depth+1);
    }
}
