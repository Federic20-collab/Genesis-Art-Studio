// SPDX-License-Identifier: 0BSD
module studio.platform.png;

import core.sys.windows.basetyps : GUID;
import core.sys.windows.objbase : CoInitializeEx, CoUninitialize, CoCreateInstance;
import core.sys.windows.objidl : IStream;
import core.sys.windows.unknwn : IUnknown;
import core.sys.windows.windef : HGLOBAL;
import core.sys.windows.winnt : LARGE_INTEGER, ULARGE_INTEGER;
import core.sys.windows.winbase : GlobalLock, GlobalUnlock;
import studio.curves;
import studio.ink;
import studio.view;
import studio.preview : RasterFrame, PngResult, PreviewMap, PixelTrace;

enum PngMode { transparent = 1, white, trimmed }
import studio.platform.files;
import studio.platform.direct2d;

// These identifiers and COM method slots follow the installed Windows SDK.
private enum factoryClass = GUID(0xcacaf262,0x9370,0x4615,[0xa1,0x3b,0x9f,0x55,0x39,0xda,0x4c,0x0a]);
private enum factoryInterface = GUID(0xec5ec8a9,0xc395,0x4314,[0x9c,0x77,0x54,0xd7,0xa9,0x35,0xff,0x70]);
private immutable GUID png = GUID(0x1b7cfaf4,0x713f,0x473c,[0xbb,0xcd,0x61,0x37,0x42,0x5f,0xae,0xaf]);
private immutable GUID pbgra = GUID(0x6fddc324,0x4e03,0x4bfe,[0xb1,0x85,0x3d,0x77,0x76,0x8d,0xc9,0x10]);
private immutable GUID bgra = GUID(0x6fddc324,0x4e03,0x4bfe,[0xb1,0x85,0x3d,0x77,0x76,0x8d,0xc9,0x0f]);

private extern(Windows)
{
    int CreateStreamOnHGlobal(HGLOBAL,int,IStream*);
    int GetHGlobalFromStream(IStream,HGLOBAL*);

    interface Imaging : IUnknown
    {
        int fromFile(const(wchar)*,const(GUID)*,uint,uint,Decoder*);
        void _stream(); void _handle(); void _info(); void _decoder();
        int encoder(const(GUID)*,const(GUID)*,Encoder*);
        void _palette();
        int converter(Converter*);
        void _scale(); void _clip(); void _flip(); void _newStream(); void _color(); void _transform();
        int bitmap(uint,uint,const(GUID)*,uint,Bitmap*);
    }

    interface Decoder : IUnknown
    {
        void _capability(); void _init();
        int format(GUID*);
        void _info(); void _palette(); void _meta(); void _preview(); void _profiles(); void _thumb();
        int count(uint*);
        int frame(uint,Decoded*);
    }

    interface Decoded : IUnknown
    {
        int size(uint*,uint*);
    }

    interface Bitmap : IUnknown
    {
        void _size(); void _format(); void _resolution(); void _palette(); void _copy();
        int lock(const(void)*,uint,BitmapLock*);
    }

    interface BitmapLock : IUnknown
    {
        void _size();
        int getStride(uint*);
        int pointer(uint*,ubyte**);
    }

    interface Converter : IUnknown
    {
        void _size(); void _format(); void _resolution(); void _palette();
        int copyPixels(const(void)*,uint,uint,ubyte*);
        int initialize(IUnknown,const(GUID)*,uint,IUnknown,double,uint);
    }

    interface Encoder : IUnknown
    {
        int initialize(IStream,uint);
        void _format(); void _info(); void _colors(); void _palette(); void _thumbnail(); void _preview();
        int frame(Frame*,void*);
        int commit();
    }

    interface Frame : IUnknown
    {
        int initialize(void*);
        int size(uint,uint);
        int resolution(double,double);
        int format(GUID*);
        void _colors(); void _palette(); void _thumbnail(); void _pixels();
        int source(IUnknown,const(void)*);
        int commit();
    }
}

private __gshared InkCache ink;

