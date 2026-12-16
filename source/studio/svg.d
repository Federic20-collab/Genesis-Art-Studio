// SPDX-License-Identifier: 0BSD
module studio.svg;

import studio.curves;
import studio.view;
import studio.document : Writer;
import studio.ink : trace, coatEnd, layerEnd, skipMasks;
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

private void writePaths(ref Writer w, const(Stroke)[] items)
{
    auto sink = SvgPath(&w);
    size_t end;
    bool sharedInk;
    foreach (i, ref s; items)
    {
        if (i == end)
        {
            if (sharedInk) w.add("  </g>\n");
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
                w.lineWidth(s.style.width); w.add("\" stroke-miterlimit=\"10\"");
                coverage(w,"stroke-opacity",p.strokeOpacity);
            }
        }
        w.add(" d=\"");
        trace(sink,s,samples);
        w.add("Z\"><title>"); w.name(s.label(),true); w.add("</title></path>\n");
    }
    if (sharedInk) w.add("  </g>\n");
}

private void sizeAttributes(ref Writer w, Page page)
{
    w.add(" width=\""); w.number(page.width);
    w.add("\" height=\""); w.number(page.height); w.put('"');
}

// Keep the editable mask paths in the SVG. A white field with black ink
// subtracts coverage. White ink on an empty field reveals the artwork.
private void layerMask(ref Writer w, const(Stroke)[] items, size_t first, size_t end, Page page)
{
    const art = &items[first];
    if (art.layerMask == Mask.none) return;
    const hide = art.layerMask == Mask.hide;
    w.add("  <defs>\n    <mask maskUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\""); sizeAttributes(w,page);
    w.add(" mask-type=\"luminance\" id=\"mask-"); w.number(art.layer); w.add("\">\n");
    if (hide) { w.add("      <rect"); sizeAttributes(w,page); w.add(" fill=\"white\"/>\n"); }
    if (end < items.length && items[end].maskFor == art.layer)
    {
        const mask = &items[end];
        w.add("      <g id=\"layer-"); w.number(mask.layer); w.put('"');
        coverage(w,"opacity",mask.layerOpacity);
        w.add(hide ? " filter=\"url(#mask-black)\">\n" : " filter=\"url(#mask-white)\">\n");
        writePaths(w,items[end..layerEnd(items,end)]);
        w.add("      </g>\n");
    }
    w.add("    </mask>\n  </defs>\n");
}

private void openLayer(ref Writer w, ref const Stroke s)
{
    w.add("  <g id=\"layer-"); w.number(s.layer); w.put('"');
    coverage(w,"opacity",s.layerOpacity);
    if (s.layerMask != Mask.none)
    {
        w.add(" mask=\"url(#mask-"); w.number(s.layer); w.add(")\"");
    }
    if (s.layerBlend != Blend.normal)
    {
        w.add(" style=\"mix-blend-mode:"); w.add(blendNames[s.layerBlend]); w.put('"');
    }
    w.add(">\n");
}

private void writeLayer(ref Writer w, const(Stroke)[] items)
{
    const row = &items[0];
    if (row.layerHidden) return;
    const wrapped = row.layerMask != Mask.none || row.clipBase || row.layerOpacity < 100 || row.layerBlend != Blend.normal;
    if (wrapped) openLayer(w,*row);
    writePaths(w,items);
    if (wrapped) w.add("  </g>\n");
}

// Reuse the base paths twice. The mask supplies their original coverage,
// while the filtered copy supplies the underlying color for clipped paints.
// Applying the mask last keeps translucent edges from becoming more opaque.
private void openMask(ref Writer w, const(Stroke)[] base, Page page)
{
    const id = base[0].layer;
    w.add("  <defs>\n    <g id=\"base-"); w.number(id); w.add("\">\n");
    writePaths(w,base);
    w.add("    </g>\n    <mask maskUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\""); sizeAttributes(w,page);
    w.add(" mask-type=\"alpha\" id=\"clip-"); w.number(id);
    w.add("\"><use xlink:href=\"#base-"); w.number(id); w.add("\"/></mask>\n  </defs>\n");
    openLayer(w,base[0]);
    w.add("    <g mask=\"url(#clip-"); w.number(id); w.add(")\" style=\"isolation:isolate\">\n");
    w.add("      <use xlink:href=\"#base-"); w.number(id); w.add("\" filter=\"url(#base-color)\"/>\n");
}

bool writeSvg(const(wchar)* path, const(Stroke)[] items, Page page = Page.init)
{
    Block block;
    // At most 1024 expanded outlines with 2,050 vertices each.
    if (!block.allocate(65536+items.length*98304)) return false;
    scope(exit) block.free();
    auto w = Writer(block.bytes);
    bool masks;
    foreach (ref s; items) if (s.clipBase) { masks = true; break; }
    w.add("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n");
    w.add("<svg xmlns=\"http://www.w3.org/2000/svg\""); sizeAttributes(w,page); w.add(" viewBox=\"0 0 "); w.number(page.width); w.put(' '); w.number(page.height); w.add("\" overflow=\"hidden\"");
    if (masks) w.add(" xmlns:xlink=\"http://www.w3.org/1999/xlink\"");
    foreach (ref s; items) if (!s.invisible() && s.layerBlend != Blend.normal)
    {
        w.add(" style=\"isolation:isolate\"");
        break;
    }
    w.add(">\n");
    foreach (ref s; items) if (s.layerMask != Mask.none)
    {
        w.add("  <defs>\n");
        foreach (tone; ["black","white"])
        {
            w.add("    <filter id=\"mask-"); w.add(tone);
            w.add("\" filterUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\""); sizeAttributes(w,page); w.add(">\n");
            w.add("      <feColorMatrix type=\"matrix\" values=\"");
            foreach (i; 0 .. 3) w.add(tone == "black" ? "0 0 0 0 0 " : "0 0 0 0 1 ");
            w.add("0 0 0 1 0\"/>\n    </filter>\n");
        }
        w.add("  </defs>\n");
        break;
    }
    bool defs;
    if (masks)
    {
        w.add("  <defs>\n    <filter id=\"base-color\" color-interpolation-filters=\"sRGB\"");
        w.add(" filterUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\""); sizeAttributes(w,page); w.add(">\n");
        w.add("      <feComponentTransfer><feFuncA type=\"linear\" slope=\"255\"/></feComponentTransfer>\n    </filter>\n");
        defs = true;
    }
    foreach (ref s; items)
    {
        if (s.invisible() || !s.closed() || !s.style.paint.solid || !s.gradient.active()) continue;
        if (!defs) { w.add("  <defs>\n"); defs = true; }
        definition(w,s);
    }
    if (defs) w.add("  </defs>\n");
    size_t limit;
    for (size_t first; first < items.length; first = limit)
    {
        const artEnd = layerEnd(items,first);
        limit = skipMasks(items,artEnd);
        const row = &items[first];
        if (row.maskFor || row.clipBase || row.layerHidden) continue;
        layerMask(w,items,first,artEnd,page);
        if (limit == items.length || items[limit].clipBase != row.layer)
        {
            writeLayer(w,items[first..artEnd]);
            continue;
        }
        openMask(w,items[first..artEnd],page);
        while (limit < items.length && items[limit].clipBase == row.layer)
        {
            const end = layerEnd(items,limit);
            if (!items[limit].layerHidden) layerMask(w,items,limit,end,page);
            writeLayer(w,items[limit..end]);
            limit = skipMasks(items,end);
        }
        w.add("    </g>\n  </g>\n");
    }
    w.add("</svg>\n");
    return !w.failed && writeFile(path,block.bytes[0..w.used]);
}
