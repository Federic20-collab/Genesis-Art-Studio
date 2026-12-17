// SPDX-License-Identifier: 0BSD
module studio.desktop;

import core.sys.windows.unknwn : IUnknown;
import studio.platform.direct2d;
import studio.platform.directwrite : TextFormat;
import studio.platform.files : Block, FilePath, readProject;
import studio.platform.png : renderPixels, writePixels;
import studio.document : Document, parse;
import studio.view : Point;
import studio.raster;
import studio.paintfile;
import core.math : sqrt;

enum DeskAction
{
    none, file, newPage, open, save, png, vector, figure, paint, material,
    underlay, undo, redo, smaller, larger, less, more, pen, erase, move,
    sampler, selection, clearSelection, fit, zoomOut, zoomIn, full, color, pick,
    assistant, stop, accept, decline, compare,
    tip, plane, visible, lock, palette, strength, popup, swap, controls, value
}
private enum panel = 0x26282E, band = 0x1F2126, well = 0x17181C, coal = 0x111215;
private enum light = 0xF2F3F6, muted = 0xBEC1CA, accent = 0xFFA269, teal = 0x80DFCD;
private enum wstring[5] tips = ["Studio ink"w,"Airbrush"w,"Dry grain"w,"Fine liner"w,"Flat bristle"w];
private enum uint[24] swatches = [
    0xfff4e3,0xfbddb6,0xeeb186,0xa65a45,0x70403d,0x452a32,
    0xffcf71,0xff8844,0xe64446,0xb6305d,0x713567,0x302340,
    0x99e2be,0x50c6b6,0x248da2,0x24649b,0x263e60,0x151d2b,
    0xffffff,0xcacdd0,0x8e9298,0x494c55,0x23252d,0x080910
];
private enum wstring[6] fields = ["Base color"w,"Height"w,"Roughness"w,"Metallic"w,"Occlusion"w,"Light preview"w];
private enum uint[6] targets = [0,Plane.height,Plane.roughness,Plane.metallic,Plane.occlusion,uint.max];
private __gshared Document vectorSource;
private int intLimit(int n,int lo,int hi) { return n < lo ? lo : n > hi ? hi : n; }
private double limit(double n,double lo,double hi) { return n < lo ? lo : n > hi ? hi : n; }
private bool inside(Box box, Point p)
{
    return p.x >= box.left && p.x < box.right && p.y >= box.top && p.y < box.bottom;
}

private struct Label
{
    wchar[96] data = 0;
    size_t used;
    void add(const(wchar)[] s) { foreach (c;s) if (used < data.length) data[used++] = c; }
    void number(uint n)
    {
        if (n >= 10) number(n/10);
        if (used < data.length) data[used++] = cast(wchar)('0'+n%10);
    }
    const(wchar)[] value() const return { return data[0..used]; }
}
struct DeskHit { DeskAction action; uint arg; Box area; }

struct Book
{
    PaintFile file;
    FilePath path = 0;
    Block backdrop;
    uint hidden, layer;
    bool lit, draft;
    Area selection;
    Point pan;
    double zoom = 1;

    void close()
    {
        file.close(); backdrop.free();
        path[0] = 0;
        hidden = layer = 0;
        lit = draft = false;
        selection = Area.init;
        fit();
    }
    void fit() { pan = Point.init; zoom = 1; }
    bool remember(const(wchar)* src)
    {
        foreach (i; 0 .. path.length)
        {
            path[i] = src[i];
            if (!src[i]) return true;
        }
        path[0] = 0;
        return false;
    }
    const(wchar)[] name() const return
    {
        size_t start, n;
        while (n < path.length && path[n])
        {
            if (path[n] == '\\' || path[n] == '/') start = n+1;
            ++n;
        }
        return path[start..n];
    }
    int w() const { return file.opened ? file.image.width : 2048; }
    int h() const { return file.opened ? file.image.height : 2048; }

