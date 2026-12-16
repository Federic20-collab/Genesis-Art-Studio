// SPDX-License-Identifier: 0BSD
module studio.preview;

import studio.curves : Stroke, maxCurves;
import studio.document : Reader, Writer;
import studio.platform.files : Block;
import studio.view : Sheet, Point, Page, PageFit, PageRegion, RegionScale, ResizeAnchor, resizeNames, maxPageEdge;

struct RasterFrame
{
    uint x, y;
    uint width = Sheet.width, height = Sheet.height; // Output dimensions.
    double zoom = 1;
    bool paper;
    Page page;
    Point offset; // Page origin in output pixels for a proportional export.
    bool clipPage;
    bool trim; // Remove transparent margins at the rendered resolution.

    Point cropExtent; // Fractional right and bottom edges for a rounded custom size.
    bool grayscale; // Optional in-memory Live preview. Independent of the workspace.

    PageRegion sourceRect; // Exact document edges before scaling or trimming.

    bool crop(Page source, PageRegion region, RegionScale scale = RegionScale.init)
    {
        const output = region.pixels(source,scale);
        if (!output.valid()) return false;
        this = RasterFrame(region.x,region.y,output.width,output.height,scale.factor(region),false,source);
        sourceRect = region;
        if (scale.exact())
        {
            const w = region.width*zoom, h = region.height*zoom;
            if (w+1e-8 < width || h+1e-8 < height) cropExtent = Point(w,h);
        }
        return true;
    }

    bool fitPage(Page source, Page output, ResizeAnchor anchor)
    {
        if (!source.valid() || !output.valid() || cast(uint)anchor >= resizeNames.length) return false;
        const fit = PageFit(source,output,anchor);
        this = RasterFrame(0,0,output.width,output.height,fit.scale(),false,source,fit.offset,source.width*output.height != source.height*output.width);
        sourceRect = PageRegion(0,0,source.width,source.height);
        return true;
    }
}

struct PngResult
{
    uint width, height; // Encoded image dimensions, possibly smaller than the frame.
    bool empty; // No nonzero alpha at this resolution.
    uint trimX, trimY; // First retained pixel in the untrimmed frame.
}

// Keep only the transform after a PNG transfer. The image buffer still
// belongs to a single connection, while this ticket spans tool calls.
struct PreviewMap
{
    uint id, revision;
    RasterFrame frame;
    PngResult image;

    Point document(uint x, uint y) const
    {
        return Point(frame.x+(x+image.trimX+0.5-frame.offset.x)/frame.zoom,
                     frame.y+(y+image.trimY+0.5-frame.offset.y)/frame.zoom);
    }

    bool outside(uint x, uint y) const
    {
        const left = frame.offset.x, top = frame.offset.y;
        const u = x+image.trimX, v = y+image.trimY;
        return u+1 <= left || v+1 <= top ||
               u >= left+frame.sourceRect.width*frame.zoom ||
               v >= top+frame.sourceRect.height*frame.zoom;
    }

    void header(ref Writer w) const
    {
        const r = frame.sourceRect;
        w.add(" map "); w.number(id);
        w.put(' '); w.number(r.x); w.put(' '); w.number(r.y);
        w.put(' '); w.number(r.width); w.put(' '); w.number(r.height);
        w.put(' '); w.decimal(frame.zoom);
        w.put(' '); w.decimal(frame.offset.x); w.put(' '); w.decimal(frame.offset.y);
        w.put(' '); w.number(image.trimX); w.put(' '); w.number(image.trimY);
    }
}

struct PixelTrace
{
    ubyte alpha; // Artwork coverage before paper.
    ubyte[maxCurves] coverage; // Isolated path coverage, before layer effects.
    bool[maxCurves] included;
    bool uncertain;
}

alias TracePixel = bool function(const(Stroke)[], ref const PreviewMap, uint, uint, ref PixelTrace);

alias Rasterizer = bool function(ref Block, const(Stroke)[], ref const RasterFrame, PngResult*);

alias StripRenderer = bool function(ref Block, const(Stroke)[], Page, PageRegion);

alias PixelRenderer = bool function(ref Block, const(Stroke)[], bool, Page);

struct Pixel
{
    uint rgb;
    uint alpha; // Straight 8-bit coverage. An empty pixel has no usable color.
}

// A full-size capture is built once. Hover and the loupe only index this map.
// Owners clear it on completion, document changes or Live revision changes.
struct PixelMap
{
    private Block pixels;
    private bool white;
    private Page page;
    bool paper() const { return white; }
    bool ready() const { return pixels.bytes.length != 0; }
    void clear() { pixels.free(); }

