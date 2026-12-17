// SPDX-License-Identifier: 0BSD
module studio.selection;

import studio.curves;
import studio.palette : Channel;
import studio.transform;
import studio.view;
import studio.layers : LayerStack;

// Row indices are valid only for the current drawing order. The primary
// member supplies the shown style and the starting point of a range.
struct Selection
{
    int primary = -1;
    Members parts;

    bool multiple() const { return parts.count > 1; }

    void single(int i)
    {
        parts = Members.init;
        primary = parts.add(i) ? i : -1;
    }

    void add(int i)
    {
        if (parts.add(i)) primary = i;
    }

    void toggle(int i)
    {
        if (!parts.remove(i)) { add(i); return; }
        if (i != primary) return;
        primary = -1;
        foreach_reverse (k; 0 .. maxCurves)
            if (parts.has(k)) { primary = k; break; }
    }

    // Keep an individual selection on a hidden or locked row so the
    // artist can reveal or unlock it. A multi-selection is editable only.
    Selection remap(const(Stroke)[] old, const(Stroke)[] next) const
    {
        Selection result;
        if (primary < 0 || primary >= old.length) return result;
        if (!multiple())
        {
            foreach (i, ref s; next) if (s.id == old[primary].id)
            {
                result.single(cast(int)i);
                break;
            }
            return result;
        }
        ObjectIndex ids;
        ids.build(next);
        int main = -1;
        foreach (i; 0 .. old.length)
        {
            if (!parts.has(cast(int)i)) continue;
            const j = ids.find(old[i].id);
            if (j < 0 || !next[j].editable()) continue;
            result.add(j);
            if (i == primary) main = j;
        }
        if (main >= 0) result.primary = main;
        return result;
    }

    Bounds bounds(const(Stroke)[] items, bool hull = false) const
    {
        return parts.bounds(items,hull);
    }

    float width(const(Stroke)[] items) const
    {
        float value = 0;
        foreach (i, ref s; items)
            if (parts.has(cast(int)i) && s.style.paint.outline && s.style.width > value)
                value = s.style.width;
        return value;
    }

    bool canStep(int direction, int count) const
    {
        foreach (i; 0 .. count)
        {
            const j = i+direction;
            if (parts.has(i) && j >= 0 && j < count && !parts.has(j)) return true;
        }
        return false;
    }

    // A one-step move swaps each selected run past its nearest unselected
    // neighbor. Going all the way is a stable partition.
    void reorder(const(Stroke)[] items, Stroke[] dest, int direction, bool all) const
    {
        const n = cast(int)items.length;
        if (all)
        {
            int k;
            foreach (pass; 0 .. 2) foreach (i; 0 .. n)
                if (parts.has(i) == (direction > 0 ? pass == 1 : pass == 0)) dest[k++] = items[i];
            return;
        }
        foreach (i; 0 .. n) dest[i] = items[i];
        Members mask = parts;
        foreach (k; 0 .. n)
        {
            const i = direction > 0 ? n-k-1 : k, j = i+direction;
            if (!mask.has(i) || j < 0 || j >= n || mask.has(j) || items[i].layer != items[j].layer) continue;
            const temp = dest[j];
            dest[j] = dest[i];
            dest[i] = temp;
            mask.remove(i);
            mask.add(j);
        }
    }

    Point translation(const(Stroke)[] items, Point d, Page page = Page.init) const
    {
        foreach (i,ref s; items)
        {
            if (!parts.has(cast(int)i)) continue;
            if (s.closed()) d = s.loop.translation(d,page);
            else
            {
                d.x = clamp(d.x, -(s.a.x < s.b.x ? s.a.x : s.b.x),
                            page.width-(s.a.x > s.b.x ? s.a.x : s.b.x));
                d.y = clamp(d.y, -(s.a.y < s.b.y ? s.a.y : s.b.y),
                            page.height-(s.a.y > s.b.y ? s.a.y : s.b.y));
            }
        }
        return d;
    }
}

// Coat numbers are local to a document. There are at most maxCurves rows,
// so a fresh number always exists when adding a stroke or combining rows.
private struct CoatPool
{
    bool[maxCurves+1] taken;
    uint cursor = 1;

    this(const(Stroke)[] items)
    {
        foreach (ref s; items) taken[s.coat] = true;
    }

    uint acquire()
    {
        while (cursor <= maxCurves && taken[cursor]) ++cursor;
        return cursor <= maxCurves ? cursor++ : 0;
    }
}

uint freshCoat(const(Stroke)[] items)
{
    auto pool = CoatPool(items);
    return pool.acquire();
}