private bool paintRange(Factory factory, Bitmap bitmap, ref InkCache cache, ref const View page,
                        const(Stroke)[] items, size_t start, size_t end, bool white, const(Box)* clip)
{
    TargetOptions options;
    options.kind = 1;
    options.format = 87; // B8G8R8A8_UNORM, premultiplied, at 96 DPI.
    options.alpha = 1;
    WindowTarget target;
    if (factory.createBitmapTarget(bitmap,&options,&target) < 0) return false;
    scope(exit) release(target);
    SolidBrush brush;
    auto transparent = Color(0,0,0,0);
    if (target.createSolidBrush(&transparent,null,&brush) < 0) return false;
    scope(exit) release(brush);
    scope(exit) cache.detachTarget();
    target.begin();
    auto paper = Color(1,1,1,1);
    target.clear(white ? &paper : &transparent);
    // Clip only the ink. Clearing the entire target first keeps every
    // margin transparent (or white) even when a path crosses the old edge.
    if (clip) target.pushClip(clip,0);
    const ok = cache.draw(factory,target,brush,page,items,start,end);
    if (clip) target.popClip();
    return target.end(null,null) >= 0 && ok;
}

private struct Access
{
    BitmapLock handle;
    uint stride;
    ubyte* data;

    bool open(Bitmap bitmap, uint flags, uint width, uint height)
    {
        uint bytes;
        return bitmap.lock(null,flags,&handle) >= 0 && handle.getStride(&stride) >= 0 &&
            handle.pointer(&bytes,&data) >= 0 && data && stride >= width*4UL &&
            height && bytes >= stride*(height-1UL)+width*4UL;
    }
}

version (WorkspaceTests)
{
    // Exercise the real canvas on an in-memory Direct2D surface without opening a window.
    struct CanvasProbe
    {
        private Bitmap bitmap;
        private Pixels size;

        void close() { release(bitmap); }

        bool open(Factory factory, Pixels pixels, ref WindowTarget target)
        {
            Imaging imaging;
            auto cls = factoryClass, iid = factoryInterface;
            if (CoCreateInstance(&cls,null,1,&iid,cast(void**)&imaging) < 0) return false;
            scope(exit) release(imaging);
            size = pixels;
            auto options = TargetOptions(1,87,1);
            return imaging.bitmap(size.w,size.h,&pbgra,2,&bitmap) >= 0 &&
                   factory.createBitmapTarget(bitmap,&options,&target) >= 0;
        }

        bool capture(ref Block frame)
        {
            Access pixels;
            scope(exit) release(pixels.handle);
            const row = size.w*4;
            if (!pixels.open(bitmap,1,size.w,size.h) || !frame.allocate(row*size.h)) return false;
            foreach (y; 0 .. size.h)
            {
                const src = cast(const(char)*)(pixels.data+y*pixels.stride);
                frame.bytes[y*row..(y+1)*row] = src[0..row];
            }
            return true;
        }

        uint rgb(uint x, uint y)
        {
            Access pixels;
            scope(exit) release(pixels.handle);
            if (x >= size.w || y >= size.h || !pixels.open(bitmap,1,size.w,size.h)) return uint.max;
            const p = pixels.data + y*pixels.stride + x*4;
            return (p[2]<<16) | (p[1]<<8) | p[0];
        }
    }
}

private uint rounded(uint n) { return (n+127)/255; }

// Blend premultiplied, encoded RGB. The two uncovered regions keep their
// original color in source-over. For clipped paint use source-atop instead.
// Only the overlap and uncovered destination remain, preserving base alpha.
private void merge(ubyte* dst, const(ubyte)* src, uint width, Blend mode, bool atop)
{
    foreach (i; 0 .. width)
    {
        auto s = src+4*i;
        const uint sa = s[3];
        if (!sa) continue;
        auto d = dst+4*i;
        const uint da = d[3];
        if (atop && !da) continue;
        if ((!atop || da == 255) && (!da || (sa == 255 && mode == Blend.normal)))
        {
            d[0..4] = s[0..4];
            continue;
        }
        const alpha = atop ? da : sa+rounded(da*(255-sa));
        foreach (c; 0 .. 3)
        {
            const uint a = s[c], b = d[c];
            uint value;
            final switch (mode)
            {
                case Blend.normal: value = rounded(a*(atop ? da : 255)+b*(255-sa)); break;
                case Blend.multiply: value = rounded((atop ? 0 : a*(255-da))+b*(255-sa)+a*b); break;
                case Blend.screen: value = atop ? b+rounded(a*(da-b)) : a+b-rounded(a*b); break;
            }
            d[c] = cast(ubyte)(value > alpha ? alpha : value);
        }
        d[3] = cast(ubyte)alpha;
    }
}

