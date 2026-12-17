// SPDX-License-Identifier: 0BSD
module studio.document;

import core.sys.windows.winnls : MultiByteToWideChar, WideCharToMultiByte, CP_UTF8, MB_ERR_INVALID_CHARS;
import studio.curves;
import studio.layers;
import studio.view;
import studio.contour;
import studio.platform.files;

// Shared producer version for the editor, assistant and exported records.
enum studioVersion = "0.281.0";
// One complete UTF-8 Live line including its newline. Allow full ID sets
// with ten-digit IDs, plus coordinates for an eraser stroke.
// Worst case includes 2,048 pairs of source and copy IDs or 128 named
// layer rows. Keep this bound common to the endpoint, client and tests.
enum liveLineBytes = 64*1024;
enum signature = "GenesisArtStudio 1";
enum RecordForm { plain, states, groups, opacity, gradients, stops, coats, ranges, pressures, either }
enum string[4] profiles = ["even","start","end","both"];

struct Document
{
    LayerStack layers;
    Stroke[maxCurves] items;
    int count;
    const(Stroke)[] content() const { return items[0..count]; }

    // A failed preview must preserve the previous comparison, including its
    // geometry. Validate before copying into this reusable document buffer.
    Placement previewVariants(const(Stroke)[] source, ref const LayerStack stack, const(uint)[] ids)
    {
        if (source.length > items.length) return Placement.invalid;
        const plan = stack.variantPlan(source,ids);
        if (plan != Placement.ready && plan != Placement.unchanged) return plan;
        layers = stack;
        count = cast(int)source.length;
        foreach (i, ref s; source) items[i] = s;
        if (plan == Placement.ready) return layers.setVariants(items[0..count],ids);
        return plan;
    }
}

// Windows threads can start with the x87 significand limited to 53 bits.
// Scope the 64-bit precision setting to the decimal conversion itself.
private ushort precision()
{
    ushort saved;
    asm { fnstcw saved; }
    ushort wide = cast(ushort)(saved | 0x300);
    asm { fldcw wide; }
    return saved;
}

private void restore(ushort saved)
{
    asm { fldcw saved; }
}

// No locale or runtime formatting dependency. Write into a bounded buffer.
struct Writer
{
    char[] buffer;
    size_t used;
    bool failed;

    void put(char c)
    {
        if (used == buffer.length) failed = true;
        else buffer[used++] = c;
    }

    void add(const(char)[] s)
    {
        if (s.length > buffer.length-used) { failed = true; return; }
        foreach (c; s) buffer[used++] = c;
    }

    void number(uint n)
    {
        if (n >= 10) number(n/10);
        put(cast(char)('0'+n%10));
    }

    void lineWidth(float width)
    {
        if (!validWidth(width)) { failed = true; return; }
        const whole = cast(uint)width;
        number(whole);
        if (whole != width) add(".5");
    }

    void stopsOf(ref const Gradient g, uint first)
    {
        number(g.count());
        foreach (i; 0 .. g.count())
        {
            const stop = g.at(i,first);
            put(' '); number(stop.position);
            put(' '); color(stop.rgb);
            put(' '); number(stop.opacity);
        }
    }

    void color(uint rgb)
    {
        put('#');
        foreach_reverse (i; 0 .. 6) put("0123456789ABCDEF"[(rgb >> (4*i)) & 15]);
    }

    void envelope(ref const Dynamics d)
    {
        add("dynamics "); decimal(d.start); put(' '); decimal(d.end);
        foreach (p; d.levels) { put(' '); number(p); }
        foreach (p; d.stops) { put(' '); number(p); }
        foreach (p; [d.response,d.floor,d.entry,d.exit,d.variation,d.seed]) { put(' '); number(p); }
    }

    void name(const(wchar)[] s, bool xml = false)
    {
        if (!validName(s)) { failed = true; return; }
        char[4*nameLimit] utf = void;
        const len = WideCharToMultiByte(CP_UTF8,0,s.ptr,cast(int)s.length,utf.ptr,utf.length,null,null);
        if (!len) { failed = true; return; }
        foreach (c; utf[0..len])
        {
            if (xml && c == '&') add("&amp;");
            else if (xml && c == '<') add("&lt;");
            else if (xml && c == '>') add("&gt;");
            else put(c);
        }
    }

