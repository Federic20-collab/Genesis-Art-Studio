// SPDX-License-Identifier: 0BSD
module studio.ink;

import studio.curves;
import studio.brushes : brushCount;
import studio.view;
import studio.transform : Members, Bounds, boundsOf;
import studio.platform.direct2d;
import studio.platform.files : Block;
import core.sys.windows.unknwn : IUnknown;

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
    // Stroke.radius combines taper and pressure at the same distance
    // for both outline edges and the two rounded ends.
    const n = samples.count;
    sink.start(samples.edge(0,1,s));
    foreach (i; 1 .. n+1) sink.line(samples.edge(i,1,s));
    cap(sink,s.b,samples.normal(n),s.radius(1));
    foreach_reverse (i; 0 .. n) sink.line(samples.edge(i,-1,s));
    cap(sink,s.a,times(samples.normal(0),-1),s.radius(0));
}

size_t layerEnd(const(Stroke)[] items, size_t first)
{
    size_t end = first+1;
    while (end < items.length && items[end].layer == items[first].layer) ++end;
    return end;
}

// An empty target can leave a mask run with no preceding artwork. Skip it
// without interrupting other clipped layers that share the same base.
size_t skipMasks(const(Stroke)[] items, size_t at)
{
    while (at < items.length && items[at].maskFor) at = layerEnd(items,at);
    return at;
}

// Never regroup across an intervening object or override an artist's
// change of color or opacity. SVG and Direct2D use identical run limits.
size_t coatEnd(const(Stroke)[] items, size_t start)
{
    auto s = &items[start];
    size_t end = start+1;
    if (!s.coat || s.invisible() || !s.style.paint.strokeOpacity || s.style.paint.strokeOpacity == 100)
        return end;
    while (end < items.length && !items[end].invisible() && items[end].layer == s.layer && items[end].coat == s.coat &&
           s.sameInk(items[end])) ++end;
    return end;
}

private struct CachedPath
{
    PathGeometry geometry;
    IUnknown gradientBrush;
    Stroke stroke;
    int divisions;
    bool skipped;

    void clear()
    {
        release(gradientBrush);
        release(geometry);
    }
}

// Export crops keep two pixels for antialiasing. Interactive views add
// room for the selection edge and its joins. Bounds stay in drawing units.
struct InkCrop
{
    private Bounds visible;
    private bool active;

    this(ref const View view, double margin = 2)
    {
        const a = view.document(Point(-margin,view.top-margin));
        const b = view.document(Point(view.width+margin,view.top+view.height+margin));
        if (a.x <= 0 && a.y <= 0 && b.x >= view.page.width && b.y >= view.page.height) return;
        visible.includePoint(a);
        visible.includePoint(b);
        active = true;
    }

    bool outside(ref const Stroke s) const
    {
        // A full width covers round pressure caps. Allow ten full widths
        // around closed outlines for the default miter join, well beyond
        // a straight edge. The viewport already includes the selection halo.
        if (!active) return false;
        const hull = boundsOf(s,true);
        const pad = !s.closed() ? s.style.width : s.style.paint.outline ? 10*s.style.width : 0;
        return hull.right+pad < visible.left || hull.left-pad > visible.right ||
               hull.bottom+pad < visible.top || hull.top-pad > visible.bottom;
    }
}

// A pane owns its rows. Grow in powers of two so adding a curve rarely
// moves the cache. Transfer any live COM pointers without releasing them.
// On allocation failure the old rows stay intact and the caller can retry.
struct RenderRows(T)
{
    private Block storage;
    T[] data;

    bool reserve(size_t need)
    {
        if (need > maxCurves) return false;
        if (need <= data.length) return true;
        size_t n = 16;
        while (n < need) n *= 2;
        Block next;
        if (!next.allocate(n*T.sizeof)) return false;
        auto rows = (cast(T*)next.bytes.ptr)[0..n];
        foreach (i, ref old; data) rows[i] = old;
        foreach (ref row; rows[data.length..$]) row = T.init;
        storage.free();
        storage = next;
        data = rows;
        return true;
    }

    void reset()
    {
        data = null;
        storage.free();
    }
}