private bool composite(Bitmap dest, Bitmap source, uint width, uint height, Blend mode, bool atop)
{
    Access src, dst;
    scope(exit) { release(src.handle); release(dst.handle); }
    if (!src.open(source,1,width,height) || !dst.open(dest,3,width,height)) return false;
    foreach (y; 0 .. height)
        merge(dst.data+y*dst.stride,src.data+y*src.stride,width,mode,atop);
    return true;
}

bool needsBlend(const(Stroke)[] items)
{
    foreach (ref s; items)
        if (s.maskFor || s.layerMask != Mask.none ||
            (!s.invisible() && s.layerOpacity && (s.clipBase || s.layerBlend != Blend.normal))) return true;
    return false;
}

// A mask is ordinary vector ink rendered on clear pixels. Use just its
// coverage after coats and row opacity, regardless of the artist's RGB.
private bool paintLayer(Imaging imaging, Factory factory, Bitmap output, ref Bitmap mask,
                        ref InkCache cache, ref const View page, const(Stroke)[] items,
                        size_t first, size_t end, const(Box)* clip)
{
    const row = &items[first];
    if (row.layerMask == Mask.none) return paintRange(factory,output,cache,page,items,first,end,false,clip);
    const hide = row.layerMask == Mask.hide;
    if (end == items.length || items[end].maskFor != row.layer)
        return paintRange(factory,output,cache,page,items,first,hide ? end : first,false,clip);
    const width = cast(uint)page.width, height = cast(uint)page.height;
    if (mask is null && imaging.bitmap(width,height,&pbgra,2,&mask) < 0) return false;
    if (!paintRange(factory,output,cache,page,items,first,end,false,clip) ||
        !paintRange(factory,mask,cache,page,items,end,layerEnd(items,end),false,clip)) return false;
    Access src, dst;
    scope(exit) { release(src.handle); release(dst.handle); }
    if (!src.open(mask,1,width,height) || !dst.open(output,3,width,height)) return false;
    foreach (y; 0 .. height)
    {
        auto alpha = src.data+y*src.stride+3;
        auto pixels = dst.data+y*dst.stride;
        foreach (x; 0 .. width)
        {
            const uint a = alpha[4*x];
            const factor = hide ? 255-a : a;
            if (factor == 255) continue;
            auto p = pixels+4*x;
            foreach (c; 0 .. 4) p[c] = cast(ubyte)rounded(p[c]*factor);
        }
    }
    return true;
}

// Consecutive normal layers can share one pass. Each other layer paints
// its complete contents, including coats and opacity, onto clear pixels.
private bool compose(Imaging imaging, Factory factory, Bitmap output, ref InkCache cache,
                     ref const View page, const(Stroke)[] items, bool paper, const(Box)* clip = null)
{
    cache.detachTarget();
    if (!needsBlend(items))
        return paintRange(factory,output,cache,page,items,0,items.length,paper,clip);
    const width = cast(uint)page.width, height = cast(uint)page.height;
    Bitmap temp, paint, mask;
    scope(exit) { release(temp); release(paint); release(mask); }
    bool started;
    size_t limit;
    for (size_t first; first < items.length; first = limit)
    {
        const base = &items[first];
        limit = layerEnd(items,first);
        // A missing base is an empty layer. Never fall through to the
        // previous painted row, even when it fills the entire page.
        if (base.clipBase || base.maskFor) continue;
        if (base.layerBlend == Blend.normal && base.layerMask == Mask.none)
        {
            while (limit < items.length && !items[limit].clipBase && !items[limit].maskFor &&
                   items[limit].layerMask == Mask.none && items[limit].layerBlend == Blend.normal)
            {
                const end = layerEnd(items,limit);
                if (end < items.length && (items[end].maskFor || items[end].clipBase == items[limit].layer)) break;
                limit = end;
            }
        }
        if (started && temp is null && imaging.bitmap(width,height,&pbgra,2,&temp) < 0) return false;
        auto group = started ? temp : output;
        if (!paintLayer(imaging,factory,group,mask,cache,page,items,first,limit,clip)) return false;
        limit = skipMasks(items,limit);
        while (limit < items.length && items[limit].clipBase == base.layer)
        {
            const end = layerEnd(items,limit);
            const child = &items[limit];
            if (!child.layerHidden && child.layerOpacity && !base.layerHidden && base.layerOpacity)
            {
                if (paint is null && imaging.bitmap(width,height,&pbgra,2,&paint) < 0) return false;
                if (!paintLayer(imaging,factory,paint,mask,cache,page,items,limit,end,clip) ||
                    !composite(group,paint,width,height,child.layerBlend,true)) return false;
            }
            limit = skipMasks(items,end);
        }
        if (started && !composite(output,group,width,height,base.layerBlend,false)) return false;
        started = true;
    }
    if (!started && !paintRange(factory,output,cache,page,items,0,0,false,clip)) return false;
    // Paper, canvas guides and the pasteboard sit outside the isolated artwork.
    if (paper)
    {
        Access pixels;
        scope(exit) release(pixels.handle);
        if (!pixels.open(output,3,width,height)) return false;
        foreach (y; 0 .. height)
        {
            auto row = pixels.data+y*pixels.stride;
            foreach (x; 0 .. width)
            {
                auto p = row+4*x;
                const white = 255-p[3];
                foreach (c; 0 .. 3) p[c] = cast(ubyte)(p[c]+white);
                p[3] = 255;
            }
        }
    }
    return true;
}