// Copies retain relationships within the copy, even if they later touch
// the source in drawing order. A copied single curve needs no shared coat.
void copyCoats(const(Stroke)[] originals, Stroke[] copies)
{
    auto pool = CoatPool(originals);
    uint[maxCurves+1] counts, ids;
    foreach (ref s; copies) ++counts[s.coat];
    foreach (ref s; copies) if (s.coat)
    {
        const old = s.coat;
        if (counts[old] == 1) s.coat = 0;
        else
        {
            if (!ids[old]) ids[old] = pool.acquire();
            s.coat = ids[old];
        }
    }
}

// Validate the full set before changing the first ramp. A disabled fill
// can retain gradient data without displaying the change.
bool editableGradients(const(Stroke)[] items, ref const Members parts)
{
    if (!parts.count || items.length > maxCurves) return false;
    int seen;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
    {
        if (!s.editable() || !s.closed() || !s.style.paint.solid || !s.gradient.active()) return false;
        ++seen;
    }
    return seen == parts.count;
}

// Compare stored colors, independent of opacity, zoom and layer blending.
// A gradient contributes all its active stops, but the object enters once.
bool usesColor(ref const Stroke s, Channel channel, uint rgb)
{
    if (!s.editable() || s.maskFor) return false;
    const paint = s.style.paint;
    if (channel == Channel.stroke) return paint.outline && paint.stroke == rgb;
    if (!s.closed() || !paint.solid) return false;
    if (paint.fill == rgb) return true;
    if (!s.gradient.active()) return false;
    if (s.gradient.endColor == rgb) return true;
    foreach (ref stop; s.gradient.middle[0..s.gradient.interior])
        if (stop.rgb == rgb) return true;
    return false;
}

Selection matchingPaint(const(Stroke)[] items, Channel channel, uint rgb, int primary = -1)
{
    Selection result;
    foreach (i, ref s; items)
        if (usesColor(s,channel,rgb)) result.add(cast(int)i);
    if (result.parts.has(primary)) result.primary = primary;
    return result;
}

// Only active RGB fields are candidates, as in exact paint search.
// The caller validates the whole selection before staging any changes.
struct ColorReplacement
{
    Channel channel;
    uint source, target;

    bool valid() const nothrow
    {
        return source <= 0xffffff && target <= 0xffffff && source != target;
    }

    bool apply(ref Stroke s) const nothrow
    {
        if (!valid()) return false;
        auto paint = &s.style.paint;
        if (channel == Channel.stroke)
        {
            if (!paint.outline || paint.stroke != source) return false;
            paint.stroke = target;
            return true;
        }
        if (!s.loop.count || !paint.solid) return false;
        bool changed;
        if (paint.fill == source) { paint.fill = target; changed = true; }
        auto g = &s.gradient;
        if (g.kind != FillKind.solid)
        {
            if (g.endColor == source) { g.endColor = target; changed = true; }
            foreach (ref stop; g.middle[0..g.interior])
                if (stop.rgb == source) { stop.rgb = target; changed = true; }
        }
        return changed;
    }
}

// Sample by distance, not uniform cubic parameter. The same source
// drives the edges, stitches, folds and attachments on each refresh.
private struct Track
{
    const(Stroke)* path;
    double[129] distance;
    double span;

    bool measure(ref const Stroke s)
    {
        if (s.closed()) return false;
        path = &s;
        distance[0] = 0;
        Point p = s.a;
        foreach (i; 1 .. 129)
        {
            const q = s.at(i/128.0);
            distance[i] = distance[i-1]+length(minus(q,p));
            p = q;
        }
        span = distance[128];
        return span >= 1 && span <= 1e8;
    }

    double parameter(double t) const
    {
        if (t <= 0) return 0;
        if (t >= 1) return 1;
        const x = t*span;
        int low, high = 128;
        while (high-low > 1)
        {
            const mid = (low+high)/2;
            if (distance[mid] > x) high=mid; else low=mid;
        }
        const w = distance[high]-distance[low];
        return (low+(w>0 ? (x-distance[low])/w : 0))/128;
    }

    Point axis(double t) const { return path.at(parameter(t)); }

    Point tangent(double t) const
    {
        const u = 1-t;
        return plus(plus(times(minus(path.h1,path.a),u*u),times(minus(path.h2,path.h1),2*t*u)),
                    times(minus(path.b,path.h2),t*t));
    }

    Point along(double t) const
    {
        const d = minus(axis(t+0.002),axis(t-0.002));
        const l = length(d);
        return l < 1e-8 ? Point(1,0) : times(d,1/l);
    }

    Point at(double t,double offset = 0) const
    {
        const u = along(t);
        return plus(axis(t),Point(-u.y*offset,u.x*offset));
    }