    // Use x87 extended precision for the intermediate decimal scaling.
    // 18 significant digits leave guard digits for the binary64 round trip.
    void decimal(double value)
    {
        if (!(value >= -1e8 && value <= 1e8)) { failed = true; return; }
        if (value < 0) { put('-'); value = -value; }
        if (value == cast(uint)value) { number(cast(uint)value); return; }
        const saved = precision();
        scope(exit) restore(saved);
        real x = value;
        int pos = 1;
        while (x >= 10) { x /= 10; ++pos; }
        while (x < 1) { x *= 10; --pos; }
        auto scaled = cast(long)(x*100_000_000_000_000_000.0L+0.5L);
        if (scaled == 1_000_000_000_000_000_000L) { ++pos; scaled /= 10; }
        char[18] digits = void;
        foreach_reverse (i; 0 .. 18)
        {
            digits[i] = cast(char)('0'+scaled%10);
            scaled /= 10;
        }
        int end = 18;
        while (end > 1 && digits[end-1] == '0') --end;
        const scientific = pos < -5;
        const exponent = 1-pos;
        if (scientific) pos = 1;
        if (pos <= 0) { add("0."); foreach (i; 0 .. -pos) put('0'); }
        foreach (i; 0 .. end)
        {
            if (i && i == pos) put('.');
            put(digits[i]);
        }
        foreach (i; end .. pos) put('0');
        if (scientific) { add("e-"); number(exponent); }
    }

    void point(Point p)
    {
        put(' '); decimal(p.x); put(' '); decimal(p.y);
    }
}

void writeLayers(ref Writer w, ref const LayerStack layers, bool full = false)
{
    const includeEyes = full || layers.page != Page.init || layers.hiddenFolders();
    const includeFolder = includeEyes || layers.folders();
    const includeMask = includeFolder || layers.masked();
    const includeClip = includeMask || layers.clipping();
    const includeBlend = includeClip || layers.blended();
    const includeOpacity = includeBlend || layers.translucent();
    w.add("layers "); w.number(layers.count); w.put('\n');
    foreach (ref row; layers.rows[0..layers.count])
    {
        w.add("layer "); w.number(row.id);
        w.add(row.hidden ? " hidden " : " visible ");
        w.add(row.locked ? "locked" : "editable");
        if (includeEyes) w.add(row.folderHidden ? " folder-hidden on" : " folder-hidden off");
        if (includeFolder)
        {
            if (!row.folder[0]) w.add(" folder none");
            else
            {
                w.add(row.collapsed ? " folder closed \"" : " folder open \"");
                w.name(row.folderLabel()); w.put('"');
            }
        }
        if (includeMask) { w.add(" mask "); w.add(maskNames[row.mask]); }
        if (includeClip) w.add(row.clipped ? " clip on" : " clip off");
        if (includeBlend) { w.add(" blend "); w.add(blendNames[row.blend]); }
        if (includeOpacity) { w.add(" opacity "); w.number(row.opacity); }
        w.add(" \"");
        w.name(row.label()); w.add("\"\n");
    }
}