// PBGRA channels already contain coverage. A weighted sum keeps that
// coverage intact. Apply it once after all color blending and masking.
private bool grayscaleBitmap(Bitmap bitmap, uint width, uint height)
{
    Access pixels;
    scope(exit) release(pixels.handle);
    if (!pixels.open(bitmap,3,width,height)) return false;
    foreach (y; 0 .. height)
    {
        auto row = pixels.data+y*pixels.stride;
        foreach (x; 0 .. width)
        {
            auto p = row+4*x;
            const gray = cast(ubyte)((2126*p[2]+7152*p[1]+722*p[0]+5000)/10000);
            p[0] = p[1] = p[2] = gray;
        }
    }
    return true;
}

// The interactive bitmap covers the viewport at physical pixel resolution.
// Hover, selection handles and guides reuse it until the view or ink changes.
struct BlendCanvas
{
    private IUnknown image;
    private View last;
    private bool lastGray;
    private RenderRows!Stroke saved;
    version (WorkspaceTests) size_t rowCount() const { return saved.data.length; }
    private size_t count;

    void clear() { release(image); saved.reset(); count = 0; }

    private bool matches(ref const View view, const(Stroke)[] items) const
    {
        if (image is null || last != view || count != items.length) return false;
        foreach (i,ref s; items) if (s != saved.data[i]) return false;
        return true;
    }

    bool draw(Factory factory, WindowTarget target, ref InkCache cache,
              ref const View view, const(Stroke)[] items, bool grayscale)
    {
        const ratio = view.pixelRatio;
        const width = cast(uint)(view.width*ratio+0.99999);
        const height = cast(uint)(view.height*ratio+0.99999);
        if (!width || !height || items.length > maxCurves) return false;
        if (lastGray != grayscale || !matches(view,items))
        {
            if (!saved.reserve(items.length)) return false;
            if (!items.length) saved.reset();
            release(image);
            if (CoInitializeEx(null,2) < 0) return false;
            scope(exit) CoUninitialize();
            Imaging imaging;
            auto cls = factoryClass, iid = factoryInterface;
            if (CoCreateInstance(&cls,null,1,&iid,cast(void**)&imaging) < 0) return false;
            scope(exit) release(imaging);
            Bitmap output;
            if (imaging.bitmap(width,height,&pbgra,2,&output) < 0) return false;
            scope(exit) release(output);
            View page;
            page.page = view.page;
            page.resize(width,height,0,1);
            page.zoom = view.zoom;
            page.center = view.document(Point(width/(2*ratio),view.top+height/(2*ratio)));
            if (!compose(imaging,factory,output,cache,page,items,false) ||
                (grayscale && !grayscaleBitmap(output,width,height)) ||
                target.createFromWic(output,null,&image) < 0) return false;
            last = view;
            lastGray = grayscale;
            count = items.length;
            foreach (i,ref s; items) saved.data[i] = s;
        }
        auto dest = Box(0,cast(float)view.top,cast(float)(width/ratio),cast(float)(view.top+height/ratio));
        target.drawBitmap(image,&dest,1,0,null);
        return true;
    }
}

// WICRect names the source region in the final raster. No vector bounds,
// color thresholds or second render can change an antialiased edge.
private struct Region { int x, y, width, height; }
static assert(Region.sizeof == 16);