    Point edge(double t, double w, Attachment kind, double side) const
    {
        const factor = kind == Attachment.hair ? (1-t)*(0.58+2*t) : 1-0.27*t;
        return at(t,side*w*factor*0.5);
    }

    void ribbon(ref Stroke s, Component spec, double from, double to)
    {
        const steps = 6;
        foreach (side; 0 .. 2) foreach (j; 0 .. steps+1)
        {
            const sign = side ? 1 : -1;
            const i = side ? steps-j : j;
            const dt = (to-from)/steps;
            const t = from+i*dt;
            // A single shared node closes the hair tip.
            if (spec.kind == Attachment.hair && side && !j) continue;
            const k = s.loop.count++;
            auto n = &s.loop.nodes[k];
            const w = spec.width*(spec.kind == Attachment.sleeve && spec.index ? 1.12 : 1.0);
            n.anchor = edge(t,w,spec.kind,sign);
            n.incoming = n.outgoing = n.anchor;
            const v = times(minus(edge(t+0.001,w,spec.kind,sign),edge(t-0.001,w,spec.kind,sign)),
                            (side ? -1 : 1)*dt/0.006);
            if (j) n.incoming = minus(n.anchor,v);
            if (j != steps) n.outgoing = plus(n.anchor,v);
        }
    }

    void line(ref Stroke s, double a, double b, double offset, double endOffset)
    {
        s.span(at(a,offset),at(b,endOffset));
        // Use the exact subcurve's derivative at the two ends before
        // applying the endpoint offsets. Long arcs can turn twice.
        const lo = parameter(a), hi = parameter(b);
        s.h1 = plus(s.a,times(tangent(lo),hi-lo));
        s.h2 = minus(s.b,times(tangent(hi),hi-lo));
    }

    void build(ref Stroke s, Component c, uint color)
    {
        const n = c.index, w = cast(double)c.width;
        const dark = tint(color,0x151d36,65), pale = tint(color,0xfffcde,76);
        s.style.profile = Profile.even;
        s.style.width = 2;
        s.style.paint.stroke = dark;
        s.style.paint.fill = color;
        final switch (c.kind)
        {
            case Attachment.sleeve:
                ribbon(s,c,n ? 0.82 : 0,n ? 1.0 : 0.92);
                if (n) s.style.paint.fill = tint(color,0x18202d,45);
                break;
            case Attachment.seam:
                if (!n)
                {
                    line(s,0.06,0.81,w*0.27,w*0.20);
                    s.style.width = 3;
                }
                else
                {
                    const d = 0.75/(c.pieces-1);
                    const t = 0.06+(n-1)*d;
                    line(s,t,t+0.53*d,w*(0.27-0.07*(t-0.06)/0.75),w*(0.27-0.07*(t+0.53*d-0.06)/0.75));
                    s.style.width = 1.5f;
                    s.style.paint.stroke = pale;
                }
                break;
            case Attachment.folds:
                const depth = clamp(0.55+(1-span/c.rest)*1.6,0.12,1.0);
                const t = 0.08+0.64*(n+0.5)/c.pieces;
                const sign = n%2 ? 1 : -1;
                s.span(at(t,w*sign*0.33),at(t+0.08,w*sign*(0.33-0.58*depth)));
                s.h1 = at(t+0.04,w*sign*0.27);
                s.h2 = at(t+0.04,w*sign*(0.33-0.5*depth));
                s.style.profile = Profile.both;
                s.style.width = cast(float)cast(int)(2+depth*5);
                s.style.paint.strokeOpacity = 58;
                break;
            case Attachment.pendant:
                const u = along(1);
                const a = c.gravity/100.0;
                const tip = plus(path.b,Point(w*u.x*(1-a),w*(u.y*(1-a)+a)));
                if (!n)
                {
                    s.span(path.b,tip);
                    s.h1 = plus(s.a,times(u,w*0.26));
                    s.h2.y += w*0.19*a;
                }
                else
                {
                    s.loop.box(minus(tip,Point(w*0.14,w*0.17)),plus(tip,Point(w*0.14,w*0.17)),true);
                    s.style.paint.fill = pale;
                }
                break;
            case Attachment.hair:
                if (!n) ribbon(s,c,0,1);
                else
                {
                    const v = (n/(c.pieces+0.0)-0.5)*w*0.63;
                    const first = 0.03+(n%3)*0.065, last = 0.96-(n%4)*0.043;
                    line(s,first,last,v*0.65,v*(1-last));
                    s.style.width = n%3 ? 1.5f : 3.0f;
                    s.style.profile = Profile.both;
                    s.style.paint.stroke = n%2 ? pale : dark;
                    s.style.paint.strokeOpacity = 65;
                }
                break;
            case Attachment.pin:
                const center = at(c.gravity/100.0);
                const dir = along(c.gravity/100.0);
                const across = Point(-dir.y,dir.x);
                s.loop.add(plus(center,times(dir,w*0.32)));
                s.loop.add(plus(center,times(across,w*0.24)));
                s.loop.add(minus(center,times(dir,w*0.32)));
                s.loop.add(minus(center,times(across,w*0.24)));
                s.style.paint.fill = pale;
                break;
            case Attachment.none: case Attachment.instance: break;
        }
        s.style.paint.solid = s.closed();
    }
}