    bool background()
    {
        if (!file.source.bytes.length) return true;
        return parse(file.source.bytes,vectorSource) && vectorSource.layers.page.width == w &&
            vectorSource.layers.page.height == h &&
            renderPixels(backdrop,vectorSource.content(),false,vectorSource.layers.page);
    }
    uint display(int x, int y, bool paper, bool original = false) const
    {
        if (!file.opened) return 0xffffffff;
        auto r = &file.image;
        if (!lit && layer >= colorCount)
        {
            const v = r.scalar(layer,x,y,original)/257u;
            return 0xff000000u | v*0x010101u;
        }
        auto p = r.composite(x,y,hidden,original);
        if (backdrop.bytes.ptr)
        {
            const bg = (cast(const(uint)*)backdrop.bytes.ptr)[y*w+x];
            auto v = r.transfer.ink(bg);
            const a = bg>>24;
            v.a = cast(ushort)(a*257);
            v.r = cast(ushort)((v.r*a+127)/255);
            v.g = cast(ushort)((v.g*a+127)/255);
            v.b = cast(ushort)((v.b*a+127)/255);
            p = over(p,v);
        }
        if (lit)
        {
            const dx = (r.scalar(Plane.height,(x+1)%w,y,original) - r.scalar(Plane.height,(x+w-1)%w,y,original))/4096.0;
            const dy = (r.scalar(Plane.height,x,(y+1)%h,original) - r.scalar(Plane.height,x,(y+h-1)%h,original))/4096.0;
            const n = 1/sqrt(1+dx*dx+dy*dy);
            const diff = limit((dx*.50+dy*.56+.66)*n,0,1);
            const rough = r.scalar(Plane.roughness,x,y,original)/65535.0;
            const metal = r.scalar(Plane.metallic,x,y,original)/65535.0;
            const ao = r.scalar(Plane.occlusion,x,y,original)/65535.0;
            const factor = (.25+diff*.95)*(1-.68*ao);
            const reflection = (1-rough)*(.06+.25*metal)*diff*diff*diff;
            p = over(p,Pixel(17170,18642,20617,65535));
            p.r = cast(ushort)limit(p.r*factor+reflection*65535,0,65535);
            p.g = cast(ushort)limit(p.g*factor+reflection*65535,0,65535);
            p.b = cast(ushort)limit(p.b*factor+reflection*65535,0,65535);
        }
        else if (paper) p = over(p,Pixel(65535,65535,65535,65535));
        return r.transfer.display(p);
    }
    bool exportPng(const(wchar)* destination)
    {
        if (!file.opened || file.image.active) return false;
        Block frame;
        if (!frame.allocate(w*h*4)) return false;
        scope(exit) frame.free();
        auto data = cast(uint*)frame.bytes.ptr;
        foreach (y; 0 .. h) foreach (x; 0 .. w)
            data[y*w+x] = display(x,y,false);
        return writePixels(destination,data[0..w*h],w,h);
    }
}

struct Desktop
{
    @disable this(this);
    private Book[3] books;
    private uint[2] active = [0,1];
    private uint spare = 2;
    bool maps, full, swap, collapsed;
    bool sharing, proposed, compareOriginal;
    const(wchar)[] access;
    void repaint() { invalid = true; }
    Recipe brush;
    DeskAction tool = DeskAction.pen;
    const(wchar)[] report;
    float width, height, dpi = 96;
    Box canvas, page;
    double scale = 1;
    DeskHit[128] hits;
    size_t hitCount;
    private Point anchor, origin;
    private Area savedClip;
    private uint startTime;
    private Sample last;
    private bool buffered;
    private Block view;
    private int renderWidth, renderHeight;
    private Box rendered;
    private bool invalid = true;
    private Area dirty;
    private WindowTarget target;
    private SolidBrush paint;
    private TextFormat regular, key;
    DeskAction drag;
    Book* book() { return &books[active[maps?1:0]]; }