private bool trimMargins(Bitmap bitmap, uint width, uint height, out Region region)
{
    Access pixels;
    scope(exit) release(pixels.handle);
    if (!pixels.open(bitmap,1,width,height)) return false;
    uint left = width, top = height, right, bottom;
    foreach (y; 0 .. height)
    {
        const row = pixels.data + y*pixels.stride;
        uint first;
        while (first < width && !row[4*first+3]) ++first;
        if (first == width) continue;
        uint last = width;
        while (last > first+1 && !row[4*(last-1)+3]) --last;
        if (first < left) left = first;
        if (last > right) right = last;
        if (top == height) top = y;
        bottom = y+1;
    }
    if (right) region = Region(left,top,right-left,bottom-top);
    return true;
}

private bool encode(Imaging factory, Converter pixels, IStream stream, uint width, uint height,
                    const(Region)* region)
{
    Encoder encoder;
    if (factory.encoder(&png,null,&encoder) < 0) return false;
    scope(exit) release(encoder);
    if (encoder.initialize(stream,2) < 0) return false;
    Frame frame;
    if (encoder.frame(&frame,null) < 0) return false;
    scope(exit) release(frame);
    GUID format = bgra;
    return frame.initialize(null) >= 0 && frame.size(width,height) >= 0 &&
           frame.resolution(96,96) >= 0 && frame.format(&format) >= 0 && format == bgra &&
           frame.source(pixels,region) >= 0 && frame.commit() >= 0 && encoder.commit() >= 0;
}

// Render one output pixel through the same transforms and compositing path
// as PNG. Measure row alpha after masking, then trace coverage within
// visible rows. No object colors are used as IDs.
private bool alphaAt(Bitmap bitmap, out ubyte alpha)
{
    Access pixels;
    scope(exit) release(pixels.handle);
    if (!pixels.open(bitmap,1,1,1)) return false;
    alpha = pixels.data[3];
    return true;
}

bool tracePixel(const(Stroke)[] items, ref const PreviewMap map, uint x, uint y, ref PixelTrace result)
{
    import studio.layers : maxLayers;
    if (items.length > maxCurves || x >= map.image.width || y >= map.image.height) return false;
    if (CoInitializeEx(null,2) < 0) return false;
    scope(exit) CoUninitialize();
    Imaging imaging;
    auto cls = factoryClass, iid = factoryInterface;
    if (CoCreateInstance(&cls,null,1,&iid,cast(void**)&imaging) < 0) return false;
    scope(exit) release(imaging);
    Bitmap bitmap, mask;
    if (imaging.bitmap(1,1,&pbgra,2,&bitmap) < 0) return false;
    scope(exit) { release(bitmap); release(mask); }
    auto factory = createFactory();
    if (factory is null) return false;
    scope(exit) release(factory);
    scope(exit) { ink.trim(0); ink.crop = InkCrop.init; }
    View page;
    page.page = map.frame.page;
    page.resize(1,1,0,1);
    page.zoom = map.frame.zoom;
    page.center = map.document(x,y);
    ink.crop = InkCrop(page);
    const left = map.frame.offset.x-x-map.image.trimX;
    const top = map.frame.offset.y-y-map.image.trimY;
    auto bounds = Box(cast(float)left,cast(float)top,
                      cast(float)(left+map.frame.sourceRect.width*page.zoom),
                      cast(float)(top+map.frame.sourceRect.height*page.zoom));
    const(Box)* clip = map.frame.clipPage || map.frame.cropExtent.x > 0 ? &bounds : null;
    if (!compose(imaging,factory,bitmap,ink,page,items,false,clip) ||
        !alphaAt(bitmap,result.alpha)) return false;
    if (!result.alpha) return true;

    struct Row { size_t start, end; ubyte alpha; }
    Row[maxLayers] rows;
    int count;
    for (size_t i; i < items.length;)
    {
        if (count == maxLayers) return false;
        auto row = &rows[count++];
        row.start = i;
        row.end = layerEnd(items,i);
        if (!items[i].maskFor && !items[i].layerHidden && items[i].layerOpacity)
        {
            if (!paintLayer(imaging,factory,bitmap,mask,ink,page,items,i,row.end,clip) ||
                !alphaAt(bitmap,row.alpha)) return false;
        }
        i = row.end;
    }

    bool includeRow(int index)
    {
        const row = rows[index];
        foreach_reverse (i; row.start .. row.end)
        {
            const s = &items[i];
            if (s.invisible() || !s.layerOpacity || ink.crop.outside(*s)) continue;
            // Opacity is applied to the row as a whole. Isolate geometry
            // at full row opacity to stop behind an opaque upper path.
            Stroke[1] isolated = void;
            isolated[0] = *s;
            isolated[0].layerOpacity = 100;
            ubyte a;
            if (!paintRange(factory,bitmap,ink,page,isolated[],0,1,false,clip) ||
                !alphaAt(bitmap,a)) return false;
            if (!a) continue;
            result.included[i] = true;
            result.coverage[i] = a;
            if (a < 255 || s.coat || s.layerBlend != Blend.normal) result.uncertain = true;
            if (a == 255) break;
        }
        return true;
    }

    // Work front to back. Clipped paint needs its base coverage even
    // when it is opaque. A blend can depend on the underlying colors.
    for (int end = count; end > 0;)
    {
        int base = end-1;
        while (base >= 0 && (items[rows[base].start].maskFor || items[rows[base].start].clipBase)) --base;
        if (base < 0) break;
        const anchor = &items[rows[base].start];
        if (rows[base].alpha)
        {
            bool covered;
            foreach_reverse (j; base .. end)
            {
                const s = &items[rows[j].start];
                if (s.maskFor || !rows[j].alpha || (j != base && (covered || s.clipBase != anchor.layer))) continue;
                if (!includeRow(j)) return false;
                if (s.layerMask != Mask.none && j+1 < end && items[rows[j+1].start].maskFor == s.layer)
                {
                    if (!includeRow(j+1)) return false;
                }
                if (rows[j].alpha == 255 && s.layerBlend == Blend.normal) covered = true;
            }
            if (rows[base].alpha == 255 && anchor.layerBlend == Blend.normal) break;
        }
        end = base;
    }
    return true;
}