private bool makePart(ref const Stroke src, ref Stroke dest, Component c, Page page, bool keep)
{
    if (!c.valid() || c.kind == Attachment.none || src.component.kind != Attachment.none ||
        src.id != c.source || !src.editable() || src.maskFor) return false;
    Stroke s;
    if (c.kind == Attachment.instance)
    {
        Mapping map;
        map.page = page;
        map.offset = Point(c.dx,c.dy);
        if (!map.apply(src,s)) return false;
        s.coat = 0;
    }
    else
    {
        Track track;
        if (!track.measure(src)) return false;
        track.build(s,c,src.style.paint.stroke);
    }
    if (s.closed())
    {
        foreach (ref n; s.loop.nodes[0..s.loop.count]) if (!inPage(n.anchor,page)) return false;
    }
    else if (!inPage(s.a,page) || !inPage(s.b,page) || length(minus(s.a,s.b))<0.01) return false;
    if (keep)
    {
        if (s.closed()!=dest.closed()) return false;
        s.id = dest.id;
        s.name = dest.name;
        s.group = dest.group;
        if (c.local)
        {
            s.style = dest.style;
            s.dynamics = dest.dynamics;
            s.pressure = dest.pressure;
            s.taperFrom = dest.taperFrom;
            s.taperTo = dest.taperTo;
            s.gradient = dest.gradient;
            s.lighting = dest.lighting;
            if (s.gradient.active())
            {
                const move = minus(boundsOf(s).center(),boundsOf(dest).center());
                s.gradient.start = plus(s.gradient.start,move);
                s.gradient.end = plus(s.gradient.end,move);
                if (!s.gradient.valid()) return false;
            }
        }
    }
    s.component = c;
    dest = s;
    return true;
}


// Apply to a disposable candidate. The editor and Live both discard
// the whole buffer if a dependency, lock or page check fails.
bool changeParts(Stroke[] items, ref int count, ref const Members parts, PartAction action,
                 Component spec, ref LayerStack stack, ref uint seed, out int insertion)
{
    insertion = -1;
    if (!parts.count || count < 1 || count > items.length) return false;
    if (action == PartAction.create)
    {
        if (parts.count != 1 || spec.kind == Attachment.none) return false;
        int k;
        while (k < count && !parts.has(k)) ++k;
        if (k == count) return false;
        const src = items[k];
        spec.source = src.id;
        if (spec.kind != Attachment.instance)
        {
            Track track;
            if (!track.measure(src)) return false;
            spec.rest = track.span;
        }
        if (spec.spacing < 4 || spec.spacing > 160 || spec.density < 1 || spec.density > 12) return false;
        final switch (spec.kind)
        {
            case Attachment.sleeve: case Attachment.pendant: spec.pieces = 2; break;
            case Attachment.seam: spec.pieces = 1+cast(int)clamp(spec.rest*0.75/spec.spacing+0.5,1,64); break;
            case Attachment.hair: spec.pieces = spec.density+1; break;
            case Attachment.folds: spec.pieces = spec.density; break;
            case Attachment.pin: case Attachment.instance: spec.pieces = 1; break;
            case Attachment.none: return false;
        }
        if (count+spec.pieces > items.length) return false;
        enum wstring[8] names = [""w,"Sleeve"w,"Seam"w,"Fold"w,"Pendant"w,"Hair"w,"Pin"w,"Instance"w];
        ObjectName group = 0;
        foreach (j; 0 .. spec.pieces)
        {
            spec.index = j;
            auto dest = &items[count+j];
            if (!makePart(src,*dest,spec,stack.page,false)) return false;
            for (;; ++seed)
            {
                if (!seed || seed==uint.max) seed=1;
                if (!j) labelWithId(names[spec.kind],group,seed);
                bool taken;
                foreach (ref other;items[0..count+j])
                    if (other.id==seed || (!j && other.group==group)) { taken=true; break; }
                if (!taken) break;
            }
            dest.id = seed++;
            dest.group = group;
            labelWithId(names[spec.kind],dest.name,dest.id);
        }
        insertion = stack.place(items[0..count+spec.pieces],count,src.layer);
        if (insertion < 0) return false;
        count += spec.pieces;
        return true;
    }
    int matched;
    foreach (i; 0 .. count) if (parts.has(i))
    {
        auto dst = &items[i];
        auto recipe = dst.component;
        if (!dst.editable() || dst.maskFor || recipe.kind == Attachment.none) return false;
        ++matched;
        if (action == PartAction.detach) { dst.component = Component.init; continue; }
        if (action == PartAction.local) { dst.component.local = true; continue; }
        if (action == PartAction.inherit) recipe.local = false;
        const rank = stack.find(dst.layer);
        int root;
        while (root < count && items[root].id!=recipe.source) ++root;
        if (rank<0 || root==count || root==i || !makePart(items[root],*dst,recipe,stack.page,true)) return false;
        stack.bind(rank,*dst);
    }
    return matched==parts.count;
}