bool serialize(ref Writer w, const(Stroke)[] items, LayerStack layers = LayerStack.init)
{
    if (items.length > maxCurves || !layers.valid() || !layers.ordered(items)) return false;
    bool halves, dynamics, lighting, parts;
    bool states, groups, opacity, gradients, stops, coats, ranges, pressures;
    foreach (ref s; items)
    {
        if (!validWidth(s.style.width)) return false;
        if (s.style.width != cast(int)s.style.width) halves = true;
        if (!s.editable()) states = true;
        if (s.group[0]) states = groups = true;
        if (s.style.paint.translucent()) states = groups = opacity = true;
        if (!s.gradient.valid() || (!s.closed() && s.gradient.active())) return false;
        if (s.gradient.active()) states = groups = opacity = gradients = true;
        if (s.gradient.extended()) stops = true;
        if (s.coat > maxCurves || (s.closed() && s.coat)) return false;
        if (!s.component.valid() || (s.component.source && s.id == s.component.source)) return false;
        if (s.component.kind != Attachment.none) parts = lighting = dynamics = halves = true;
        if (!s.lighting.valid()) return false;
        if (s.lighting.material != Finish.none)
        {
            if (!s.closed()) return false;
            lighting = dynamics = halves = true;
        }
        if (!s.dynamics.valid(s.closed())) return false;
        if (s.dynamics != Dynamics.init) dynamics = halves = true;
        if (!s.validTaper() || !s.pressure.valid(s.closed())) return false;
        if (!s.pressure.flat()) states = groups = opacity = gradients = stops = coats = ranges = pressures = true;
        if (s.clippedTaper()) states = groups = opacity = gradients = stops = coats = ranges = true;
        if (s.coat) states = groups = opacity = gradients = stops = coats = true;
    }
    const layered = halves || layers != LayerStack.init;
    if (layered) states = groups = opacity = gradients = stops = coats = ranges = pressures = true;
    w.add(parts ? "GenesisArtStudio 22" : lighting ? "GenesisArtStudio 21" : dynamics ? "GenesisArtStudio 20" : halves ? "GenesisArtStudio 19" :
          !layers.page.preset() ? "GenesisArtStudio 18" : layers.page != Page.init ? "GenesisArtStudio 17" :
          layers.hiddenFolders() ? "GenesisArtStudio 16" :
          layers.folders() ? "GenesisArtStudio 15" : layers.masked() ? "GenesisArtStudio 14" : layers.clipping() ? "GenesisArtStudio 13" :
          layers.blended() ? "GenesisArtStudio 12" : layers.translucent() ? "GenesisArtStudio 11" :
          layered ? "GenesisArtStudio 10" : pressures ? "GenesisArtStudio 9" : ranges ? "GenesisArtStudio 8" :
          coats ? "GenesisArtStudio 7" : stops ? "GenesisArtStudio 6" :
          gradients ? "GenesisArtStudio 5" : opacity ? "GenesisArtStudio 4" :
          groups ? "GenesisArtStudio 3" : states ? "GenesisArtStudio 2" : signature);
    w.add("\ncanvas "); w.number(layers.page.width); w.put(' '); w.number(layers.page.height);
    w.add("\nobjects ");
    w.number(cast(uint)items.length);
    w.put('\n');
    if (layered) writeLayers(w,layers,halves);
    foreach (ref s; items)
    {
        if (layered) { w.add("\non "); w.number(s.layer); }
        w.add(s.closed() ? "\nshape " : "\ncurve ");
        w.number(s.id);
        w.add(" \""); w.name(s.label()); w.add("\"\n  ");
        if (states)
        {
            w.add(s.hidden ? "state hidden " : "state visible ");
            w.add(s.locked ? "locked\n  " : "editable\n  ");
        }
        if (groups)
        {
            if (s.group[0])
            {
                w.add("group \""); w.name(s.groupName()); w.add("\"\n  ");
            }
            else w.add("group -\n  ");
        }
        if (opacity)
        {
            const paint = s.style.paint;
            if (paint.strokeOpacity < 0 || paint.strokeOpacity > 100 ||
                paint.fillOpacity < 0 || paint.fillOpacity > 100) return false;
            w.add("opacity "); w.number(paint.strokeOpacity); w.put(' ');
            w.number(paint.fillOpacity); w.add("\n  ");
        }
        if (coats)
        {
            w.add("coat "); w.number(s.coat); w.add("\n  ");
        }
        if (ranges)
        {
            w.add("range "); w.decimal(s.taperFrom); w.put(' '); w.decimal(s.taperTo); w.add("\n  ");
        }
        if (pressures)
        {
            w.add("pressure "); w.decimal(s.pressure.start); w.put(' '); w.decimal(s.pressure.end);
            foreach (level; s.pressure.levels) { w.put(' '); w.number(level); }
            w.add("\n  ");
        }
        if (parts)
        {
            const c = s.component;
            w.add("part "); w.add(attachmentKeys[c.kind]);
            if (c.kind != Attachment.none)
            {
                w.put(' '); w.number(c.source);
                foreach (v; [c.index,c.pieces,c.width,c.spacing,c.density,c.gravity,c.dx+8192,c.dy+8192])
                { w.put(' '); w.number(v); }
                w.put(' '); w.decimal(c.rest);
                w.put(' '); w.number(c.local);
            }
            w.add("\n  ");
        }
        if (lighting)
        {
            w.add("light "); w.add(finishKeys[s.lighting.material]);
            if (s.lighting.material != Finish.none)
            {
                w.put(' '); w.color(s.lighting.base);
                static foreach (f; lightFields)
                {
                    w.put(' '); w.number(__traits(getMember,s.lighting,f));
                }
            }
            w.add("\n  ");
        }
        if (dynamics) { w.envelope(s.dynamics); w.add("\n  "); }
        w.add("width ");
        w.lineWidth(s.style.width); w.add(" taper "); w.add(profiles[s.style.profile]);
        const p = s.style.paint;
        w.add("\n  stroke "); w.color(p.stroke); w.add(p.outline ? " on" : " off");
        w.add(" fill "); w.color(p.fill); w.add(p.solid ? " on\n" : " off\n");
        if (gradients)
        {
            const g = s.gradient;
            w.add("  gradient ");
            if (!g.active()) w.add("solid");
            else
            {
                w.add(g.kind == FillKind.radial ? "radial " : "linear ");
                w.color(g.endColor); w.point(g.start); w.point(g.end);
                if (stops)
                {
                    w.add("\n  stops "); w.stopsOf(g,p.fill);
                }
            }
            w.put('\n');
        }
        if (s.closed())
        {
            w.add("  nodes "); w.number(s.loop.count); w.put('\n');
            foreach (i; 0 .. s.loop.count)
            {
                const n = &s.loop.nodes[i];
                w.add("  node"); w.point(n.anchor); w.add("  "); w.point(n.incoming);
                w.add("  "); w.point(n.outgoing); w.put('\n');
            }
        }
        else
        {
            w.add("  cubic"); w.point(s.a); w.add("  "); w.point(s.h1);
            w.add("  "); w.point(s.h2); w.add("  "); w.point(s.b); w.put('\n');
        }
    }
    w.add("\nend\n");
    return !w.failed;
}