private bool produce(const(wchar)* path, Block* memory, const(Stroke)[] items, ref const RasterFrame area,
                     bool raw = false, PngResult* result = null, size_t byteLimit = 8*1024*1024)
{
    if (result) *result = PngResult.init;
    if (area.trim && (raw || area.paper)) return false;
    if (area.grayscale && (raw || !memory)) return false;
    if (CoInitializeEx(null,2) < 0) return false;
    scope(exit) CoUninitialize();
    Imaging factory;
    auto cls = factoryClass, iid = factoryInterface;
    if (CoCreateInstance(&cls,null,1,&iid,cast(void**)&factory) < 0) return false;
    scope(exit) release(factory);
    Bitmap bitmap;
    if (factory.bitmap(area.width,area.height,&pbgra,2,&bitmap) < 0) return false;
    scope(exit) release(bitmap);
    auto drawing = createFactory();
    if (drawing is null) return false;
    scope(exit) release(drawing);
    scope(exit) ink.trim(0);
    View page;
    page.page = area.page;
    page.resize(area.width,area.height,0,1);
    page.zoom = area.zoom;
    page.center = Point(area.x+(area.width*0.5-area.offset.x)/area.zoom,
                        area.y+(area.height*0.5-area.offset.y)/area.zoom);
    auto clip = Box(cast(float)area.offset.x,cast(float)area.offset.y,
                    cast(float)(area.offset.x+area.page.width*area.zoom),
                    cast(float)(area.offset.y+area.page.height*area.zoom));
    // A rounded-up output pixel must not reveal the neighboring page content.
    const clipCrop = area.cropExtent.x > 0;
    if (clipCrop) clip = Box(0,0,cast(float)area.cropExtent.x,cast(float)area.cropExtent.y);
    ink.crop = InkCrop(page);
    scope(exit) ink.crop = InkCrop.init;
    if (!compose(factory,drawing,bitmap,ink,page,items,area.paper,area.clipPage || clipCrop ? &clip : null)) return false;
    if (area.grayscale && !grayscaleBitmap(bitmap,area.width,area.height)) return false;
    Region region;
    if (area.trim)
    {
        if (!trimMargins(bitmap,area.width,area.height,region)) return false;
        if (!region.width)
        {
            if (result) result.empty = true;
            return false; // Leave any existing destination untouched.
        }
    }
    // The eyedropper and the PNG encoder read the same straight-alpha pixels.
    Converter pixels;
    if (factory.converter(&pixels) < 0) return false;
    scope(exit) release(pixels);
    if (pixels.initialize(bitmap,&bgra,0,null,0,0) < 0) return false;
    if (raw)
    {
        const stride = area.width*4;
        const size = stride*area.height;
        if (!memory.allocate(size)) return false;
        if (pixels.copyPixels(null,stride,size,cast(ubyte*)memory.bytes.ptr) >= 0) return true;
        memory.free();
        return false;
    }
    IStream stream;
    if (CreateStreamOnHGlobal(null,1,&stream) < 0) return false;
    scope(exit) release(stream);
    const width = area.trim ? cast(uint)region.width : area.width;
    const height = area.trim ? cast(uint)region.height : area.height;
    if (!encode(factory,pixels,stream,width,height,area.trim ? &region : null)) return false;
    ULARGE_INTEGER end;
    HGLOBAL data;
    if (stream.Seek(LARGE_INTEGER.init,2,&end) < 0 || !end.QuadPart ||
        GetHGlobalFromStream(stream,&data) < 0) return false;
    auto first = cast(const(ubyte)*)GlobalLock(data);
    if (!first) return false;
    scope(exit) GlobalUnlock(data);
    if (!memory)
    {
        if (!writeFile(path,first[0..end.QuadPart])) return false;
    }
    else
    {
        if (end.QuadPart > byteLimit || !memory.allocate(end.QuadPart)) return false;
        memory.bytes[] = (cast(const(char)*)first)[0..end.QuadPart];
    }
    if (result) *result = PngResult(width,height,false,cast(uint)region.x,cast(uint)region.y);
    return true;
}