    bool prepare(PixelRenderer draw, const(Stroke)[] items, bool onWhite, Page canvas = Page.init)
    {
        if (ready() && white == onWhite && page == canvas) return true;
        page = canvas;
        clear();
        white = onWhite;
        if (!page.valid() || !draw || !draw(pixels,items,onWhite,page) || pixels.bytes.length != page.width*page.height*4)
        {
            clear();
            return false;
        }
        return true;
    }

    bool read(Point p, out Pixel pixel) const
    {
        if (!ready() || !(p.x >= 0 && p.x < page.width && p.y >= 0 && p.y < page.height)) return false;
        const offset = (cast(uint)p.y*page.width+cast(uint)p.x)*4;
        const bytes = cast(const(ubyte)*)pixels.bytes.ptr+offset;
        pixel.alpha = bytes[3];
        if (pixel.alpha) pixel.rgb = (bytes[2]<<16) | (bytes[1]<<8) | bytes[0];
        return true;
    }
}

private bool finished(ref Reader r)
{
    r.skip();
    return !r.failed && r.pos == r.text.length;
}

private bool background(ref Reader r, ref RasterFrame area)
{
    const saved = r.pos;
    area.paper = r.take("white");
    if (!area.paper) { r.pos = saved; if (!r.take("transparent")) return false; }
    if (finished(r)) return true;
    const suffix = r.pos;
    if (!area.paper && r.take("trim"))
    {
        area.trim = true;
        if (finished(r)) return true;
    }
    else r.pos = suffix;
    area.grayscale = r.take("grayscale");
    return area.grayscale && finished(r);
}

private bool parseArea(ref Reader r, ref RasterFrame area)
{
    const page = area.page;
    const start = r.pos;
    if (r.take("fit"))
    {
        Page output;
        output.width = r.number(maxPageEdge);
        output.height = r.number(maxPageEdge);
        const name = r.pos;
        foreach (i,key; resizeNames)
        {
            r.pos = name;
            if (r.take(key)) return area.fitPage(page,output,cast(ResizeAnchor)i) && background(r,area);
        }
        return false;
    }
    r.pos = start;
    PageRegion region;
    region.x = r.number(page.width);
    region.y = r.number(page.height);
    region.width = r.number(page.width);
    region.height = r.number(page.height);
    const pos = r.pos;
    RegionScale scale;
    if (r.take("width")) scale = RegionScale(r.number(maxPageEdge),RegionScale.Unit.width);
    else
    {
        r.pos = pos;
        if (r.take("height")) scale = RegionScale(r.number(maxPageEdge),RegionScale.Unit.height);
        else { r.pos = pos; scale = RegionScale(r.number(400)); }
    }
    return area.crop(page,region,scale) && background(r,area);
}

private void base64(ref Writer w, const(char)[] bytes)
{
    enum alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    size_t i;
    while (i < bytes.length)
    {
        const n = bytes.length-i;
        uint word = cast(ubyte)bytes[i++] << 16;
        if (n >= 2) word |= cast(ubyte)bytes[i++] << 8;
        if (n >= 3) word |= cast(ubyte)bytes[i++];
        w.put(alphabet[word >> 18]);
        w.put(alphabet[(word >> 12) & 63]);
        w.put(n < 2 ? '=' : alphabet[(word >> 6) & 63]);
        w.put(n < 3 ? '=' : alphabet[word & 63]);
    }
}

// A correction compares the entire native page, including transparent
// pixels and composited edge effects. Two 1024-square BGRA tiles bound
// scratch storage independently of the size of the page.
struct CorrectionImages
{
    private Block before, after;
    PageRegion region, changed;
    uint scale, pixels;

    void clear()
    {
        before.free();
        after.free();
        pixels = 0;
        changed = PageRegion.init;
    }