private bool space(char c) { return c == ' ' || c == '\t' || c == '\n' || c == '\r'; }
private bool digit(char c) { return c >= '0' && c <= '9'; }

struct Reader
{
    const(char)[] text;
    size_t pos;
    bool failed;

    void skip() { while (pos < text.length && space(text[pos])) ++pos; }

    const(char)[] token()
    {
        skip();
        const a = pos;
        while (pos < text.length && !space(text[pos])) ++pos;
        if (a == pos || pos-a > 64) { failed = true; return null; }
        return text[a..pos];
    }

    bool take(string expected)
    {
        const s = token();
        if (s.length != expected.length) return false;
        foreach (i,c; s) if (c != expected[i]) return false;
        return true;
    }

    uint number(uint limit)
    {
        const s = token();
        ulong value;
        foreach (c; s)
        {
            if (!digit(c)) { failed = true; return 0; }
            value = value*10+c-'0';
            if (value > limit) { failed = true; return 0; }
        }
        return cast(uint)value;
    }

    // Only the stroke-width field admits halves. Other counts, canvas
    // sizes and legacy document widths retain their integer grammar.
    float lineWidth(bool halves = true)
    {
        auto word = token();
        const half = halves && word.length > 2 && word[$-2..$] == ".5";
        if (half) word = word[0..$-2];
        uint whole;
        foreach (c; word)
        {
            if (!digit(c)) { failed = true; return 0; }
            whole = whole*10+c-'0';
            if (whole > maxWidth) { failed = true; return 0; }
        }
        const value = whole + (half ? 0.5f : 0f);
        if (!validWidth(value)) { failed = true; return 0; }
        return value;
    }

    bool envelope(ref Dynamics d)
    {
        if (!take("dynamics")) return false;
        d.start = decimal();
        d.end = decimal();
        foreach (ref p; d.levels) p = cast(ubyte)number(100);
        foreach (ref p; d.stops) p = cast(ubyte)number(100);
        static foreach (field; ["response","floor","entry","exit","variation","seed"])
            __traits(getMember,d,field) = cast(ubyte)number(100);
        return !failed && d.valid();
    }