// Corrections reuse the full PNG compositor on native-size tiles.
bool renderTile(ref Block result, const(Stroke)[] items, Page canvas, PageRegion tile)
{
    RasterFrame area;
    if (tile.width > 1024 || tile.height > 1024 || !area.crop(canvas,tile)) return false;
    return produce(null,&result,items,area,true);
}

// Seam checks use a single native-resolution row or column, never a
// full-page pixel buffer. Keep the same mask, clipping and blend rules.
bool renderStrip(ref Block result, const(Stroke)[] items, Page canvas, PageRegion strip)
{
    RasterFrame area;
    if ((strip.width != 1 && strip.height != 1) || !area.crop(canvas,strip)) return false;
    return produce(null,&result,items,area,true);
}

// A bounded straight-alpha image for comparing the entire visible scene.
bool renderOverview(ref Block result, const(Stroke)[] items, bool paper, Page canvas)
{
    import studio.view : ResizeAnchor;
    RasterFrame frame;
    return !paper && frame.fitPage(canvas,Page(128,128),ResizeAnchor.topLeft) &&
           produce(null,&result,items,frame,true);
}

// The paint renderer supplies straight-alpha BGRA. Use the same Windows
// encoder as vector documents, without a second premultiplication round trip.
// Read one local PNG as straight-alpha, eight-bit sRGB samples. Profiles
// and auxiliary metadata are deliberately not transferred to the project.
bool readPixels(const(wchar)* path,ref Block data,out uint width,out uint height)
{
    if (!path || data.bytes.length || CoInitializeEx(null,2)<0) return false;
    scope(exit) CoUninitialize();
    Imaging factory;
    auto cls=factoryClass,iid=factoryInterface;
    if (CoCreateInstance(&cls,null,1,&iid,cast(void**)&factory)<0) return false;
    scope(exit) release(factory);
    Decoder source;
    if (factory.fromFile(path,null,0x80000000u,0,&source)<0) return false;
    scope(exit) release(source);
    GUID format;
    uint count;
    if (source.format(&format)<0 || format!=png || source.count(&count)<0 || count!=1) return false;
    Decoded frame;
    if (source.frame(0,&frame)<0) return false;
    scope(exit) release(frame);
    if (frame.size(&width,&height)<0 || !width || !height || width>8192 || height>8192) return false;
    Converter pixels;
    if (factory.converter(&pixels)<0) return false;
    scope(exit) release(pixels);
    if (pixels.initialize(frame,&bgra,0,null,0,0)<0 || !data.allocate(width*height*4)) return false;
    if (pixels.copyPixels(null,4*width,4*width*height,cast(ubyte*)data.bytes.ptr)<0)
    { data.free(); return false; }
    return true;
}

