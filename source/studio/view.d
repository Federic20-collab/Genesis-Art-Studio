// SPDX-License-Identifier: 0BSD
module studio.view;

// All public screen coordinates are client DIPs. At 100% a document pixel
// occupies one physical pixel, even on a scaled display.
struct Point
{
    double x = 0, y = 0;
}

struct Sheet
{
    enum width = 1600;
    enum height = 1000;
    enum middle = Point(width / 2, height / 2);
}

// The page belongs to a document. Parsing a candidate or a recovery file
// must never change the active editor's coordinate system.
struct Page
{
    int width = Sheet.width, height = Sheet.height;

    Point middle() const { return Point(width/2.0,height/2.0); }

    bool valid() const nothrow
    {
        return width >= 1 && height >= 1 && width <= maxPageEdge && height <= maxPageEdge;
    }

    // Format 17 readers know only the original six sizes.
    bool preset() const
    {
        foreach (p; pagePresets) if (p == this) return true;
        return false;
    }
}

// A custom size fixes only one output dimension so reframing keeps proportions.
struct RegionScale
{
    enum Unit { percent, width, height }
    uint value = 100;
    Unit unit;
    bool exact() const nothrow { return unit != Unit.percent; }
    double factor(PageRegion frame) const nothrow
    {
        if (!exact()) return value/100.0;
        return cast(double)value / (unit == Unit.width ? frame.width : frame.height);
    }
}

// Pixel edges in page coordinates. Right and bottom are exclusive.
struct PageRegion
{
    int x, y, width, height;

    bool valid(Page page) const nothrow
    {
        return page.valid() && x >= 0 && y >= 0 && width > 0 && height > 0 &&
               x <= page.width-width && y <= page.height-height;
    }

    // The rectangle must fit the drawing. The output has its own pixel limit.
    // Validate before multiplying so malformed input cannot wrap the size.
    Page pixels(Page source, RegionScale scale) const nothrow
    {
        if (!valid(source) || !scale.value || scale.value > maxPageEdge) return Page(0,0);
        const n = cast(int)scale.value;
        if (scale.exact())
        {
            if (scale.unit != RegionScale.Unit.width && scale.unit != RegionScale.Unit.height) return Page(0,0);
            const byWidth = scale.unit == RegionScale.Unit.width;
            const fixedSide = byWidth ? width : height;
            const other = byWidth ? height : width;
            // Round once to the nearest pixel, taking ties up. Keep thin slivers visible.
            const rounded = (n*other+fixedSide/2)/fixedSide;
            const side = rounded > 0 ? rounded : 1;
            return byWidth ? Page(n,side) : Page(side,n);
        }
        if (n != 50 && n != 100 && n != 200 && n != 400) return Page(0,0);
        return Page((width*n+99)/100,(height*n+99)/100);
    }
}

// Row-major positions keep the chosen point on the old and new pages aligned.
enum ResizeAnchor { topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight }
enum string[9] resizeNames = ["top-left","top","top-right","left","center","right",
                              "bottom-left","bottom","bottom-right"];

Point resizeOffset(Page before, Page after, ResizeAnchor anchor, double scale = 1)
{
    const index = cast(int)anchor;
    return Point((after.width-before.width*scale)*(index%3)*0.5,
                 (after.height-before.height*scale)*(index/3)*0.5);
}

// Both editable resizing and raster export fit the same page rectangle.
// Keep the integer ratio for rounding widths only when editing artwork.
struct PageFit
{
    int numerator = 1, denominator = 1;
    Point offset;
    double scale() const { return cast(double)numerator/denominator; }

    this(Page before, Page after, ResizeAnchor anchor)
    {
        const byWidth = after.width*before.height <= after.height*before.width;
        numerator = byWidth ? after.width : after.height;
        denominator = byWidth ? before.width : before.height;
        offset = resizeOffset(before,after,anchor,scale());
    }
}

// Zero is a valid origin. Keep invalid text distinct from the first pixel.
int pageNumber(const(wchar)[] input) nothrow
{
    if (!input.length) return -1;
    int n;
    foreach (c; input)
    {
        if (c < '0' || c > '9') return -1;
        n = n*10 + c-'0';
        if (n > maxPageEdge) return -1;
    }
    return n;
}

int pageEdge(const(wchar)[] input) nothrow
{
    const n = pageNumber(input);
    return n < 0 ? 0 : n;
}

immutable Page[6] pagePresets = [Page.init, Page(1000,1600), Page(1600,1600), Page(1920,1080),
                    Page(3200,2000), Page(2000,3200)];
