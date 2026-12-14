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
import studio.preview : RasterFrame;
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
        void _filename(); void _stream(); void _handle(); void _info(); void _decoder();
        int encoder(const(GUID)*,const(GUID)*,Encoder*);
        void _palette();
        int converter(Converter*);
        void _scale(); void _clip(); void _flip(); void _newStream(); void _color(); void _transform();
        int bitmap(uint,uint,const(GUID)*,uint,IUnknown*);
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

private bool paint(IUnknown bitmap, const(Stroke)[] items, ref const RasterFrame area)
{
    auto factory = createFactory();
    if (factory is null) return false;
    scope(exit) release(factory);
    TargetOptions options;
    options.kind = 1;    // Software target at a fixed 96 DPI.
    options.format = 87; // DXGI_FORMAT_B8G8R8A8_UNORM.
    options.alpha = 1;  // Premultiplied.
    WindowTarget target;
    if (factory.createBitmapTarget(bitmap,&options,&target) < 0) return false;
    scope(exit) release(target);
    SolidBrush brush;
    auto transparent = Color(0,0,0,0);
    if (target.createSolidBrush(&transparent,null,&brush) < 0) return false;
    scope(exit) release(brush);
    scope(exit) ink.trim(0);
    View page;
    page.resize(area.width,area.height,0,1);
    page.zoom = area.zoom;
    page.center = Point(area.x+area.width/(2*area.zoom),area.y+area.height/(2*area.zoom));
    target.begin();
    auto paper = Color(1,1,1,1);
    target.clear(area.paper ? &paper : &transparent);
    const ok = ink.draw(factory,target,brush,page,items);
    return target.end(null,null) >= 0 && ok;
}

private bool encode(Imaging factory, Converter pixels, IStream stream, uint width, uint height)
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
           frame.source(pixels,null) >= 0 && frame.commit() >= 0 && encoder.commit() >= 0;
}

private bool produce(const(wchar)* path, Block* memory, const(Stroke)[] items, ref const RasterFrame area,
                     bool raw = false)
{
    if (CoInitializeEx(null,2) < 0) return false;
    scope(exit) CoUninitialize();
    Imaging factory;
    auto cls = factoryClass, iid = factoryInterface;
    if (CoCreateInstance(&cls,null,1,&iid,cast(void**)&factory) < 0) return false;
    scope(exit) release(factory);
    IUnknown bitmap;
    if (factory.bitmap(area.width,area.height,&pbgra,2,&bitmap) < 0) return false;
    scope(exit) release(bitmap);
    if (!paint(bitmap,items,area)) return false;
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
    if (!encode(factory,pixels,stream,area.width,area.height)) return false;
    ULARGE_INTEGER end;
    HGLOBAL data;
    if (stream.Seek(LARGE_INTEGER.init,2,&end) < 0 || !end.QuadPart ||
        GetHGlobalFromStream(stream,&data) < 0) return false;
    auto first = cast(const(ubyte)*)GlobalLock(data);
    if (!first) return false;
    scope(exit) GlobalUnlock(data);
    if (!memory) return writeFile(path,first[0..end.QuadPart]);
    if (end.QuadPart > 8*1024*1024 || !memory.allocate(end.QuadPart)) return false;
    memory.bytes[] = (cast(const(char)*)first)[0..end.QuadPart];
    return true;
}

bool renderPixels(ref Block result, const(Stroke)[] items, bool paper)
{
    RasterFrame area;
    area.paper = paper;
    return produce(null,&result,items,area,true);
}

bool renderPng(ref Block result, const(Stroke)[] items, ref const RasterFrame area)
{
    return produce(null,&result,items,area);
}

bool writePng(const(wchar)* path, const(Stroke)[] items, uint width = Sheet.width)
{
    RasterFrame area;
    area.width = width;
    return produce(path,null,items,area);
}
