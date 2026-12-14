// SPDX-License-Identifier: CC0-1.0
module studio.ink;

import studio.curves;
import studio.view;
import studio.transform : Members;
import studio.platform.direct2d;

private XY xy(Point p) { return XY(cast(float)p.x, cast(float)p.y); }

private struct DevicePath
{
    GeometrySink sink;
    void start(Point p) { sink.beginFigure(xy(p),0); }
    void line(Point p) { sink.lineTo(xy(p)); }
    void cubic(Point a, Point b, Point c)
    {
        const part = Cubic(xy(a),xy(b),xy(c));
        sink.cubicTo(&part);
    }
}

// Two quarter-circle cubics round each end with nonzero radius.
private void cap(Path)(ref Path sink, Point center, Point normal, double radius)
{
    if (radius <= 0) return;
    enum k = 0.5522847498307936;
    const n = times(normal,radius);
    const t = Point(n.y,-n.x);
    const a = plus(center,n), tip = plus(center,t), b = minus(center,n);
    sink.cubic(plus(a,times(t,k)),plus(tip,times(n,k)),tip);
    sink.cubic(minus(tip,times(n,k)),plus(b,times(t,k)),b);
}

// A single outline construction feeds both Direct2D and the SVG writer.
void trace(Path)(ref Path sink, ref const Stroke s, ref const Samples samples)
{
    if (s.closed())
    {
        sink.start(s.loop.nodes[0].anchor);
        foreach (i; 0 .. s.loop.count)
        {
            const a = &s.loop.nodes[i], b = &s.loop.nodes[s.loop.next(i)];
            sink.cubic(a.outgoing,b.incoming,b.anchor);
        }
        return;
    }
    const n = samples.count;
    sink.start(samples.edge(0,1,s.style));
    foreach (i; 1 .. n+1) sink.line(samples.edge(i,1,s.style));
    cap(sink,s.b,samples.normal(n),s.style.radius(1));
    foreach_reverse (i; 0 .. n) sink.line(samples.edge(i,-1,s.style));
    cap(sink,s.a,times(samples.normal(0),-1),s.style.radius(0));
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

    // Draw selection edges from the just-rendered geometry. This method
    // is called only by the workspace, never by exports or Live previews.
    void highlight(WindowTarget target, SolidBrush brush, ref const View view, ref const Members mask)
    {
        const origin = view.screen(Point());
        const scale = cast(float)view.scale();
        const transform = Matrix(scale,0,0,scale,cast(float)origin.x,cast(float)origin.y);
        target.transform(&transform);
        foreach (i; 0 .. used)
        {
            if (mask.has(i) && paths[i].geometry !is null)
                target.drawGeometry(paths[i].geometry,brush,1.35f/scale,null);
        }
        const identity = Matrix.init;
        target.transform(&identity);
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
        sink.fillMode(s.closed() ? 0 : 1);
        auto device = DevicePath(sink);
        trace(device,s,samples);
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

    private void setInk(SolidBrush brush, uint rgb, int percent)
    {
        const c = Color((rgb>>16)/255.0f, ((rgb>>8)&255)/255.0f, (rgb&255)/255.0f, percent/100.0f);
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
            if (s.hidden) continue;
            auto path = &paths[i];
            const n = s.closed() ? 0 : s.divisions(view.zoom);
            if (path.geometry is null || path.stroke != s || path.divisions != n)
                if (!rebuild(factory,*path,s,n)) return false;
            if (path.geometry is null) continue;
            const paint = s.style.paint;
            if (s.closed() && paint.solid)
            {
                setInk(brush,paint.fill,paint.fillOpacity);
                target.fillGeometry(path.geometry,brush,null);
            }
            if (paint.outline)
            {
                setInk(brush,paint.stroke,paint.strokeOpacity);
                if (s.closed()) target.drawGeometry(path.geometry,brush,s.style.width,null);
                else target.fillGeometry(path.geometry,brush,null);
            }
        }
        return true;
    }
}