// Store geometry in document units. Panning only changes the draw transform.
struct InkCache
{
    InkCrop crop;
    private RenderRows!CachedPath paths;
    version (WorkspaceTests)
    {
        size_t rowCount() const { return paths.data.length; }
        size_t skippedRows() const
        {
            size_t count;
            foreach (ref row; paths.data[0..used]) if (row.skipped) ++count;
            return count;
        }
    }
    private CachedPath[brushCount] tips;
    private Samples samples;
    private int used;
    private IUnknown layer;
    // A coat can be active inside a partially transparent drawing layer.
    // Direct2D requires separate resources for nested PushLayer calls.
    private IUnknown composite;

    private bool beginCoat(WindowTarget target, const(Stroke)[] items)
    {
        if (layer is null && target.createLayer(null,&layer) < 0) return false;
        // Bound the temporary surface by the control hull plus the widest
        // possible cap. Direct2D intersects it with the current page clip.
        Bounds b;
        foreach (ref s; items)
        {
            b.includePoint(s.a);
            b.includePoint(s.h1);
            b.includePoint(s.h2);
            b.includePoint(s.b);
        }
        enum pad = maxWidth/2+2;
        LayerOptions options;
        options.bounds = Box(cast(float)(b.left-pad),cast(float)(b.top-pad),
                             cast(float)(b.right+pad),cast(float)(b.bottom+pad));
        options.opacity = items[0].style.paint.strokeOpacity/100.0f;
        target.pushLayer(&options,layer);
        return true;
    }

    // Geometry belongs to the factory. Only brushes and opacity surfaces
    // must be released when changing to a different render target.
    void detachTarget()
    {
        foreach (i; 0 .. used) release(paths.data[i].gradientBrush);
        release(layer);
        release(composite);
    }