// The generated stops stay ordinary vector paint. Rebuilding always
// starts from the stored source color, never from a previous highlight.
private uint tint(uint a, uint b, int percent) nothrow
{
    const t = cast(uint)(percent < 0 ? 0 : percent > 100 ? 100 : percent);
    uint c;
    foreach (shift; [0,8,16])
        c |= ((((a>>shift)&255)*(100-t)+((b>>shift)&255)*t+50)/100)<<shift;
    return c;
}

bool illuminate(ref Stroke s, Lighting light) nothrow
{
    if (!light.valid() || light.material == Finish.none || !s.closed() ||
        !s.style.paint.solid || !s.editable() || s.maskFor) return false;
    const b = boundsOf(s);
    Mapping turn;
    turn.angle(light.angle);
    const dx = turn.cosine, dy = turn.sine;
    // Project the cubic extrema onto the chosen light axis. This keeps
    // a thin rim inside a round or oblique silhouette.
    auto projected = s;
    Point rotate(Point p) nothrow { return Point(p.x*dx+p.y*dy,p.y*dx-p.x*dy); }
    foreach (ref n; projected.loop.nodes[0..projected.loop.count])
    {
        n.anchor = rotate(n.anchor);
        n.incoming = rotate(n.incoming);
        n.outgoing = rotate(n.outgoing);
    }
    const edge = boundsOf(projected);
    if (edge.width() < 0.02 || b.height() < 0.02 || b.width() < 0.02) return false;
    const center = b.center();
    const origin = center.x*dx+center.y*dy;
    const key = light.material;
    const skin = key == Finish.skin, hair = key == Finish.hair, cloth = key == Finish.cloth;
    const leather = key == Finish.leather, metal = key == Finish.metal;
    const color = light.grade < 50 ? tint(light.base,0,(50-light.grade)*2) :
        tint(light.base,0xffffff,(light.grade-50)*2);
    Gradient g;
    uint first;
    if (key == Finish.contact)
    {
        // A separate closed patch can be placed at a contact point.
        const radius = (b.width() < b.height() ? b.width() : b.height())*0.5;
        g.kind = FillKind.radial;
        g.start = center;
        g.end = Point(center.x+radius,center.y);
        first = g.endColor = tint(color,0x15122e,50);
        g.startOpacity = light.shadow;
        g.interior = 2;
        g.middle[0] = ColorStop(light.split-light.feather*2,first,light.shadow*9/10);
        g.middle[1] = ColorStop(light.split+light.feather,first,light.shadow/4);
        g.endOpacity = 0;
    }
    else
    {
        g.kind = FillKind.linear;
        g.start = plus(center,Point(dx*(edge.left-origin),dy*(edge.left-origin)));
        g.end = plus(center,Point(dx*(edge.right-origin),dy*(edge.right-origin)));
        const shine = cloth ? light.shine/3 : skin ? light.shine*2/3 : metal ? light.shine*2 : light.shine;
        const bright = tint(color,skin ? 0xffe6ce : 0xfffbef,shine);
        const shade = tint(color,skin ? 0xb24351 : metal ? 0x111827 : 0x232041,
                                metal ? light.shadow*3/2 : light.shadow);
        const medium = tint(color,shade,skin ? 30 : 44);
        const bounce = tint(shade,skin ? 0xffac79 : 0x8bdce7,light.bounce);
        const rim = tint(bounce,0xfff1cf,light.rim);
        const band = light.split;
        const width = light.feather;
        first = hair || leather || metal ? tint(color,shade,20) : bright;
        g.interior = 6;
        g.middle[0] = ColorStop(hair ? 14 : leather ? 18 : metal ? 9 : 12,
                                 hair || leather || metal ? color : tint(bright,color,45));
        g.middle[1] = ColorStop(hair ? 18 : leather ? 21 : metal ? 15 : 24,
                                 hair || leather || metal ? bright : color);
        g.middle[2] = ColorStop(band-7,hair || leather ? color : metal ? shade : color);
        g.middle[3] = ColorStop(band,metal ? bright : medium);
        g.middle[4] = ColorStop(band+width,shade);
        g.middle[5] = ColorStop(94,bounce);
        g.endColor = rim;
        if (light.texture)
        {
            // Fixed integer mixing makes the same filaments stable at all zooms.
            uint state = light.seed+1;
            foreach (i, ref stop; g.middle[0..g.interior])
            {
                state = state*1664525u+1013904223u;
                const change = cast(int)(state>>24)-128;
                const gain = (hair || metal ? 3 : 2)*light.texture;
                const value = (change<0 ? -change : change)*gain/900;
                stop.rgb = tint(stop.rgb,change<0 ? shade : 0xfff3d9,value);
                if (i<2) stop.position += cast(int)((state>>15)%3)-1;
            }
        }
    }
    if (!g.valid()) return false;
    s.lighting = light;
    s.style.paint.fill = first;
    s.gradient = g;
    return true;
}

