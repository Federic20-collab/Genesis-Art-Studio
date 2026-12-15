// SPDX-License-Identifier: 0BSD
module studio.svg;

import studio.curves;
import studio.view;
import studio.document : Writer;
import studio.ink : trace, coatEnd;
import studio.platform.files;

// Five decimal places are sufficient for exported outlines. The native
// document retains the original double-precision anchors and controls.
private struct SvgPath
{
    Writer* w;

    void coordinate(double x)
    {
        w.put(' ');
        if (x < 0) { w.put('-'); x = -x; }
        const fixed = cast(long)(x*100_000+0.5);
        w.number(cast(uint)(fixed/100_000));
        auto fraction = cast(int)(fixed%100_000);
        if (!fraction) return;
        w.put('.');
        for (int d = 10_000; d && fraction; d /= 10)
        {
            w.put(cast(char)('0'+fraction/d));
            fraction %= d;
        }
    }

    void point(Point p) { coordinate(p.x); coordinate(p.y); }
    void start(Point p) { w.put('M'); point(p); }
    void line(Point p) { w.put('L'); point(p); }
    void cubic(Point a, Point b, Point c) { w.put('C'); point(a); point(b); point(c); }
}

private __gshared Samples samples;

private void coverage(ref Writer w, string attribute, int percent)
{
    if (percent == 100) return;
    if (percent < 0 || percent > 100) { w.failed = true; return; }
    w.put(' ');
    w.add(attribute);
    w.add("=\"0.");
    w.put(cast(char)('0'+percent/10));
    w.put(cast(char)('0'+percent%10));
    w.put('"');
}

private void definition(ref Writer w, ref const Stroke s)
{
    const g = s.gradient;
    if (!g.valid()) { w.failed = true; return; }
    const radial = g.kind == FillKind.radial;
    const tag = radial ? "radialGradient" : "linearGradient";
    w.add("    <"); w.add(tag);
    w.add(" id=\"gradient-"); w.number(s.id);
    w.add("\" gradientUnits=\"userSpaceOnUse\" color-interpolation=\"sRGB\"");
    w.add(radial ? " cx=\"" : " x1=\""); w.decimal(g.start.x);
    w.add(radial ? "\" cy=\"" : "\" y1=\""); w.decimal(g.start.y);
    if (radial) { w.add("\" r=\""); w.decimal(g.radius()); }
    else
    {
        w.add("\" x2=\""); w.decimal(g.end.x);
        w.add("\" y2=\""); w.decimal(g.end.y);
    }
    w.add("\">\n");
    foreach (i; 0 .. g.count())
    {
        const stop = g.at(i,s.style.paint.fill);
        w.add("      <stop offset=\"");
        if (stop.position == 100) w.put('1');
        else if (!stop.position) w.put('0');
        else { w.number(stop.position); w.put('%'); }
        w.add("\" stop-color=\""); w.color(stop.rgb); w.put('"');
        coverage(w,"stop-opacity",stop.opacity);
        w.add("/>\n");
    }
    w.add("    </"); w.add(tag); w.add(">\n");
}

bool writeSvg(const(wchar)* path, const(Stroke)[] items)
{
    Block block;
    // At most 512 expanded outlines with 2,050 vertices each.
    if (!block.allocate(65536+items.length*98304)) return false;
    scope(exit) block.free();
    auto w = Writer(block.bytes);
    auto sink = SvgPath(&w);
    w.add("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n");
    w.add("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1600\" height=\"1000\" viewBox=\"0 0 1600 1000\" overflow=\"hidden\"");
    foreach (ref s; items) if (!s.invisible() && s.layerBlend != Blend.normal)
    {
        w.add(" style=\"isolation:isolate\"");
        break;
    }
    w.add(">\n");
    bool defs;
    foreach (ref s; items)
    {
        if (s.invisible() || !s.closed() || !s.style.paint.solid || !s.gradient.active()) continue;
        if (!defs) { w.add("  <defs>\n"); defs = true; }
        definition(w,s);
    }
    if (defs) w.add("  </defs>\n");
    size_t end;
    bool sharedInk, fade;
    foreach (i, ref s; items)
    {
        if (i == end)
        {
            if (sharedInk) w.add("  </g>\n");
            if (!i || items[i-1].layer != s.layer)
            {
                if (fade) w.add("  </g>\n");
                fade = (s.layerOpacity < 100 || s.layerBlend != Blend.normal) && !s.layerHidden;
                if (fade)
                {
                    w.add("  <g id=\"layer-"); w.number(s.layer); w.put('"');
                    coverage(w,"opacity",s.layerOpacity);
                    if (s.layerBlend != Blend.normal)
                    {
                        w.add(" style=\"mix-blend-mode:"); w.add(blendNames[s.layerBlend]); w.put('"');
                    }
                    w.add(">\n");
                }
            }
            end = coatEnd(items,i);
            sharedInk = end > i+1;
            if (sharedInk)
            {
                w.add("  <g");
                coverage(w,"opacity",s.style.paint.strokeOpacity);
                w.add(">\n");
            }
        }
        if (s.invisible()) continue;
        if (!s.closed() && !samples.sample(s,s.divisions(1))) continue;
        const p = s.style.paint;
        if (sharedInk) w.add("  ");
        w.add("  <path id=\"object-"); w.number(s.id);
        if (s.group[0])
        {
            w.add("\" data-group=\"");
            w.name(s.groupName(),true);
        }
        w.add("\" fill=\"");
        if (!s.closed()) w.color(p.stroke);
        else if (p.solid && s.gradient.active())
        {
            w.add("url(#gradient-"); w.number(s.id); w.put(')');
        }
        else if (p.solid) w.color(p.fill);
        else w.add("none");
        w.put('"');
        if (!s.closed())
        {
            if (!sharedInk) coverage(w,"fill-opacity",p.strokeOpacity);
        }
        else if (p.solid) coverage(w,"fill-opacity",p.fillOpacity);
        if (s.closed())
        {
            w.add(" fill-rule=\"evenodd\"");
            if (p.outline)
            {
                w.add(" stroke=\""); w.color(p.stroke); w.add("\" stroke-width=\"");
                w.number(s.style.width); w.add("\" stroke-miterlimit=\"10\"");
                coverage(w,"stroke-opacity",p.strokeOpacity);
            }
        }
        w.add(" d=\"");
        trace(sink,s,samples);
        w.add("Z\"><title>"); w.name(s.label(),true); w.add("</title></path>\n");
    }
    if (sharedInk) w.add("  </g>\n");
    if (fade) w.add("  </g>\n");
    w.add("</svg>\n");
    return !w.failed && writeFile(path,block.bytes[0..w.used]);
}