    bool name(ref ObjectName name)
    {
        skip();
        if (pos == text.length || text[pos++] != '"') return false;
        const start = pos;
        while (pos < text.length && text[pos] != '"') ++pos;
        const n = pos-start;
        if (!n || n > nameLimit*4 || pos == text.length ||
            ++pos == text.length || !space(text[pos])) return false;
        const length = MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,text.ptr+start,
                                          cast(int)n,name.ptr,nameLimit);
        return length && validName(name[0..length]);
    }

    double decimal()
    {
        auto s = token();
        if (!s.length) return 0;
        size_t i;
        const negative = s[0] == '-';
        if (negative) ++i;
        const saved = precision();
        scope(exit) restore(saved);
        real x = 0;
        int exponent;
        bool dot, seen;
        for (; i < s.length; ++i)
        {
            const c = s[i];
            if (c == '.' && !dot) { dot = true; continue; }
            if (!digit(c)) break;
            x = x*10+(c-'0');
            seen = true;
            if (dot) --exponent;
        }
        if (!seen) { failed = true; return 0; }
        if (i != s.length)
        {
            if (s[i++] != 'e' || i == s.length) { failed = true; return 0; }
            const minus = s[i] == '-';
            if (minus) ++i;
            if (i == s.length) { failed = true; return 0; }
            int power;
            for (; i < s.length; ++i)
            {
                if (!digit(s[i]) || power > 40) { failed = true; return 0; }
                power = power*10+(s[i]-'0');
            }
            if (power > 350) { failed = true; return 0; }
            exponent += minus ? -power : power;
        }
        while (exponent < 0) { x /= 10; ++exponent; }
        while (exponent > 0) { x *= 10; --exponent; }
        if (x > 1e8L || (x != 0 && cast(double)x == 0)) { failed = true; return 0; }
        return cast(double)(negative ? -x : x);
    }

    Point point()
    {
        const x = decimal();
        return Point(x,decimal());
    }

    bool rgb(ref uint color)
    {
        const s = token();
        if (s.length != 7 || s[0] != '#') return false;
        color = 0;
        foreach (c; s[1..$])
        {
            if (digit(c)) color = color*16 + c-'0';
            else if (c >= 'A' && c <= 'F') color = color*16 + c-'A'+10;
            else if (c >= 'a' && c <= 'f') color = color*16 + c-'a'+10;
            else return false;
        }
        return true;
    }

    bool readGradient(ref Gradient g)
    {
        g = Gradient.init;
        const mark = pos;
        if (take("solid")) return true;
        pos = mark;
        if (take("linear")) g.kind = FillKind.linear;
        else
        {
            pos = mark;
            if (!take("radial")) return false;
            g.kind = FillKind.radial;
        }
        if (!rgb(g.endColor)) return false;
        g.start = point();
        g.end = point();
        return !failed && g.valid();
    }

    // The full ordered list is shared with Live. Files also keep the start
    // and end RGB fields, and conflicting duplicate colors are invalid.
    bool readStops(ref Gradient g, ref uint first, bool checkColors)
    {
        const n = cast(int)number(maxStops);
        if (!g.active() || failed || n < 2) return false;
        foreach (ref slot; g.middle) slot = ColorStop.init;
        g.interior = n-2;
        foreach (i; 0 .. n)
        {
            ColorStop stop;
            stop.position = number(100);
            if (!rgb(stop.rgb)) return false;
            stop.opacity = number(100);
            if (failed) return false;
            if (!i)
            {
                if (stop.position != 0 || (checkColors && stop.rgb != first)) return false;
                first = stop.rgb;
                g.startOpacity = stop.opacity;
            }
            else if (i == n-1)
            {
                if (stop.position != 100 || (checkColors && stop.rgb != g.endColor)) return false;
                g.endColor = stop.rgb;
                g.endOpacity = stop.opacity;
            }
            else g.middle[i-1] = stop;
        }
        return g.valid();
    }

    bool paint(ref uint color, ref bool enabled)
    {
        if (!rgb(color)) return false;
        const start = pos;
        enabled = take("on");
        if (enabled) return true;
        pos = start;
        return take("off");
    }

    // Construction shorthand is for Live only. Drawing files always use
    // explicit cubic nodes, including after a preset has been edited.
    private bool construct(ref Contour loop, Page page)
    {
        const a = point(), b = point();
        if (failed || !inPage(a,page) || !inPage(b,page) || a.x == b.x || a.y == b.y) return false;
        const start = pos;
        if (take("box")) { loop.box(a,b,false); return true; }
        pos = start;
        if (take("oval")) { loop.box(a,b,true); return true; }
        pos = start;
        if (take("rounded"))
        {
            const radius = number(45);
            if (radius < 5) return false;
            loop.roundedBox(a,b,radius);
            return true;
        }
        pos = start;
        if (take("polygon"))
        {
            const sides = number(maxNodes);
            if (sides < 3) return false;
            loop.polygon(a,b,sides);
            return true;
        }
        pos = start;
        if (!take("star")) return false;
        const tips = number(8);
        const depth = number(90);
        if (tips < 4 || depth < 35) return false;
        loop.polygon(a,b,2*tips,100-depth);
        return true;
    }

    bool item(ref Stroke s, RecordForm form = RecordForm.plain, Page page = Page.init, bool allowPreset = false, bool halves = false, bool dynamicInk = false, bool lighting = false, bool parts = false)
    {
        size_t start = pos;
        const shape = take("shape");
        if (!shape) { pos = start; if (!take("curve")) return false; }
        s = Stroke.init;
        s.id = number(uint.max-1);
        if (!s.id || !name(s.name)) return false;
        start = pos;
        if (form != RecordForm.plain && take("state"))
        {
            start = pos;
            s.hidden = take("hidden");
            if (!s.hidden) { pos = start; if (!take("visible")) return false; }
            start = pos;
            s.locked = take("locked");
            if (!s.locked) { pos = start; if (!take("editable")) return false; }
        }
        else
        {
            if (form != RecordForm.plain && form != RecordForm.either) return false;
            pos = start;
        }
        start = pos;
        if (form >= RecordForm.groups && take("group"))
        {
            skip();
            if (pos < text.length && text[pos] == '-')
            {
                if (!take("-")) return false;
            }
            else if (!name(s.group)) return false;
        }
        else
        {
            if (form >= RecordForm.groups && form != RecordForm.either) return false;
            pos = start;
        }
        start = pos;
        if (form >= RecordForm.opacity && take("opacity"))
        {
            s.style.paint.strokeOpacity = number(100);
            s.style.paint.fillOpacity = number(100);
            if (failed) return false;
        }
        else
        {
            if (form >= RecordForm.opacity && form != RecordForm.either) return false;
            pos = start;
        }
        start = pos;
        if (form >= RecordForm.coats && take("coat"))
        {
            s.coat = number(maxCurves);
            if (failed || (shape && s.coat)) return false;
        }
        else
        {
            if (form >= RecordForm.coats && form != RecordForm.either) return false;
            pos = start;
        }
        start = pos;
        if (form >= RecordForm.ranges && take("range"))
        {
            s.taperFrom = decimal();
            s.taperTo = decimal();
            if (failed) return false;
        }
        else
        {
            if (form >= RecordForm.ranges && form != RecordForm.either) return false;
            pos = start;
        }
        start = pos;
        if (form >= RecordForm.pressures && take("pressure"))
        {
            s.pressure.start = decimal();
            s.pressure.end = decimal();
            foreach (ref level; s.pressure.levels) level = cast(ubyte)number(100);
            if (failed) return false;
        }
        else
        {
            if (form == RecordForm.pressures) return false;
            pos = start;
        }
        if (parts)
        {
            if (!take("part")) return false;
            const key = token();
            int mode = -1;
            foreach (i,k; attachmentKeys) if (key == k) mode = cast(int)i;
            if (mode < 0) return false;
            if (mode)
            {
                auto c = &s.component;
                c.kind = cast(Attachment)mode;
                c.source = number(uint.max-1);
                c.index = number(64);
                c.pieces = number(65);
                c.width = number(320);
                c.spacing = number(160);
                c.density = number(12);
                c.gravity = number(100);
                c.dx = cast(int)number(16384)-8192;
                c.dy = cast(int)number(16384)-8192;
                c.rest = decimal();
                c.local = number(1)!=0;
                if (failed || !c.valid() || c.source==s.id) return false;
            }
        }
        if (lighting)
        {
            if (!take("light")) return false;
            const key = token();
            int foundMode = -1;
            foreach (j,k; finishKeys) if (key == k) foundMode = cast(int)j;
            if (foundMode < 0) return false;
            s.lighting.material = cast(Finish)foundMode;
            if (foundMode)
            {
                if (!rgb(s.lighting.base)) return false;
                static foreach (i,f; lightFields)
                    __traits(getMember,s.lighting,f) = number(lightMax[i]);
                if (failed || !s.lighting.valid()) return false;
            }
        }
        if (dynamicInk && !envelope(s.dynamics)) return false;
        if (!take("width")) return false;
        s.style.width = lineWidth(halves || form == RecordForm.either);
        if (s.style.width < minWidth || !take("taper")) return false;
        start = pos;
        bool found;
        foreach (i,p; profiles)
        {
            pos = start;
            if (take(p)) { s.style.profile = cast(Profile)i; found = true; break; }
        }
        auto p = &s.style.paint;
        if (!found || !take("stroke") || !paint(p.stroke,p.outline) ||
            !take("fill") || !paint(p.fill,p.solid) || (!p.outline && (!shape || !p.solid))) return false;
        start = pos;
        if (form >= RecordForm.gradients && take("gradient"))
        {
            if (!readGradient(s.gradient) || (!shape && s.gradient.active())) return false;
            if (s.gradient.active() && form >= RecordForm.stops)
            {
                const mark = pos;
                if (take("stops"))
                {
                    if (!readStops(s.gradient,p.fill,true)) return false;
                }
                else if (form != RecordForm.either) return false;
                else pos = mark;
            }
        }
        else
        {
            if (form >= RecordForm.gradients && form != RecordForm.either) return false;
            pos = start;
        }
        if (shape)
        {
            const mark = pos;
            if (allowPreset && take("preset"))
                return construct(s.loop,page) && !failed && s.dynamics.valid(true) && s.validTaper() && s.pressure.valid(s.closed());
            pos = mark;
            if (!take("nodes")) return false;
            s.loop.count = number(maxNodes);
            if (s.loop.count < 2) return false;
            foreach (i; 0 .. s.loop.count)
            {
                if (!take("node")) return false;
                auto n = &s.loop.nodes[i];
                n.anchor = point(); n.incoming = point(); n.outgoing = point();
                if (!inPage(n.anchor,page)) return false;
            }
        }
        else
        {
            if (!take("cubic")) return false;
            s.a = point(); s.h1 = point(); s.h2 = point(); s.b = point();
            if (!inPage(s.a,page) || !inPage(s.b,page)) return false;
        }
        return !failed && (s.closed() || s.lighting.material == Finish.none) && s.dynamics.valid(s.closed()) && s.validTaper() && s.pressure.valid(s.closed());
    }
}

