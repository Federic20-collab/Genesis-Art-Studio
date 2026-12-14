// SPDX-License-Identifier: CC0-1.0
module studio.ink;

import studio.curves;
import studio.view;
import studio.platform.direct2d;

private XY xy(Point p) { return XY(cast(float)p.x, cast(float)p.y); }

// Two quarter-circle cubics round each end with nonzero radius.
private void cap(GeometrySink sink, Point center, Point normal, double radius)
{
    if (radius <= 0) return;
    enum k = 0.5522847498307936;
    const n = times(normal,radius);
    const t = Point(n.y,-n.x);
    const a = plus(center,n), tip = plus(center,t), b = minus(center,n);
    const first = Cubic(xy(plus(a,times(t,k))),xy(plus(tip,times(n,k))),xy(tip));
    const last = Cubic(xy(minus(tip,times(n,k))),xy(plus(b,times(t,k))),xy(b));
    sink.cubicTo(&first);
    sink.cubicTo(&last);
}

private struct CachedPath
{
    PathGeometry geometry;
    Stroke stroke;
    int divisions;
}

// Store geometry in document units. Panning only changes the draw transform.
struct InkCache
{
    private CachedPath[maxCurves] paths;
    private Samples samples;
    private int used;

    void trim(int count)
    {
        while (used > count) release(paths[--used].geometry);
    }

    private bool rebuild(Factory factory, ref CachedPath path, ref const Stroke s, int n)
    {
        release(path.geometry);
        if (!s.closed() && !samples.sample(s,n)) return true;
        PathGeometry shape;
        if (factory.createPath(&shape) < 0) return false;
        GeometrySink sink;
        if (shape.open(&sink) < 0)
        {
            release(shape);
            return false;
        }
        if (s.closed())
        {
            // Even-odd fill matches the crossing rule used for interior picks.
            sink.fillMode(0);
            sink.beginFigure(xy(s.loop.nodes[0].anchor),0);
            foreach (i; 0 .. s.loop.count)
            {
                const a = &s.loop.nodes[i], b = &s.loop.nodes[s.loop.next(i)];
                const cubic = Cubic(xy(a.outgoing),xy(b.incoming),xy(b.anchor));
                sink.cubicTo(&cubic);
            }
        }
        else
        {
            sink.fillMode(1); // Nonzero winding keeps overlapping lobes filled.
            sink.beginFigure(xy(samples.edge(0,1,s.style)),0);
            foreach (i; 1 .. n+1) sink.lineTo(xy(samples.edge(i,1,s.style)));
            cap(sink,s.b,samples.normal(n),s.style.radius(1));
            foreach_reverse (i; 0 .. n) sink.lineTo(xy(samples.edge(i,-1,s.style)));
            cap(sink,s.a,times(samples.normal(0),-1),s.style.radius(0));
        }
        sink.endFigure(1);
        const hr = sink.close();
        release(sink);
        if (hr < 0)
        {
            release(shape);
            return false;
        }
        path.stroke = s;
        path.divisions = n;
        path.geometry = shape;
        return true;
    }

    private void setInk(SolidBrush brush, uint rgb)
    {
        const c = Color((rgb>>16)/255.0f, ((rgb>>8)&255)/255.0f, (rgb&255)/255.0f, 1);
        brush.setColor(&c);
    }

    bool draw(Factory factory, WindowTarget target, SolidBrush brush,
              ref const View view, const(Stroke)[] strokes)
    {
        trim(cast(int)strokes.length);
        used = cast(int)strokes.length;
        const origin = view.screen(Point());
        const scale = cast(float)view.scale();
        const transform = Matrix(scale,0,0,scale,cast(float)origin.x,cast(float)origin.y);
        target.transform(&transform);
        scope (exit)
        {
            const identity = Matrix.init;
            target.transform(&identity);
        }
        foreach (i, ref s; strokes)
        {
            auto path = &paths[i];
            const n = s.closed() ? 0 : s.divisions(view.zoom);
            if (path.geometry is null || path.stroke != s || path.divisions != n)
                if (!rebuild(factory,*path,s,n)) return false;
            if (path.geometry is null) continue;
            const paint = s.style.paint;
            if (s.closed() && paint.solid)
            {
                setInk(brush,paint.fill);
                target.fillGeometry(path.geometry,brush,null);
            }
            if (paint.outline)
            {
                setInk(brush,paint.stroke);
                if (s.closed()) target.drawGeometry(path.geometry,brush,s.style.width,null);
                else target.fillGeometry(path.geometry,brush,null);
            }
        }
        return true;
    }
}