enum LightOp { shade, linked, bake, flat }
enum string[4] lightActions = ["shade","linked","bake","flat"];

struct LightChange
{
    Lighting recipe;
    LightOp operation;
    bool useColor;

    // Live and desktop previews edit exactly the declared set. For a
    // linked change require every group member including protected ones.
    bool apply(Stroke[] items, ref const Members parts) const nothrow
    {
        if (!parts.count || !recipe.valid()) return false;
        const group = operation == LightOp.linked;
        if (group && (!recipe.link || !useColor)) return false;
        int seen;
        foreach (i, ref s; items)
        {
            const selected = parts.has(cast(int)i);
            if (group && selected != (s.lighting.link == recipe.link)) return false;
            if (!selected) continue;
            if (!s.closed() || !s.editable() || s.maskFor || !s.style.paint.solid) return false;
            if (operation != LightOp.shade && s.lighting.material == Finish.none) return false;
            ++seen;
        }
        if (seen != parts.count) return false;
        foreach (i, ref s; items) if (parts.has(cast(int)i))
        {
            if (operation == LightOp.bake || operation == LightOp.flat)
            {
                if (operation == LightOp.flat)
                {
                    s.style.paint.fill = s.lighting.base;
                    s.gradient = Gradient.init;
                }
                s.lighting = Lighting.init;
                continue;
            }
            Lighting source = group ? s.lighting : recipe;
            source.base = useColor ? recipe.base :
                (s.lighting.material == Finish.none ? s.style.paint.fill : s.lighting.base);
            if (!illuminate(s,source)) return false;
        }
        return true;
    }
}

// Mix each enabled paint color with white or black. Opacity, pressure,
// control points, gradient geometry and inactive paint remain independent.
struct Tone
{
    int percent;
    bool stroke, fill;

    bool valid() const nothrow
    {
        return percent >= -100 && percent <= 100 && percent != 0 && (stroke || fill);
    }

    private uint mix(uint rgb) const nothrow
    {
        const amount = cast(uint)(percent < 0 ? -percent : percent);
        const base = percent > 0 ? 255*amount : 0;
        uint result;
        foreach (shift; 0 .. 3)
        {
            const c = (rgb >> (shift*8)) & 255;
            result |= ((c*(100-amount)+base+50)/100) << (shift*8);
        }
        return result;
    }

    bool apply(ref Stroke s) const nothrow { return adjustPaint(this,s); }
}

struct HueShift
{
    int degrees;
    bool stroke, fill;

    bool valid() const nothrow
    {
        return degrees >= -180 && degrees <= 180 && degrees != 0 && (stroke || fill);
    }

    // Rotate within the six hue sectors while keeping the channel extrema.
    // Work in degrees times chroma until the final 8-bit channel rounding.
    private uint mix(uint rgb) const nothrow
    {
        const r = cast(int)(rgb >> 16 & 255);
        const g = cast(int)(rgb >> 8 & 255);
        const b = cast(int)(rgb & 255);
        const rgMin = r < g ? r : g, rgMax = r > g ? r : g;
        const low = rgMin < b ? rgMin : b, high = rgMax > b ? rgMax : b;
        const delta = high-low;
        if (!delta) return rgb;

        const sector = 60*delta;
        const base = high == r ? 60*(g-b) :
                     high == g ? 2*sector+60*(b-r) : 4*sector+60*(r-g);
        const angle = (base + (degrees+360)*delta) % (6*sector);
        const offset = angle % sector;
        const up = low + (offset+30)/60, down = low + (sector-offset+30)/60;
        switch (angle/sector)
        {
            case 0: return (high<<16) | (up<<8) | low;
            case 1: return (down<<16) | (high<<8) | low;
            case 2: return (low<<16) | (high<<8) | up;
            case 3: return (low<<16) | (down<<8) | high;
            case 4: return (up<<16) | (low<<8) | high;
            default: return (high<<16) | (low<<8) | down;
        }
    }