    string prepare(StripRenderer raw, Rasterizer png, Page canvas,
                   const(Stroke)[] original, const(Stroke)[] proposed,
                   PageRegion allowed, uint percent)
    {
        clear();
        RasterFrame crop;
        if ((percent != 100 && percent != 200 && percent != 400) ||
            !crop.crop(canvas,allowed,RegionScale(percent))) return "invalid";
        if (!raw || !png) return "render-failed";
        int left = canvas.width, top = canvas.height, right, bottom;
        enum side = 1024;
        for (int y; y < canvas.height; y += side)
        for (int x; x < canvas.width; x += side)
        {
            const w = canvas.width-x < side ? canvas.width-x : side;
            const h = canvas.height-y < side ? canvas.height-y : side;
            const tile = PageRegion(x,y,w,h);
            Block a,b;
            scope(exit) { a.free(); b.free(); }
            if (!raw(a,original,canvas,tile) || !raw(b,proposed,canvas,tile) ||
                a.bytes.length != w*h*4 || b.bytes.length != a.bytes.length) return "render-failed";
            const from = cast(const(uint)*)a.bytes.ptr;
            const to = cast(const(uint)*)b.bytes.ptr;
            foreach (row; 0 .. h)
            foreach (col; 0 .. w)
            {
                const i = row*w+col;
                if (from[i] == to[i]) continue;
                const px = x+col, py = y+row;
                if (px < allowed.x || px >= allowed.x+allowed.width ||
                    py < allowed.y || py >= allowed.y+allowed.height) return "outside-region";
                if (px < left) left = px;
                if (py < top) top = py;
                if (px >= right) right = px+1;
                if (py >= bottom) bottom = py+1;
                ++pixels;
            }
        }
        if (!pixels) return "no-visible-change";
        changed = PageRegion(left,top,right-left,bottom-top);
        region = allowed;
        scale = percent;
        PngResult first, second;
        if (!png(before,original,crop,&first) || !png(after,proposed,crop,&second) ||
            first != PngResult(crop.width,crop.height) || first != second ||
            !before.bytes.length || !after.bytes.length ||
            before.bytes.length > 8*1024*1024 || after.bytes.length > 8*1024*1024)
        {
            clear();
            return "render-failed";
        }
        if (before.bytes[] == after.bytes[]) { clear(); return "no-visible-change"; }
        return null;
    }

    // Unlike ordinary preview chunks these can be read again after a
    // disconnect, but only while the same proposal is awaiting a decision.
    bool chunk(ref Writer w, bool proposed, uint offset) const
    {
        const bytes = proposed ? after.bytes : before.bytes;
        if (offset >= bytes.length || offset%6000) return false;
        const total = cast(uint)bytes.length;
        const end = total-offset > 6000 ? offset+6000 : total;
        w.add(" png "); w.number(region.width*scale/100);
        w.put(' '); w.number(region.height*scale/100);
        w.put(' '); w.number(total); w.put(' '); w.number(offset);
        w.put(' '); base64(w,bytes[offset..end]);
        return true;
    }
}

// One image belongs to one client connection at one revision. A response
// carries at most 6,000 bytes encoded as 8,000 characters, plus its header.
struct Preview
{
    Rasterizer render;
    private Block image;
    private PngResult output;
    private uint offset;
    private uint serial; // Both preview slots share one ticket sequence.

    void clear()
    {
        image.free();
        offset = 0;
    }

    private void answer(ref Writer w, string code, uint revision)
    {
        w.add(code);
        w.put(' ');
        w.number(revision);
    }

    void request(ref Reader r, ref Writer w, const(Stroke)[] items, uint revision, bool more, Page page = Page.init,
                 PreviewMap* mapped = null)
    {
        if (more)
        {
            const expected = r.number(uint.max);
            const next = r.number(uint.max);
            if (!finished(r)) { answer(w,"invalid",revision); return; }
            if (expected != revision) { answer(w,"stale",revision); return; }
            if (!image.bytes.length || next != offset) { answer(w,"invalid",revision); return; }
        }
        else
        {
            clear();
            RasterFrame area;
            output = PngResult.init;
            area.page = page;
            if (!parseArea(r,area)) { answer(w,"invalid",revision); return; }
            if (!render || !render(image,items,area,&output) || !image.bytes.length || image.bytes.length > 8*1024*1024 ||
                !output.width || !output.height || output.width > area.width || output.height > area.height ||
                output.trimX > area.width-output.width || output.trimY > area.height-output.height ||
                (!area.trim && (output.width != area.width || output.height != area.height)))
            {
                clear();
                answer(w,area.trim && output.empty ? "empty-preview" : "render-failed",revision);
                return;
            }
            if (mapped)
            {
                if (!++serial) ++serial;
                mapped.id = serial;
                mapped.revision = revision;
                mapped.frame = area;
                mapped.image = output;
            }
        }
        const total = cast(uint)image.bytes.length;
        const end = total-offset > 6000 ? offset+6000 : total;
        answer(w,"ok",revision);
        w.add(" png "); w.number(output.width);
        w.put(' '); w.number(output.height);
        w.put(' '); w.number(total);
        w.put(' '); w.number(offset);
        if (!more && mapped) mapped.header(w);
        w.put(' ');
        base64(w,image.bytes[offset..end]);
        offset = end;
        if (offset == total) clear();
    }
}
