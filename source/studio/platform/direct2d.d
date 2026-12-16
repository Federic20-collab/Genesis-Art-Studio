// SPDX-License-Identifier: 0BSD
module studio.platform.direct2d;

import core.sys.windows.basetyps : GUID;
import core.sys.windows.unknwn : IUnknown;
import core.sys.windows.windef : HWND;

private immutable GUID factoryId = GUID(0x06152247, 0x6f50, 0x465a,
    [0x92, 0x45, 0x11, 0x8b, 0xfd, 0x3b, 0x60, 0x07]);

private extern(Windows) int D2D1CreateFactory(uint kind, const(GUID)* id,
    const(void)* options, void** result) nothrow @nogc;

struct Matrix { float xx = 1, xy = 0, yx = 0, yy = 1, dx = 0, dy = 0; }
struct Cubic { XY first, second, end; }
struct XY { float x, y; }
struct Pixels { uint w, h; }
struct BitmapOptions { uint format, alpha; float dpiX = 96, dpiY = 96; }
struct TileOptions { uint extendX, extendY, interpolation; }
static assert(BitmapOptions.sizeof == 16 && TileOptions.sizeof == 12);
struct Box { float left, top, right, bottom; }
struct Rounded { Box rect; float rx, ry; }
struct Oval { XY center; float rx, ry; }
struct Color { float r, g, b, a; }
struct GradientStop { float offset; Color color; }
struct LinearOptions { XY start, end; }
struct RadialOptions { XY center, focusOffset; float rx, ry; }
static assert(GradientStop.sizeof == 20 && LinearOptions.sizeof == 16 && RadialOptions.sizeof == 24);
struct TargetOptions
{
    uint kind, format, alpha;
    float dpiX = 96, dpiY = 96;
    uint usage, minLevel;
}
struct WindowOptions { HWND hwnd; Pixels size; uint present; }
struct LayerOptions
{
    Box bounds;
    IUnknown mask;
    uint antialias;
    Matrix maskTransform;
    float opacity = 1;
    IUnknown opacityBrush;
    uint options;
}
static assert(LayerOptions.sizeof == 72 && LayerOptions.opacity.offsetof == 52);
static assert(TargetOptions.sizeof == 28 && WindowOptions.sizeof == 24);
enum recreateTarget = cast(int)0x8899000c;

// Underscored entries reserve unused COM slots in Windows SDK order.
// They are placeholders only and cannot be called as API declarations.
extern(Windows) interface Factory : IUnknown
{
    void _metrics();
    void _desktopDpi();
    void _rectangle();
    void _rounded();
    void _ellipse();
    void _group();
    void _transformed();
    int createPath(PathGeometry*);
    void _stroke();
    void _state();
    int createBitmapTarget(IUnknown, const(TargetOptions)*, WindowTarget*);
    int createWindowTarget(const(TargetOptions)*, const(WindowOptions)*, WindowTarget*);
}

extern(Windows) interface PathGeometry : IUnknown
{
    void _factory();
    void _bounds();
    void _wideBounds();
    void _strokeContains();
    void _fillContains();
    void _compare();
    void _simplify();
    void _tessellate();
    void _combine();
    void _outline();
    void _area();
    void _length();
    void _pointAtLength();
    void _widen();
    int open(GeometrySink*);
}

extern(Windows) interface GeometrySink : IUnknown
{
    void fillMode(uint);
    void _segmentFlags();
    void beginFigure(XY, uint);
    void _lines();
    void _beziers();
    void endFigure(uint);
    int close();
    void lineTo(XY);
    void cubicTo(const(Cubic)*);
}

extern(Windows) interface BitmapBrush : IUnknown
{
    void _factory();
    void _setOpacity();
    void transform(const(Matrix)*);
}

extern(Windows) interface SolidBrush : IUnknown
{
    void _factory();
    void _setOpacity();
    void _setTransform();
    void _getOpacity();
    void _getTransform();
    void setColor(const(Color)*);
}

extern(Windows) interface WindowTarget : IUnknown
{
    void _factory();
    int createBitmap(Pixels, const(void)*, uint, const(BitmapOptions)*, IUnknown*);
    int createFromWic(IUnknown,const(void)*,IUnknown*);
    void _sharedBitmap();
    int createBitmapBrush(IUnknown, const(TileOptions)*, const(void)*, BitmapBrush*);
    int createSolidBrush(const(Color)*, const(void)*, SolidBrush*);
    int gradientStops(const(GradientStop)*, uint, uint, uint, IUnknown*);
    int linearBrush(const(LinearOptions)*, const(void)*, IUnknown, IUnknown*);
    int radialBrush(const(RadialOptions)*, const(void)*, IUnknown, IUnknown*);
    void _compatible();
    int createLayer(const(XY)* size, IUnknown* layer);
    void _mesh();
    void line(XY, XY, SolidBrush, float, void*);
    void rectangle(const(Box)*, SolidBrush, float, void*);
    void fill(const(Box)*, IUnknown);
    void rounded(const(Rounded)*, SolidBrush, float, void*);
    void fillRounded(const(Rounded)*, SolidBrush);
    void ellipse(const(Oval)*, SolidBrush, float, void*);
    void fillEllipse(const(Oval)*, SolidBrush);
    void drawGeometry(PathGeometry, SolidBrush, float, void*);
    void fillGeometry(PathGeometry, IUnknown, void*);
    void _fillMesh();
    void _mask();
    void drawBitmap(IUnknown,const(Box)*,float,uint,const(Box)*);
    void drawText(const(wchar)*, uint, IUnknown, const(Box)*, SolidBrush, uint, uint);
    void _layout();
    void _glyphs();
    void transform(const(Matrix)*);
    void _getTransform();
    void antialias(uint);
    void _getAA();
    void _setTextAA();
    void _getTextAA();
    void _setTextParams();
    void _getTextParams();
    void _setTags();
    void _getTags();
    void pushLayer(const(LayerOptions)* options, IUnknown layer);
    void popLayer();
    void _flush();
    void _saveState();
    void _restoreState();
    void pushClip(const(Box)*, uint);
    void popClip();
    void clear(const(Color)*);
    void begin();
    int end(ulong*, ulong*);
    void _pixelFormat();
    void setDpi(float, float);
    void _getDpi();
    void _size();
    void _pixels();
    void _maxSize();
    void _supported();
    void _windowState();
    int resize(const(Pixels)*);
}

Factory createFactory()
{
    void* raw;
    if (D2D1CreateFactory(0, &factoryId, null, &raw) < 0) return null;
    return cast(Factory) raw;
}

bool factoryAvailable()
{
    auto factory = createFactory();
    if (factory is null) return false;
    factory.Release();
    return true;
}

void release(T)(ref T resource)
{
    if (resource !is null) resource.Release();
    resource = null;
}