    bool apply(ref Stroke s) const nothrow { return adjustPaint(this,s); }
}

struct Saturation
{
    int percent;
    bool stroke, fill;

    bool valid() const nothrow
    {
        return percent >= -100 && percent <= 100 && percent != 0 && (stroke || fill);
    }

    private uint mix(uint rgb) const nothrow
    {
        // At fixed HSL lightness, the widest possible channel range touches
        // either 0 or 255. Interpolate to that range or to gray and round once.
        int low = 255, high = 0;
        foreach (shift; 0 .. 3)
        {
            const c = cast(int)(rgb >> (shift*8) & 255);
            if (c < low) low = c;
            if (c > high) high = c;
        }
        const span = high-low, sum = low+high;
        if (!span) return rgb;
        const limit = sum <= 255 ? sum : 510-sum;
        const scaled = percent < 0 ? span*(100+percent) : span*100+(limit-span)*percent;
        const half = span*100;
        uint result;
        foreach (shift; 0 .. 3)
        {
            const c = cast(int)(rgb >> (shift*8) & 255);
            const value = (sum*half+(2*c-sum)*scaled+half)/(2*half);
            result |= cast(uint)value << (shift*8);
        }
        return result;
    }

    bool apply(ref Stroke s) const nothrow { return adjustPaint(this,s); }
}

// Apply every adjustment to the same active paint channels.
private bool adjustPaint(T)(ref const T settings, ref Stroke s) nothrow
{
    if (!settings.valid()) return false;
    auto paint = &s.style.paint;
    const line = settings.stroke && paint.outline;
    const body = settings.fill && s.loop.count && paint.solid;
    if (line) paint.stroke = settings.mix(paint.stroke);
    if (body)
    {
        paint.fill = settings.mix(paint.fill);
        auto g = &s.gradient;
        if (g.kind != FillKind.solid)
        {
            g.endColor = settings.mix(g.endColor);
            foreach (ref stop; g.middle[0..g.interior]) stop.rgb = settings.mix(stop.rgb);
        }
    }
    return line || body;
}

Tone toneChannels(const(Stroke)[] items, ref const Members parts)
{
    Tone channels;
    int seen;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
    {
        if (!s.editable() || s.maskFor) return Tone.init;
        if (s.style.paint.outline) channels.stroke = true;
        if (s.closed() && s.style.paint.solid) channels.fill = true;
        ++seen;
    }
    return seen == parts.count ? channels : Tone.init;
}

bool reverseFills(Stroke[] items, ref const Members parts)
{
    if (!editableGradients(items,parts)) return false;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
        s.gradient.reverse(s.style.paint.fill);
    return true;
}

enum AppearanceResult { invalid, kind, range, same, changed }

// Work on a private candidate. Callers discard it on any failed target.
// The source can be a copied path or a separate object from the live scene.
AppearanceResult applyAppearance(Stroke[] items, ref const Members parts, ref const Stroke source)
{
    if (!parts.count || items.length > maxCurves || !source.editable() || source.maskFor)
        return AppearanceResult.invalid;
    const gradient = source.gradient.active();
    Bounds original;
    if (gradient) original = boundsOf(source);
    int seen;
    bool changed;
    foreach (i, ref dest; items)
    {
        if (!parts.has(cast(int)i)) continue;
        ++seen;
        if (!dest.editable() || dest.maskFor) return AppearanceResult.invalid;
        if (source.closed() != dest.closed()) return AppearanceResult.kind;
        Gradient fill = source.gradient;
        if (gradient)
        {
            const box = boundsOf(dest);
            if (original.width() < 1e-9 || original.height() < 1e-9 ||
                box.width() < 1e-9 || box.height() < 1e-9) return AppearanceResult.range;
            if (original != box)
            {
                Mapping m;
                m.pivot = Point(original.left,original.top);
                m.offset = Point(box.left-original.left,box.top-original.top);
                m.sx = box.width()/original.width();
                m.sy = box.height()/original.height();
                fill.start = m.map(fill.start);
                fill.end = m.map(fill.end);
                if (!fill.valid()) return AppearanceResult.range;
            }
        }
        if (dest.style == source.style && dest.lighting == source.lighting && dest.dynamics == source.dynamics && dest.pressure == source.pressure &&
            dest.taperFrom == source.taperFrom && dest.taperTo == source.taperTo &&
            dest.gradient == fill) continue;
        dest.style = source.style;
        dest.lighting = source.lighting;
        dest.dynamics = source.dynamics;
        dest.pressure = source.pressure;
        dest.taperFrom = source.taperFrom;
        dest.taperTo = source.taperTo;
        dest.gradient = fill;
        changed = true;
    }
    if (seen != parts.count) return AppearanceResult.invalid;
    return changed ? AppearanceResult.changed : AppearanceResult.same;
}