    void close()
    {
        foreach (ref b;books) b.close();
        view.free();
    }
    bool open(const(wchar)* path)
    {
        if (drag != DeskAction.none) return false;
        auto b = &books[spare];
        if (!b.remember(path) || b.file.open(path) != Status.ok || !b.background())
        {
            b.close(); report = "Open failed. Check the format, permissions and other open windows."w;
            return false;
        }
        return install(b.file.image.material);
    }
    bool create(const(wchar)* path, bool material, int w = 2048, int h = 2048,
                const(char)[] source = null, bool draft = false)
    {
        if (drag != DeskAction.none) return false;
        auto b = &books[spare];
        if (!b.remember(path) || (source.length && (!parse(source,vectorSource) ||
            vectorSource.layers.page.width != w || vectorSource.layers.page.height != h)) ||
            b.file.create(path,w,h,material,source) != Status.ok || !b.background())
        {
            b.close(); report = "Could not create document. Choose a new writable name."w; return false;
        }
        b.draft = draft;
        return install(material);
    }
    bool fromVector(const(wchar)* input, const(wchar)* destination)
    {
        Block bytes;
        if (!readProject(input,bytes)) return false;
        scope(exit) bytes.free();
        if (!parse(bytes.bytes,vectorSource)) return false;
        return create(destination,false,vectorSource.layers.page.width,vectorSource.layers.page.height,bytes.bytes);
    }
    private bool install(bool material)
    {
        maps = material;
        const old = active[maps?1:0];
        active[maps?1:0] = spare; spare = old;
        books[spare].close();
        tool = DeskAction.pen; invalid = true;
        report = book.file.interrupted ? "Interrupted tail. Save a copy to continue."w : null;
        layout();
        return true;
    }
    void resize(uint w, uint h, uint density)
    {
        dpi = density ? cast(float)density : 96;
        width = w*96.0f/dpi; height = h*96.0f/dpi;
        layout();
    }
    private bool wide() const { return !collapsed && width >= 980; }
    private float rightSize() const { return width < 800 ? 166 : 210; }
    private float leftSize() const { return wide ? 164 : 0; }
    void layout()
    {
        auto b = book;
        const left = swap ? rightSize : leftSize;
        const right = swap ? leftSize : rightSize;
        canvas = full ? Box(0,39,width,height-27) : Box(left,109,width-right,height-27);
        const sx = (canvas.right-canvas.left-32)/b.w;
        const sy = (canvas.bottom-canvas.top-32)/b.h;
        scale = limit((sx < sy ? sx : sy)*b.zoom,.001,96);
        const w = cast(float)(scale*b.w), h = cast(float)(scale*b.h);
        const cx = (canvas.left+canvas.right)*.5f, cy = (canvas.top+canvas.bottom)*.5f;
        const dx = (canvas.right-canvas.left+w)*.5-40, dy = (canvas.bottom-canvas.top+h)*.5-40;
        b.pan.x = limit(b.pan.x,-dx,dx); b.pan.y = limit(b.pan.y,-dy,dy);
        const x = cx-w*.5f+cast(float)b.pan.x, y = cy-h*.5f+cast(float)b.pan.y;
        page = Box(x,y,x+w,y+h);
        invalid = true;
    }
    Point local(Point p) const { return Point((p.x-page.left)/scale,(p.y-page.top)/scale); }
    bool paper(Point p) const { return inside(page,p) && inside(canvas,p); }
    void zoom(double factor, Point around)
    {
        if (drag != DeskAction.none) return;
        auto b = book;
        const before = b.zoom;
        b.zoom = limit(before*factor,.2,32);
        const ratio = b.zoom/before;
        const dx = around.x-(canvas.left+canvas.right)*.5;
        const dy = around.y-(canvas.top+canvas.bottom)*.5;
        b.pan = Point(dx+(b.pan.x-dx)*ratio,dy+(b.pan.y-dy)*ratio);
        layout();
    }
    DeskHit find(Point p) const
    {
        foreach_reverse (ref hit; hits[0..hitCount]) if (inside(hit.area,p)) return hit;
        return DeskHit.init;
    }
    void choose(DeskAction op, uint arg = 0)
    {
        if (drag != DeskAction.none) return;
        auto b = book;
        auto r = &b.file.image;
        report = null;
        switch (op)
        {
            case DeskAction.paint: case DeskAction.material:
                maps = op == DeskAction.material; tool = DeskAction.pen; layout(); break;
            case DeskAction.full: full = !full; layout(); break;
            case DeskAction.swap: swap = !swap; layout(); break;
            case DeskAction.controls: collapsed = !collapsed; layout(); break;
            case DeskAction.undo: case DeskAction.redo:
                result(b.file.step(op == DeskAction.undo,r.revision)); invalid = true; break;
            case DeskAction.smaller: brush.size = cast(float)limit(brush.size/1.26,.5,1024); break;
            case DeskAction.larger: brush.size = cast(float)limit(brush.size*1.26,.5,1024); break;
            case DeskAction.less: brush.opacity = cast(float)limit(brush.opacity-.05,.05,1); break;
            case DeskAction.more: brush.opacity = cast(float)limit(brush.opacity+.05,.05,1); break;
            case DeskAction.strength: brush.value = arg > 65535 ? 65535 : arg; break;
            case DeskAction.tip:
                if (arg <= Tip.max) { brush.tip = cast(Tip)arg; tool = DeskAction.pen; }
                break;
            case DeskAction.pen: case DeskAction.erase: case DeskAction.sampler:
            case DeskAction.move: case DeskAction.selection: tool = op; break;
            case DeskAction.clearSelection: b.selection = Area.init; tool = DeskAction.pen; break;
            case DeskAction.fit: b.fit(); layout(); break;
            case DeskAction.zoomOut: case DeskAction.zoomIn:
                zoom(op == DeskAction.zoomIn ? 1.25 : .8,Point((canvas.left+canvas.right)/2,(canvas.top+canvas.bottom)/2)); break;
            case DeskAction.palette:
                if (arg < swatches.length) { brush.rgb = swatches[arg]; tool = DeskAction.pen; }
                break;
            case DeskAction.plane:
                if (maps && arg == uint.max) b.lit = !b.lit;
                else if (arg < (maps ? planeCount : colorCount)) { b.layer = arg; b.lit = false; }
                invalid = true; break;
            case DeskAction.visible:
                if (arg < colorCount) b.hidden ^= 1u << arg;
                invalid = true; break;
            case DeskAction.lock:
                if (arg < planeCount) r.locked ^= 1u << arg;
                break;
            default: break;
        }
    }
    private void result(Status code)
    {
        if (code == Status.ok) report = null;
        else if (code == Status.locked) report = "Protected. Check locks or save a recovered copy."w;
        else if (code == Status.empty) report = "No change"w;
        else if (code == Status.io) report = "Save failed. Read only until reopened. Verify the last stroke."w;
        else if (code == Status.capacity) report = "Limit reached. Reduce the stroke or free storage."w;
        else report = "Edit canceled. Check input, memory and storage."w;
    }
    bool down(Point p, uint time, float pressure = 1, bool middle = false)
    {
        if (drag != DeskAction.none || !inside(canvas,p)) return false;
        auto b = book;
        if (middle || tool == DeskAction.move)
        {
            drag = DeskAction.move; origin = b.pan; anchor = p; return true;
        }
        if (!paper(p)) return false;
        anchor = local(p);
        if (tool == DeskAction.selection)
        {
            drag = tool; savedClip = b.selection; move(p,time,pressure); return true;
        }
        if (tool == DeskAction.sampler)
        {
            const x = cast(int)anchor.x, y = cast(int)anchor.y;
            if (b.layer >= colorCount) brush.value = b.file.image.scalar(b.layer,x,y);
            else brush.rgb = b.display(x,y,false)&0xffffff;
            tool = DeskAction.pen; return false;
        }
        if (!b.file.opened || (b.hidden & (1u << b.layer)))
        {
            report = "Open a painting and show its layer before painting."w;
            return false;
        }
        auto pen = brush;
        pen.plane = b.layer;
        pen.erase = tool == DeskAction.erase;
        pen.seed ^= b.file.image.revision;
        pen.clip = b.selection.valid(b.w,b.h) ? b.selection : b.file.image.page;
        auto code = b.file.begin(b.file.image.revision,pen);
        result(code);
        if (code != Status.ok) return false;
        drag = tool; startTime = time; buffered = false;
        move(p,time,pressure);
        return drag != DeskAction.none;
    }
    void move(Point screen, uint time, float pressure = 1)
    {
        if (drag == DeskAction.none) return;
        auto b = book;
        if (drag == DeskAction.move)
        {
            b.pan = Point(origin.x+screen.x-anchor.x,origin.y+screen.y-anchor.y);
            layout(); return;
        }
        const p = local(screen);
        if (drag == DeskAction.selection)
        {
            const x = intLimit(cast(int)p.x,0,b.w-1), y = intLimit(cast(int)p.y,0,b.h-1);
            const ax = cast(int)anchor.x, ay = cast(int)anchor.y;
            b.selection = Area(x<ax?x:ax,y<ay?y:ay,(x>ax?x:ax)+1,(y>ay?y:ay)+1);
            return;
        }
        auto sample = Sample(cast(float)limit(p.x,-1024,b.w+1024),
            cast(float)limit(p.y,-1024,b.h+1024),pressure,time-startTime);
        if (buffered && sample.x == last.x && sample.y == last.y) return;
        if (buffered && sample.milliseconds < last.milliseconds) sample.milliseconds = last.milliseconds;
        last = sample; buffered = true;
        const code = b.file.append(sample);
        if (code != Status.ok) { result(code); drag = DeskAction.none; invalid = true; }
        else dirty = b.file.image.damage;
    }
    void finish(bool cancel = false)
    {
        auto b = book;
        if (drag == DeskAction.selection && cancel) b.selection = savedClip;
        if (drag == DeskAction.move && cancel) { b.pan = origin; layout(); }
        if (b.file.image.active && !proposed)
        {
            if (cancel) { b.file.cancel(); invalid = true; }
            else
            {
                const code = b.file.commit();
                result(code);
                if (code != Status.ok) invalid = true;
            }
        }
        drag = DeskAction.none;
    }