enum maxPageEdge = 8192;

enum guideNames = ["front","side","back","three-quarter","crown","shoulders","waist","hips","knees","ground",
                   "eyes","nose","mouth","left-eye","right-eye"];

// A head unit is an artist's measuring stick. Every column shares the same
// vertical scale. Store half units as integers so the final line is exact.
struct FigureGuides
{
    int columns = 3;
    int halves = 15;
    int margin = 6;
    bool subdivisions = true;

    bool valid() const nothrow
    {
        return columns >= 1 && columns <= 4 && halves >= 4 && halves <= 24 &&
               margin >= 0 && margin <= 25;
    }

    static int readHeight(const(wchar)[] s) nothrow
    {
        int half;
        if (s.length >= 3 && (s[$-2] == '.' || s[$-2] == ','))
        {
            if (s[$-1] != '0' && s[$-1] != '5') return 0;
            half = s[$-1] == '5';
            s = s[0..$-2];
        }
        const whole = pageNumber(s);
        const value = whole*2+half;
        return value >= 4 && value <= 24 ? value : 0;
    }

    // Round each shared edge exactly once, with ties toward increasing X.
    // Narrow pages cannot give every view a nonempty integer pixel interval.
    PageRegion columnBounds(Page page, int column) const nothrow
    {
        if (!valid() || !page.valid() || page.width < columns || column < 0 || column >= columns)
            return PageRegion.init;
        const x = (page.width*column+columns/2)/columns;
        const right = (page.width*(column+1)+columns/2)/columns;
        return PageRegion(x,0,right-x,page.height);
    }

    // Editing retains the exact fractional column width. Only PNG frames
    // use rounded pixel edges. Points on a division belong to its right.
    int columnAt(Page page, double x) const
    {
        if (!valid() || !page.valid() || !(x >= 0 && x < page.width)) return -1;
        const i = cast(int)(x*columns/page.width+1e-12);
        return i < columns ? i : columns-1;
    }

    Point corresponding(Page page, Point p, int to) const
    {
        const from = columnAt(page,p.x);
        if (from < 0 || to < 0 || to >= columns || from == to) return p;
        const x = p.x+(to-from)*cast(double)page.width/columns;
        return Point(x < 0 ? 0 : x,p.y);
    }

    double axis(Page page, int column) const
    {
        return page.width*(column+0.5)/columns;
    }

    double level(Page page, int half) const
    {
        return page.height*(margin*halves+(100-2*margin)*half)/(100.0*halves);
    }
}

private bool validLevels(const(int)[] values) nothrow
{
    int prior;
    foreach (p; values)
    {
        if (p <= prior || p >= 100) return false;
        prior = p;
    }
    return true;
}

// The face occupies one head unit, independent of total figure height.
struct FaceGuides
{
    enum count = 3;
    int[count] percent = [50,70,82];
    int spacing = 50; // Percentage of the entire eye line between both centers.

    // Left and right are page directions. Only the front column has a
    // symmetric pair. Other columns still use the common vertical level.
    double eyeX(Page page, ref const FigureGuides g, bool right) const
    {
        const halfGap = radius(page,g,0)*spacing/100;
        return g.axis(page,0)+(right ? halfGap : -halfGap);
    }

    // The edit overlay and optional OBJ guide arms share the same span.
    double radius(Page page, ref const FigureGuides g, int index) const
    {
        static immutable double[count] extent = [0.40,0.19,0.28];
        const head = g.level(page,2)-g.level(page,0);
        const column = cast(double)page.width/g.columns;
        return (head < column ? head : column)*extent[index];
    }

    bool valid() const nothrow { return spacing > 0 && spacing < 100 && validLevels(percent[]); }

    double level(Page page, ref const FigureGuides g, int index) const
    {
        const crown = g.level(page,0);
        return crown+(g.level(page,2)-crown)*percent[index]/100;
    }
}

// Percentages run from the top of the figure to the ground. They can be
// reused on a differently sized page without accumulating pixel rounding.
struct Landmarks
{
    enum count = 4;
    int[count] percent = [18,38,51,75];

    bool valid() const nothrow { return validLevels(percent[]); }

    double level(Page page, ref const FigureGuides g, int index) const
    {
        const top = g.level(page,0);
        return top+(g.level(page,g.halves)-top)*percent[index]/100;
    }

    void place(int index, int requested)
    {
        if (index < 0 || index >= count) return;
        const low = index ? percent[index-1]+1 : 1;
        const high = index == count-1 ? 99 : percent[index+1]-1;
        percent[index] = requested < low ? low : requested > high ? high : requested;
    }
}