// Live replies have no file header. Detect the table layout from the first
// row there and require the same layout on every subsequent row.
bool readLayers(ref Reader r, out LayerStack layers, int format = 0)
{
    if (!r.take("layers")) return false;
    layers.count = r.number(maxLayers);
    if (!layers.count || r.failed) return false;
    foreach (ref row; layers.rows[0..layers.count])
    {
        if (!r.take("layer")) return false;
        row.id = r.number(uint.max-1);
        auto start = r.pos;
        row.hidden = r.take("hidden");
        if (!row.hidden) { r.pos = start; if (!r.take("visible")) return false; }
        start = r.pos;
        row.locked = r.take("locked");
        if (!row.locked) { r.pos = start; if (!r.take("editable")) return false; }
        if (!format)
        {
            r.skip();
            if (r.pos >= r.text.length) return false;
            start = r.pos;
            format = r.text[r.pos] == 'f' ? (r.take("folder-hidden") ? 16 : 15) : r.text[r.pos] == '"' ? 10 : r.text[r.pos] == 'm' ? 14 :
                     r.text[r.pos] == 'c' ? 13 : r.text[r.pos] == 'b' ? 12 : 11;
            r.pos = start;
        }
        if (format >= 16)
        {
            if (!r.take("folder-hidden")) return false;
            start = r.pos;
            row.folderHidden = r.take("on");
            if (!row.folderHidden) { r.pos = start; if (!r.take("off")) return false; }
        }
        if (format >= 15)
        {
            if (!r.take("folder")) return false;
            start = r.pos;
            if (!r.take("none"))
            {
                r.pos = start;
                row.collapsed = r.take("closed");
                if (!row.collapsed) { r.pos = start; if (!r.take("open")) return false; }
                if (!r.name(row.folder)) return false;
            }
        }
        if (format >= 14)
        {
            if (!r.take("mask")) return false;
            start = r.pos;
            if (r.take("hide")) row.mask = Mask.hide;
            else
            {
                r.pos = start;
                if (r.take("reveal")) row.mask = Mask.reveal;
                else { r.pos = start; if (!r.take("none")) return false; }
            }
        }
        if (format >= 13)
        {
            if (!r.take("clip")) return false;
            start = r.pos;
            row.clipped = r.take("on");
            if (!row.clipped) { r.pos = start; if (!r.take("off")) return false; }
        }
        if (format >= 12 && (!r.take("blend") || !readBlend(r.token(),row.blend))) return false;
        if (format >= 11)
        {
            if (!r.take("opacity")) return false;
            row.opacity = r.number(100);
        }
        row.name[] = 0;
        if (!r.name(row.name)) return false;
    }
    return !r.failed && layers.valid();
}