    private SolidBrush tint(uint rgb, float alpha = 1)
    {
        auto c = Color(((rgb>>16)&255)/255f,((rgb>>8)&255)/255f,(rgb&255)/255f,alpha);
        paint.setColor(&c);
        return paint;
    }
    private void rect(Box b, uint rgb, float alpha = 1) { target.fill(&b,tint(rgb,alpha)); }
    private void label(Box b, const(wchar)[] s, uint rgb = light, bool center = false)
    {
        if (b.right <= b.left || !s.length) return;
        target.drawText(s.ptr,cast(uint)s.length,center ? key : regular,&b,tint(rgb),2,0);
    }
    private void button(Box b, DeskAction action, const(wchar)[] s, bool selected = false,
                        uint arg = 0, bool enabled = true)
    {
        if (selected)
        {
            rect(b,0x443630);
            rect(Box(b.left,b.bottom-2,b.right,b.bottom),accent);
        }
        label(b,s,!enabled ? 0x767883 : selected ? accent : light,true);
        if (enabled && hitCount < hits.length) hits[hitCount++] = DeskHit(action,arg,b);
    }

    // Keep the output row independent from the sampled document coordinates.
    // DMD 2.112 can miscompile the nested indexed store when optimized.
    private static void paintRow(Book* b, uint* dest, int count, int y, double origin, double step, bool original)
    {
        pragma(inline,false);
        foreach (i; 0 .. count)
        {
            const x = intLimit(cast(int)(origin+(i+.5)*step),0,b.w-1);
            dest[i] = b.display(x,y,true,original);
        }
    }