// The source is part of the selection. Only copy color stops, including
// the start color stored on Paint. The destination owns the axis and kind.
bool matchStops(Stroke[] items, ref const Members parts, int source)
{
    if (parts.count < 2 || !parts.has(source) || !editableGradients(items,parts)) return false;
    const g = items[source].gradient;
    const first = items[source].style.paint.fill;
    foreach (i, ref s; items) if (i != source && parts.has(cast(int)i))
    {
        Gradient result = g;
        result.kind = s.gradient.kind;
        result.start = s.gradient.start;
        result.end = s.gradient.end;
        s.gradient = result;
        s.style.paint.fill = first;
    }
    return true;
}

// Allow handles outside the page, using the same limits as stored gradients.
bool setGradientAxis(Stroke[] items, ref const Members parts, Point start, Point end)
{
    if (!Gradient(FillKind.linear,0,start,end).valid() || !editableGradients(items,parts)) return false;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
    {
        s.gradient.start = start;
        s.gradient.end = end;
    }
    return true;
}

enum CoatState { invalid, separate, combined }

CoatState coatState(const(Stroke)[] items, ref const Members parts)
{
    if (parts.count < 2) return CoatState.invalid;
    int first = -1, found;
    bool together = true;
    foreach (i, ref s; items) if (parts.has(cast(int)i))
    {
        if (first < 0) first = cast(int)i;
        if (i != first+found || !s.editable() || !s.sameInk(items[first])) return CoatState.invalid;
        if (!s.coat || s.coat != items[first].coat) together = false;
        ++found;
    }
    if (found != parts.count) return CoatState.invalid;
    return together ? CoatState.combined : CoatState.separate;
}

bool assignCoat(Stroke[] items, ref const Members parts, bool share)
{
    uint id;
    if (share)
    {
        const state = coatState(items,parts);
        if (state == CoatState.invalid) return false;
        if (state == CoatState.combined) return true;
        id = freshCoat(items);
        if (!id) return false;
    }
    else
    {
        int found;
        foreach (i, ref s; items) if (parts.has(cast(int)i))
        {
            if (!s.editable() || s.closed()) return false;
            ++found;
        }
        if (!found || found != parts.count) return false;
    }
    foreach (i, ref s; items) if (parts.has(cast(int)i)) s.coat = id;
    return true;
}

struct Marquee
{
    Point start, end;
    Selection before;
    bool additive;

    Bounds box() const
    {
        Bounds b;
        b.includePoint(start);
        b.includePoint(end);
        return b;
    }

    Selection inside(const(Stroke)[] items) const
    {
        const area = box();
        Selection result;
        if (additive) result = before;
        if (area.width() < 1e-8 || area.height() < 1e-8) return result;
        foreach (i, ref s; items)
        {
            if (!s.editable() || !s.layerOpacity) continue;
            const b = boundsOf(s);
            if (b.left >= area.left && b.right <= area.right &&
                b.top >= area.top && b.bottom <= area.bottom) result.add(cast(int)i);
        }
        return result;
    }
}

void labelCopy(ref const Stroke original, ref Stroke s, uint id)
{
    s.id = id;
    labelWithId(original.label(),s.name,id);
}

void labelWithId(const(wchar)[] originalName, ref ObjectName dest, uint id)
{
    uint div = 1;
    int digits = 1;
    while (id/div >= 10) { div *= 10; ++digits; }
    int limit = nameLimit-digits-2;
    if (limit > originalName.length) limit = cast(int)originalName.length;
    if (limit && originalName[limit-1] >= 0xd800 && originalName[limit-1] <= 0xdbff) --limit;
    foreach (i; 0 .. limit) dest[i] = originalName[i];
    dest[limit++] = ' ';
    dest[limit++] = '#';
    for (; div; div /= 10) dest[limit++] = cast(wchar)('0'+id/div%10);
    dest[limit..$] = 0;
}