bool writePixels(const(wchar)* path, const(uint)[] rgba, uint width, uint height, Block* memory = null)
{
    if (!width || !height || width > 8192 || height > 8192 ||
        rgba.length != width*height || CoInitializeEx(null,2) < 0) return false;
    scope(exit) CoUninitialize();
    Imaging factory;
    auto cls = factoryClass, iid = factoryInterface;
    if (CoCreateInstance(&cls,null,1,&iid,cast(void**)&factory) < 0) return false;
    scope(exit) release(factory);
    Bitmap bitmap;
    if (factory.bitmap(width,height,&bgra,2,&bitmap) < 0) return false;
    scope(exit) release(bitmap);
    {
        Access pixels;
        scope(exit) release(pixels.handle);
        if (!pixels.open(bitmap,2,width,height)) return false;
        foreach (y; 0 .. height)
        {
            auto row = cast(uint*)(pixels.data+y*pixels.stride);
            foreach (x; 0 .. width) row[x] = rgba[y*width+x];
        }
    }
    Converter pixels;
    if (factory.converter(&pixels) < 0) return false;
    scope(exit) release(pixels);
    if (pixels.initialize(bitmap,&bgra,0,null,0,0) < 0) return false;
    IStream stream;
    if (CreateStreamOnHGlobal(null,1,&stream) < 0) return false;
    scope(exit) release(stream);
    if (!encode(factory,pixels,stream,width,height,null)) return false;
    ULARGE_INTEGER end;
    HGLOBAL data;
    if (stream.Seek(LARGE_INTEGER.init,2,&end) < 0 || !end.QuadPart ||
        GetHGlobalFromStream(stream,&data) < 0) return false;
    auto first = cast(const(ubyte)*)GlobalLock(data);
    if (!first) return false;
    scope(exit) GlobalUnlock(data);
    if (memory)
    {
        if (end.QuadPart > 8*1024*1024 || !memory.allocate(end.QuadPart)) return false;
        foreach (i;0..end.QuadPart) memory.bytes[i] = cast(char)first[i];
        return true;
    }
    return path && writeFile(path,first[0..end.QuadPart],false);
}

bool renderPixels(ref Block result, const(Stroke)[] items, bool paper, Page canvas = Page.init)
{
    RasterFrame area;
    area.page = canvas;
    area.width = canvas.width;
    area.height = canvas.height;
    area.paper = paper;
    return produce(null,&result,items,area,true);
}

bool renderPng(ref Block result, const(Stroke)[] items, ref const RasterFrame area, PngResult* info = null)
{
    return produce(null,&result,items,area,false,info);
}

// A native full-height column can exceed the Live packet budget. Keep
// the higher cap local to this validated, unscaled export.
bool renderViewColumn(ref Block result, const(Stroke)[] items, Page page, PageRegion column)
{
    RasterFrame area;
    if (column.y || column.height != page.height || !area.crop(page,column)) return false;
    return produce(null,&result,items,area,false,null,5*area.width*area.height+65536);
}

// Render from the original vectors. No editable widths or document state change.
bool writePngAtSize(const(wchar)* path, const(Stroke)[] items, Page canvas, Page pixels,
                    ResizeAnchor anchor, PngMode mode = PngMode.transparent, PngResult* result = null)
{
    RasterFrame area;
    if (!area.fitPage(canvas,pixels,anchor))
    {
        if (result) *result = PngResult.init;
        return false;
    }
    return writeFrame(path,items,area,mode,result);
}

bool writePngRegion(const(wchar)* path, const(Stroke)[] items, Page canvas, PageRegion region,
                    PngMode mode = PngMode.transparent, PngResult* result = null, RegionScale scale = RegionScale.init)
{
    RasterFrame area;
    if (!area.crop(canvas,region,scale))
    {
        if (result) *result = PngResult.init;
        return false;
    }
    return writeFrame(path,items,area,mode,result);
}

private bool writeFrame(const(wchar)* path, const(Stroke)[] items, ref RasterFrame area,
                        PngMode mode, PngResult* result)
{
    area.paper = mode == PngMode.white;
    area.trim = mode == PngMode.trimmed;
    return produce(path,null,items,area,false,result);
}

// The original paired Lagoon proof uses a wide proof surface.
bool writePng(const(wchar)* path, const(Stroke)[] items, uint width)
{
    return writePng(path,items,Page(width,Sheet.height));
}

bool writePng(const(wchar)* path, const(Stroke)[] items, Page canvas = Page.init)
{
    return writePngAtSize(path,items,canvas,canvas,ResizeAnchor.center);
}