    private bool surface()
    {
        auto b = book;
        const x0 = page.left > canvas.left ? page.left : canvas.left;
        const x1 = page.right < canvas.right ? page.right : canvas.right;
        const y0 = page.top > canvas.top ? page.top : canvas.top;
        const y1 = page.bottom < canvas.bottom ? page.bottom : canvas.bottom;
        if (x1 <= x0 || y1 <= y0) return true;
        const w = intLimit(cast(int)((x1-x0)*dpi/96+.5f),1,8192);
        const h = intLimit(cast(int)((y1-y0)*dpi/96+.5f),1,8192);
        const box = Box(x0,y0,x1,y1);
        if (!b.file.opened) { rect(box,0xffffff); return true; }
        if (view.bytes.length < w*h*4)
        {
            view.free();
            if (!view.allocate(w*h*4)) return false;
            invalid = true;
        }
        if (renderWidth != w || renderHeight != h || rendered != box) invalid = true;
        if (invalid || dirty.valid(b.w,b.h))
        {
            const sx = (x1-x0)/w/scale, sy = (y1-y0)/h/scale;
            const ox = (x0-page.left)/scale, oy = (y0-page.top)/scale;
            const all = invalid || b.lit;
            const left = all ? 0 : intLimit(cast(int)((dirty.left-ox)/sx)-1,0,w);
            const top = all ? 0 : intLimit(cast(int)((dirty.top-oy)/sy)-1,0,h);
            const right = all ? w : intLimit(cast(int)((dirty.right-ox)/sx)+2,0,w);
            const bottom = all ? h : intLimit(cast(int)((dirty.bottom-oy)/sy)+2,0,h);
            auto row = (cast(uint*)view.bytes.ptr)+top*w+left;
            for (int j=top; j<bottom && left<right; ++j)
            {
                const y = intLimit(cast(int)(oy+(j+.5)*sy),0,b.h-1);
                paintRow(b,row,right-left,y,ox+left*sx,sx,compareOriginal);
                row += w;
            }
            invalid = false; dirty = Area.init;
            renderWidth = w; renderHeight = h; rendered = box;
        }
        IUnknown bitmap;
        auto options = BitmapOptions(87,1);
        if (target.createBitmap(Pixels(w,h),view.bytes.ptr,4*w,&options,&bitmap) < 0) return false;
        scope(exit) release(bitmap);
        target.drawBitmap(bitmap,&box,1,0,null);
        return true;
    }