struct View
{
    Page page;
    enum minZoom = 0.01;
    enum maxZoom = 32.0;
    enum margin = 36.0;

    double width = 0, height = 0, top = 0;
    double pixelRatio = 1;
    double zoom = 1;
    Point center = Sheet.middle;
    bool fitted = true;

    // Popup positions are signed client pixels. Undo the input scale
    // using nearest rounding, including fractional and negative positions.
    int clientPixel(double logical) const
    {
        const value = logical*pixelRatio;
        return cast(int)(value < 0 ? value-0.5 : value+0.5);
    }

    double scale() const { return zoom / pixelRatio; }
    Point midpoint() const { return Point(width / 2, top + height / 2); }

    Point screen(Point p) const
    {
        const m = midpoint();
        return Point(m.x + (p.x - center.x) * scale(),
                     m.y + (p.y - center.y) * scale());
    }

    Point document(Point p) const
    {
        const m = midpoint();
        return Point(center.x + (p.x - m.x) / scale(),
                     center.y + (p.y - m.y) / scale());
    }

    bool contains(Point p) const
    {
        return p.x >= 0 && p.x < width && p.y >= top && p.y < top + height;
    }

    void resize(double w, double h, double y, double ratio)
    {
        if (w <= 0 || h <= 0 || ratio <= 0) return;
        width = w;
        height = h;
        top = y;
        pixelRatio = ratio;
        if (fitted) fit();
    }

    private static double bounded(double value)
    {
        return value < minZoom ? minZoom : (value > maxZoom ? maxZoom : value);
    }

    void fit()
    {
        const zx = (width - 2 * margin) / page.width;
        const zy = (height - 2 * margin) / page.height;
        zoom = bounded((zx < zy ? zx : zy) * pixelRatio);
        center = page.middle();
        fitted = true;
    }

    void actualSize()
    {
        center = page.middle();
        zoom = 1;
        fitted = false;
    }

    void pan(double dx, double dy)
    {
        if (dx == 0 && dy == 0) return;
        center.x -= dx / scale();
        center.y -= dy / scale();
        fitted = false;
    }

    // Keep the same height and zoom, even if the whole page was fitted.
    int stepColumn(ref const FigureGuides g, bool previous)
    {
        if (!g.valid() || g.columns < 2) return -1;
        const from = g.columnAt(page,center.x);
        const to = from < 0 ? (previous ? g.columns-1 : 0) :
                   (from+g.columns+(previous ? -1 : 1))%g.columns;
        center.x = from < 0 ? g.axis(page,to) : g.corresponding(page,center,to).x;
        fitted = false;
        return to;
    }

    void zoomAt(Point cursor, double requested)
    {
        const next = bounded(requested);
        if (next == zoom) return;
        const old = document(cursor);
        zoom = next;
        const moved = document(cursor);
        center.x += old.x - moved.x;
        center.y += old.y - moved.y;
        fitted = false;
    }

    // One notch is 120 units. Exponentiation by squaring accepts partial
    // wheel deltas without rounding them to whole notches.
    void wheel(Point cursor, int delta)
    {
        double base = 1.0015205010979846; // 1.2 ^^ (1 / 120)
        double factor = 1;
        for (auto n = delta < 0 ? -cast(long)delta : delta; n > 0; n >>= 1)
        {
            if (n & 1) factor *= base;
            base *= base;
        }
        zoomAt(cursor, delta < 0 ? zoom / factor : zoom * factor);
    }

    // The page edges are also targets on sheets with a partial last cell.
    Point gridPoint(Point p) const
    {
        const step = gridSpacing();
        double nearest(double n, double edge)
        {
            if (n <= 0) return 0;
            if (n >= edge) return edge;
            const low = cast(int)(n/step)*step;
            const high = low+step < edge ? low+step : edge;
            return n-low < high-n ? low : high;
        }
        return Point(nearest(p.x,page.width),nearest(p.y,page.height));
    }

    // Zero uses the adaptive display step. Thin only the painted grid
    // when a fixed interval is too small to draw at the current zoom.
    int fixedGrid;

    double visibleGridSpacing() const
    {
        double step = gridSpacing();
        while (step*scale() < 8) step *= 2;
        return step;
    }

    double gridSpacing() const
    {
        if (fixedGrid > 0) return fixedGrid;
        double step = 100;
        while (step * scale() < 24) step *= 2;
        while (step * scale() > 72) step /= 2;
        return step;
    }
}