// Decode into separate storage. Only install it in the editor on full success.
bool parse(const(char)[] bytes, ref Document doc)
{
    if (!bytes.length || bytes.length > maxInput) return false;
    auto r = Reader(bytes);
    if (bytes.length >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf) r.pos = 3;
    if (!r.take("GenesisArtStudio")) return false;
    const n = r.token();
    const parts = n == "22";
    const lighting = parts || n == "21";
    const dynamicInk = lighting || n == "20";
    const layered = dynamicInk || (n.length == 2 && n[0] == '1' && n[1] >= '0' && n[1] <= '9');
    if (!layered && (n.length != 1 || n[0] < '1' || n[0] > '9')) return false;
    const form = layered ? RecordForm.pressures : cast(RecordForm)(n[0]-'1');
    if (!r.take("canvas")) return false;
    Page page;
    if (layered && (dynamicInk || n[1] >= '7'))
    {
        page.width = r.number(maxPageEdge);
        page.height = r.number(maxPageEdge);
        if (r.failed || !page.valid() || (n[1] == '7' && !page.preset())) return false;
    }
    else if (!r.take("1600") || !r.take("1000")) return false;
    if (!r.take("objects")) return false;
    const count = r.number(maxCurves);
    doc.layers = LayerStack.init;
    if (layered && !readLayers(r,doc.layers,dynamicInk ? 20 : 10+n[1]-'0')) return false;
    doc.layers.page = page;
    ObjectIndex ids;
    int rank;
    foreach (i; 0 .. count)
    {
        if (layered)
        {
            if (!r.take("on")) return false;
            const next = doc.layers.find(r.number(uint.max-1));
            if (next < rank) return false;
            rank = next;
        }
        if (!r.item(doc.items[i],form,page,false,dynamicInk || (layered && n[1] == '9'),dynamicInk,lighting,parts)) return false;
        doc.layers.bind(rank,doc.items[i]);
        if (!ids.add(doc.items[i].id,cast(int)i)) return false;
    }
    if (r.failed || !r.take("end")) return false;
    r.skip();
    if (r.pos != bytes.length) return false;
    doc.count = count;
    return true;
}