    private void artwork()
    {
        auto b = book;
        target.pushClip(&canvas,1);
        scope(exit) target.popClip();
        if (!surface()) report = "Display memory unavailable. Reduce the window size."w;
        if (b.selection.valid(b.w,b.h))
        {
            const a = b.selection;
            auto edge = Box(page.left+cast(float)(a.left*scale),page.top+cast(float)(a.top*scale),
                            page.left+cast(float)(a.right*scale),page.top+cast(float)(a.bottom*scale));
            target.rectangle(&edge,tint(0x142533),3,null);
            target.rectangle(&edge,tint(0x76ebdb),1.5f,null);
        }
    }

    private void top()
    {
        rect(Box(0,0,width,39),band);
        foreach (j; 0 .. 3)
        {
            const y = 16f+j*5;
            target.line(XY(12,y),XY(22,y-5),tint(accent),3,null);
            target.line(XY(22,y-5),XY(32,y),tint(accent),3,null);
        }
        const big = width >= 820;
        const start = big ? 175f : 48f;
        if (big) label(Box(43,0,168,39),"Genesis Art Studio"w);
        button(Box(start,2,start+52,37),DeskAction.file,"File"w);
        button(Box(start+52,2,start+114,37),DeskAction.open,"Open"w);
        const edge = width-8;
        const span = width < 720 ? 67f : 82f;
        const first = edge-span*5;
        if (sharing)
        {
            rect(Box(36,0,width,39),band);
            label(Box(47,0,width-390,39),access,accent);
            if (proposed)
            {
                button(Box(width-391,1,width-293,37),DeskAction.compare,compareOriginal?"Proposal"w:"Original"w,compareOriginal);
                button(Box(width-293,1,width-210,37),DeskAction.accept,"Apply"w,true,0,!compareOriginal);
                button(Box(width-210,1,width-123,37),DeskAction.decline,"Discard"w);
            }
            button(Box(width-123,1,width-8,37),DeskAction.stop,"Take over"w,true);
        }
        else
        {
        button(Box(first-95,1,first,37),DeskAction.assistant,"Assistant"w);
        button(Box(first,0,first+span,39),DeskAction.paint,"Paint"w,!maps);
        button(Box(first+span,0,first+2*span,39),DeskAction.vector,"Vector"w);
        button(Box(first+2*span,0,first+3*span,39),DeskAction.figure,"Figure"w);
        button(Box(first+3*span,0,first+4*span,39),DeskAction.material,"Materials"w,maps);
        button(Box(first+4*span,0,edge,39),DeskAction.full,full ? "Restore"w : "Focus"w,full);
        }
        if (full) return;
        auto b = book;
        auto r = &b.file.image;
        rect(Box(0,40,width,76),0x2d3037);
        button(Box(5,42,55,74),DeskAction.undo,"Undo"w,false,0,r.canUndo);
        button(Box(55,42,105,74),DeskAction.redo,"Redo"w,false,0,r.canRedo);
        button(Box(110,42,204,74),DeskAction.popup,tips[brush.tip],true);
        Label size;
        size.number(cast(uint)(brush.size+.5f)); size.add(" px"w);
        button(Box(211,42,237,74),DeskAction.smaller,"−"w);
        label(Box(237,42,302,74),size.value,light,true);
        button(Box(302,42,328,74),DeskAction.larger,"+"w);
        Label opacity;
        opacity.number(cast(uint)(brush.opacity*100+.5)); opacity.add("%"w);
        button(Box(334,42,360,74),DeskAction.less,"−"w);
        label(Box(360,42,409,74),opacity.value,light,true);
        button(Box(409,42,435,74),DeskAction.more,"+"w);
        if (width >= 820)
        {
            button(Box(440,42,505,74),DeskAction.swap,"Swap"w,swap);
            if (width >= 980) button(Box(505,42,580,74),DeskAction.controls,"Brushes"w,wide);
        }
        button(Box(width-155,42,width-105,74),DeskAction.zoomOut,"−"w);
        button(Box(width-105,42,width-55,74),DeskAction.fit,"Fit"w);
        button(Box(width-55,42,width-5,74),DeskAction.zoomIn,"+"w);
        rect(Box(canvas.left,77,canvas.right,109),band);
        label(Box(canvas.left+13,77,canvas.right-135,109),b.file.opened ? b.name :
              maps ? "Untitled material"w : "Untitled painting"w);
        Label dims;
        dims.number(b.w); dims.add(" × "w); dims.number(b.h);
        label(Box(canvas.right-134,77,canvas.right,109),dims.value,muted,true);
    }
    private void brushShelf(float x)
    {
        rect(Box(x,77,x+164,height-27),panel);
        label(Box(x+12,77,x+158,109),"Studio brushes"w,accent);
        foreach (i; 0 .. 5)
        {
            const y = 110f+i*55;
            const chosen = i == brush.tip;
            if (chosen) rect(Box(x+6,y,x+158,y+54),0x47372f);
            button(Box(x+6,y,x+158,y+54),DeskAction.tip,null,chosen,i);
            foreach (k; 0 .. 107)
            {
                const v = k/106.0f;
                const f = 4*v*(1-v);
                const py = y+17+f*30*(v-.5f);
                const rad = (.18f+f)*(i==3 ? 1f : i==0 ? 3f : 6f);
                const col = chosen ? accent : light;
                if (i==2)
                {
                    foreach (j;0..7)
                    {
                        const t = py+rad*((k*17+j*31+j*k*5)%41-20)*.048f;
                        rect(Box(x+24+k,t,x+25+k,t+1.6f),col,.7f);
                    }
                }
                else if (i==4)
                {
                    foreach (j; 0 .. 6)
                    {
                        const t = py+rad*(j-3)*.33f;
                        rect(Box(x+24+k,t,x+25+k,t+1.2f),col,.82f);
                    }
                }
                else
                {
                    auto oval = Oval(XY(x+24+k,py),rad,rad);
                    target.fillEllipse(&oval,tint(col,i==1?.09f:1f));
                }
            }
            label(Box(x+16,y+29,x+155,y+54),tips[i],chosen ? accent : light);
        }
        if (height >= 540)
        {
            label(Box(x+12,393,x+160,429),"Selection"w,muted);
            button(Box(x+8,430,x+156,461),DeskAction.selection,"Rectangle"w,tool == DeskAction.selection);
            button(Box(x+8,464,x+156,495),DeskAction.clearSelection,"Clear selection"w);
        }
        if (height >= 665)
        {
            rect(Box(x+8,height-151,x+156,height-36),well);
            const ratio = book.w/cast(float)book.h;
            const h = ratio>1 ? 95/ratio : 95, w = h*ratio;
            const l = x+82-w*.5f, t = height-94-h*.5f;
            rect(Box(l,t,l+w,t+h),0x454954);
            const top = local(Point(canvas.left,canvas.top));
            const end = local(Point(canvas.right,canvas.bottom));
            const area = Box(l+cast(float)limit(top.x/book.w,0,1)*w,t+cast(float)limit(top.y/book.h,0,1)*h,
                             l+cast(float)limit(end.x/book.w,0,1)*w,t+cast(float)limit(end.y/book.h,0,1)*h);
            target.rectangle(&area,tint(accent),1.5f,null);
            label(Box(x+12,height-182,x+160,height-152),"Viewport"w,muted);
        }
    }