    void trim(int count)
    {
        while (used > count) paths.data[--used].clear();
        if (!count) { paths.reset(); release(layer); release(composite); }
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
            if (mask.has(i) && !paths.data[i].skipped && paths.data[i].geometry !is null)
                target.drawGeometry(paths.data[i].geometry,brush,1.35f/scale,null);
        }
        const identity = Matrix.init;
        target.transform(&identity);
    }

    private bool rebuild(Factory factory, ref CachedPath path, ref const Stroke s, int n)
    {
        path.clear();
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

    private Color pigment(uint rgb, int percent)
    {
        return Color((rgb>>16)/255.0f, ((rgb>>8)&255)/255.0f, (rgb&255)/255.0f, percent/100.0f);
    }

    private void setInk(SolidBrush brush, uint rgb, int percent)
    {
        const c = pigment(rgb,percent);
        brush.setColor(&c);
    }

    private bool gradientBrush(WindowTarget target, ref const Stroke s, ref IUnknown brush, const(Box)* strip = null)
    {
        const p = s.style.paint;
        const g = s.gradient;
        if (!g.valid()) return false;
        GradientStop[maxStops] stops = void;
        foreach (i; 0 .. g.count())
        {
            const stop = g.at(i,p.fill);
            auto color = pigment(stop.rgb,strip ? 100 : p.fillOpacity);
            color.a *= stop.opacity/100.0f;
            stops[i] = GradientStop(stop.position/100.0f,color);
        }
        // Gamma 2.2, clamp beyond the two stops. Objects are target-specific.
        IUnknown ramp;
        scope(exit) release(ramp);
        if (target.gradientStops(stops.ptr,g.count(),0,0,&ramp) < 0) return false;
        if (!strip && g.kind == FillKind.radial)
        {
            const r = cast(float)g.radius();
            const style = RadialOptions(xy(g.start),XY(0,0),r,r);
            if (target.radialBrush(&style,null,ramp,&brush) < 0) return false;
        }
        else
        {
            const style = strip ? LinearOptions(XY(strip.left,strip.top),XY(strip.right,strip.top)) :
                                  LinearOptions(xy(g.start),xy(g.end));
            if (target.linearBrush(&style,null,ramp,&brush) < 0) return false;
        }
        return true;
    }

    // Preview paths live outside the document cache and use the exact same
    // tessellation, pressure and cap code as full-size Pencil strokes.
    void drawTip(Factory factory, WindowTarget target, SolidBrush brush, int slot, ref const Stroke s)
    {
        auto path = &tips[slot];
        if ((path.geometry is null || path.stroke != s) && !rebuild(factory,*path,s,96)) return;
        if (path.geometry !is null) target.fillGeometry(path.geometry,brush,null);
    }

    void clearTips()
    {
        foreach (ref tip; tips) tip.clear();
    }

    void drawStrip(WindowTarget target, ref const Stroke s, Box strip)
    {
        IUnknown brush;
        scope(exit) release(brush);
        if (gradientBrush(target,s,brush,&strip)) target.fill(&strip,brush);
    }

    bool draw(Factory factory, WindowTarget target, SolidBrush brush,
              ref const View view, const(Stroke)[] strokes,
              size_t from = 0, size_t to = size_t.max)
    {
        if (to == size_t.max) to = strokes.length;
        if (from > to || to > strokes.length) return false;
        if (!paths.reserve(strokes.length)) return false;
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
        size_t limit;
        for (size_t first = from; first < to; first = limit)
        {
            const row = &strokes[first];
            limit = first+1;
            while (limit < to && strokes[limit].layer == row.layer) ++limit;
            const fade = row.layerOpacity < 100 && !row.layerHidden;
            if (fade)
            {
                if (composite is null && target.createLayer(null,&composite) < 0) return false;
                LayerOptions options;
                options.bounds = Box(0,0,view.page.width,view.page.height);
                options.opacity = row.layerOpacity/100.0f;
                target.pushLayer(&options,composite);
            }
            scope(exit) if (fade) target.popLayer();
            size_t end;
            for (size_t start = first; start < limit; start = end)
            {
                end = coatEnd(strokes[0..limit],start);
                const sharedInk = end > start+1;
                if (sharedInk && !beginCoat(target,strokes[start..end])) return false;
                scope(exit) if (sharedInk) target.popLayer();
                // Preserve mask, layer and shared coat boundaries even if
                // only one member of a run contributes to this output.
                foreach (i; start .. end)
                {
                    // Keep the old geometry for a return pan, but never let
                    // a skipped row show a stale highlight after an edit.
                    paths.data[i].skipped = crop.outside(strokes[i]);
                    if (paths.data[i].skipped) continue;
                    if (!drawObject(factory,target,brush,view.zoom,i,strokes[i],sharedInk)) return false;
                }
            }
        }
        return true;
    }

    private bool drawObject(Factory factory, WindowTarget target, SolidBrush brush,
                            double zoom, size_t i, ref const Stroke s, bool sharedInk)
    {
        auto path = &paths.data[i];
        if (s.invisible()) { path.clear(); return true; }
        const n = s.closed() ? 0 : s.divisions(zoom);
        // Layer opacity belongs to the enclosing surface. Keep existing
        // geometry and gradient brushes throughout an opacity drag.
        path.stroke.layerOpacity = s.layerOpacity;
        path.stroke.layerBlend = s.layerBlend;
        path.stroke.clipBase = s.clipBase;
        path.stroke.maskFor = s.maskFor;
        path.stroke.layerMask = s.layerMask;
        // A stop drag or palette change only invalidates a closed shape's brush.
        if (path.geometry is null || path.divisions != n ||
            (s.closed() ? path.stroke.loop != s.loop : path.stroke != s))
        {
            if (!rebuild(factory,*path,s,n)) return false;
        }
        else if (s.closed() && path.stroke != s)
        {
            release(path.gradientBrush);
            path.stroke = s;
        }
        if (path.geometry is null) return true;
        const paint = s.style.paint;
        if (s.closed() && paint.solid)
        {
            if (s.gradient.active())
            {
                if (path.gradientBrush is null && !gradientBrush(target,s,path.gradientBrush)) return false;
                target.fillGeometry(path.geometry,path.gradientBrush,null);
            }
            else
            {
                setInk(brush,paint.fill,paint.fillOpacity);
                target.fillGeometry(path.geometry,brush,null);
            }
        }
        if (paint.outline)
        {
            setInk(brush,paint.stroke,sharedInk ? 100 : paint.strokeOpacity);
            if (s.closed()) target.drawGeometry(path.geometry,brush,s.style.width,null);
            else target.fillGeometry(path.geometry,brush,null);
        }
        return true;
    }
}