bool loadProject(const(wchar)* path, ref Document doc, Block* baseline = null)
{
    Block input;
    if (!readProject(path,input)) return false;
    if (!parse(input.bytes,doc)) { input.free(); return false; }
    if (baseline) { baseline.free(); *baseline = input; }
    else input.free();
    return true;
}

private __gshared Document verification;

bool matchesDocument(const(char)[] bytes, const(Stroke)[] items, LayerStack layers = LayerStack.init)
{
    if (!parse(bytes,verification) || verification.layers != layers || verification.count != items.length) return false;
    foreach (i, ref s; items) if (!s.equivalent(verification.items[i])) return false;
    return true;
}

bool saveProject(const(wchar)* path, const(Stroke)[] items, Block* baseline = null, bool guarded = false,
                 LayerStack layers = LayerStack.init)
{
    return writeProject(path,items,layers,baseline,guarded,true);
}

// Never replace an existing version or update the working file baseline.
bool saveProjectCopy(const(wchar)* path, const(Stroke)[] items, LayerStack layers = LayerStack.init)
{
    return writeProject(path,items,layers,null,false,false);
}

private bool writeProject(const(wchar)* path, const(Stroke)[] items, LayerStack layers,
                          Block* baseline, bool guarded, bool replace)
{
    Block output;
    if (!output.allocate(maxInput)) return false;
    auto w = Writer(output.bytes);
    // Require a lossless readback before replacing any existing drawing.
    if (!serialize(w,items,layers) || !matchesDocument(output.bytes[0..w.used],items,layers) ||
        !writeFile(path,output.bytes[0..w.used],replace,guarded ? baseline : null))
    {
        output.free();
        return false;
    }
    output.bytes = output.bytes[0..w.used];
    if (baseline) { baseline.free(); *baseline = output; }
    else output.free();
    return true;
}