    private void properties(float x)
    {
        auto b = book;
        const w = rightSize;
        const shortView = height < 590;
        rect(Box(x,77,x+w,height-27),panel);
        const toolSize = (w-12)/3;
        button(Box(x+6,84,x+6+toolSize,115),DeskAction.pen,"Brush"w,tool==DeskAction.pen);
        button(Box(x+6+toolSize,84,x+6+2*toolSize,115),DeskAction.erase,"Erase"w,tool==DeskAction.erase);
        button(Box(x+6+2*toolSize,84,x+w-6,115),DeskAction.move,"Pan"w,tool==DeskAction.move);
        const data = b.layer >= colorCount;
        const edge = x+w-10;
        if (data)
        {
            Label strength;
            strength.add("Value   "w); strength.number(brush.value);
            label(Box(x+11,123,edge,154),strength.value);
            foreach (i;0..16)
            {
                const c = i*17u, l = x+10+i*(w-20)/16, r = x+10+(i+1)*(w-20)/16;
                rect(Box(l,160,r,191),c*0x010101u);
                button(Box(l,160,r,191),DeskAction.strength,null,false,c*257u);
            }
            button(Box(x+8,196,edge,225),DeskAction.sampler,"Sample value"w,tool==DeskAction.sampler);
        }
        else
        {
            rect(Box(x+10,126,x+34,150),brush.rgb);
            button(Box(x+38,122,x+w*.53f,154),DeskAction.color,"Color"w);
            button(Box(x+w*.53f,122,edge,154),DeskAction.sampler,"Pick"w,tool==DeskAction.sampler);
            const cell = (w-18)/6;
            const row = shortView ? 17f : 26f;
            foreach (i,c;swatches)
            {
                const l = x+10+(i%6)*cell, t = 161f+(i/6)*row;
                const box = Box(l,t,l+cell-3,t+row-3);
                rect(box,c);
                if (brush.rgb == c) target.rectangle(&box,tint(light),1.5f,null);
                button(box,DeskAction.palette,null,false,cast(uint)i);
            }
        }
        const top = shortView ? 236f : 277f;
        rect(Box(x,top,x+w,top+29),band);
        label(Box(x+11,top,edge,top+29),maps ? "Material channels"w : "Paint layers"w);
        const count = maps ? 6 : 4;
        const step = cast(float)limit((height-top-64)/count,20,39);
        foreach (i;0..count)
        {
            const t = top+32+i*step;
            const index = maps ? targets[i] : cast(uint)(3-i);
            const sel = maps && index==uint.max ? b.lit : index==b.layer;
            Label name;
            if (maps) name.add(fields[i]);
            else { name.add("Layer "w); name.number(index+1); }
            const bit = index == uint.max ? 0u : (1u<<index);
            const visible = !(b.hidden & bit), locked = (b.file.image.locked & bit) != 0;
            const left = x+(maps?5:42);
            const right = x+w-(index == uint.max ? 5 : 49);
            if (!maps) button(Box(x+2,t,left,t+step-1),DeskAction.visible,visible?"On"w:"Off"w,false,index);
            button(Box(left,t,right,t+step-1),DeskAction.plane,name.value,sel,index);
            if (index != uint.max)
                button(Box(right,t,x+w-3,t+step-1),DeskAction.lock,locked?"Free"w:"Lock"w,locked,index,b.file.opened);
        }
        if (height > top+count*step+111)
        {
            button(Box(x+7,height-72,x+w-7,height-37),DeskAction.png,"Export PNG"w,false,0,b.file.opened);
        }
    }
    void draw(WindowTarget dest, SolidBrush brushHandle, TextFormat body, TextFormat small)
    {
        target = dest; paint = brushHandle; regular = body; key = small;
        hitCount = 0;
        rect(Box(0,0,width,height),well);
        top();
        if (!full)
        {
            if (wide) brushShelf(swap ? width-leftSize : 0);
            properties(swap ? 0 : width-rightSize);
        }
        artwork();
        rect(Box(0,height-27,width,height),band);
        auto b = book;
        const info = report.length ? report : proposed ?
            (compareOriginal ? "Original visible   /   edits paused"w : "Proposed stroke   /   waiting for your decision"w) :
            sharing ? "Assistant enabled   /   Esc to take over"w :
            b.file.image.active ? "Painting  /  pending release"w :
            !b.file.opened ? "Ready  /  automatic local draft on first stroke"w :
            !b.file.writable ? "Read only  /  save a copy"w :
            b.draft ? "Local draft saved  /  File > Open local draft  /  Ctrl+S to name"w :
            "Saved  /  Ctrl+Tab for the vector studio"w;
        label(Box(11,height-27,width-200,height),info,report.length?accent:teal);
        Label status;
        status.add("Revision "w); status.number(b.file.image.revision);
        status.add("     "w); status.number(cast(uint)(scale*dpi/96*100+.5)); status.add("%"w);
        label(Box(width-200,height-27,width,height),status.value,muted,true);
        target = null; paint = null; regular = key = null;
    }
}
