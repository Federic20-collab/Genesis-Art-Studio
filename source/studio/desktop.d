// SPDX-License-Identifier: 0BSD
module studio.desktop;

import core.sys.windows.unknwn : IUnknown;
import studio.platform.direct2d;
import studio.platform.directwrite : TextFormat;
import studio.platform.files : Block, FilePath, readProject;
import studio.platform.png : renderPixels, writePixels, readPixels;
import studio.document : Document, parse;
import studio.view : Point;
import studio.raster;
import studio.paintfile;
import studio.ground : groundNames,overview;
import studio.atlas : Shape,Camera,Hit,Frame,faceNames;
import core.math : sqrt;

enum DeskAction
{
    none, file, newPage, open, save, png, vector, figure, paint, material,
    underlay, loadPng, undo, redo, smaller, larger, less, more, pen, erase, move,
    sampler, selection, clearSelection, fit, zoomOut, zoomIn, full, color, pick,
    assistant, stop, accept, decline, compare, screenMode, navigator,
    settings, tweak, tooth, sampleAll, loadPreset, savePreset, resetPreset, shelf, tilt,
    tip, plane, visible, lock, palette, strength, popup, swap, controls, value,
    saveTask, resumeTask, findControl, keyCursor, dockSize, saveLayout, loadLayout, resetLayout, layoutMenu,
    layers, pane, pageGroup, effect, mixMode, adjust, editMask, changeLayer,
    resizeSelection, feather, patch, shift, distance, browse, recall, revise,
    surfacePane, surfaceOption, linkMap, linkValue, inspectMap, nextLight, reviewMap,
    saveGround,checkGround,geometry,cameraStep,faceStep,faceOnly,cutout
}
static assert(DeskAction.max < 101);
private enum panel = 0x26282E, band = 0x1F2126, well = 0x17181C, coal = 0x111215;
private enum light = 0xF2F3F6, muted = 0xBEC1CA, accent = 0xFFA269, teal = 0x80DFCD;
enum wstring[10] tips = ["Studio ink"w,"Soft round"w,"Dry grain"w,"Fine liner"w,"Flat bristle"w,
    "Airbrush"w,"Smudge"w,"Wet paint"w,"Split nib"w,"Pencil"w];
private enum uint[24] swatches = [
    0xfff4e3,0xfbddb6,0xeeb186,0xa65a45,0x70403d,0x452a32,
    0xffcf71,0xff8844,0xe64446,0xb6305d,0x713567,0x302340,
    0x99e2be,0x50c6b6,0x248da2,0x24649b,0x263e60,0x151d2b,
    0xffffff,0xcacdd0,0x8e9298,0x494c55,0x23252d,0x080910
];
private enum wstring[6] fields = ["Base color"w,"Height"w,"Roughness"w,"Metallic"w,"Occlusion"w,"Light preview"w];
private enum uint[6] targets = [0,Plane.height,Plane.roughness,Plane.metallic,Plane.occlusion,uint.max];
enum wstring[8] dataNames=["Height"w,"Roughness"w,"Metallic"w,"Occlusion"w,
    "Opacity"w,"Emission"w,"Normal X"w,"Normal Y"w];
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

// Standalone checkpoints contain a validated context header and a
// complete GSPAINT1 journal. The digest detects corruption, not identity.
// No grant, system path or previous client ID is serialized.
private bool taskCharacter(uint c)
{
    return c>='a' && c<='z' || c>='A' && c<='Z' ||
           c>='0' && c<='9' || c==' ' || c=='-' || c=='_';
}

struct TaskCard
{
    uint magic=0x31545347, versionNumber=1;
    uint titleLength;
    char[64] title=0;
    ubyte[16] id;
    uint revision,plane,hidden,locked,flags;
    uint mapping,angle,light,face;
    Area selection;
    Recipe preset;
    uint checksum;
    bool named() const { return titleLength>0 && titleLength<=title.length; }
    bool nameFrom(const(wchar)* path)
    {
        if (!path) return false;
        size_t start,n;
        while (n<FilePath.length && path[n])
        {
            if (path[n]=='\\' || path[n]=='/') start=n+1;
            ++n;
        }
        enum extension=".gastask"w;
        if (n>=FilePath.length || n-start<=extension.length ||
            n-start>title.length+extension.length) return false;
        n-=extension.length;
        foreach(i,c;extension)
        {
            const v=path[n+i];
            if (v!=c && !(c>='a' && v==c-32)) return false;
        }
        foreach(c;path[start..n])
        {
            if (!taskCharacter(c)) return false;
            title[titleLength++]=cast(char)c;
        }
        return title[0]!=' ' && title[titleLength-1]!=' ';
    }
    uint digest(const(char)[] journal) const
    {
        uint result=2166136261;
        auto raw=cast(const(ubyte)*)&this;
        foreach(c;raw[0..TaskCard.checksum.offsetof]) result=(result^c)*16777619u;
        foreach(c;journal) result=(result^cast(ubyte)c)*16777619u;
        return result;
    }
    bool valid() const
    {
        if (magic!=0x31545347 || versionNumber!=1 || !named() || flags>15 ||
            mapping>Shape.sphere || angle>=8 || light>=8 || face>=6 || plane>=planeCount ||
            (flags&1 && mapping!=Shape.block && mapping!=Shape.islands) ||
            preset.plane || preset.erase || preset.dynamics.visible || !preset.valid(1,1,false))
            return false;
        foreach(c;title[0..titleLength]) if (!taskCharacter(c)) return false;
        return title[0]!=' ' && title[titleLength-1]!=' ';
    }
}

struct Book
{
    PaintFile file;
    TaskCard task;
    FilePath path = 0;
    Block backdrop;
    uint hidden, layer;
    bool lit, draft;
    bool normals,land;
    uint repeatView, lighting=1;
    uint sharedLinks,review;
    Shape shape;
    Camera camera;
    uint angle,face;
    bool solo,cutout;
    bool projecting() const { return shape==Shape.block; }
    bool model() const { return shape>=Shape.block; }
    bool inspecting() const { return lit || normals || land || repeatView!=0 || model; }
    bool shareable() const
    {
        return !lit && !normals && !land && !repeatView && (!model || layer<groundBase);
    }
    Area paintArea() const
    {
        if (solo && (projecting || shape==Shape.islands))
        {
            const cell=camera.sides[face].cell;
            return Area(cell.left,cell.top,cell.right,cell.bottom);
        }
        return selection.valid(w,h)?selection:file.image.page;
    }
    bool projectView(Shape kind,uint rotation)
    {
        if (kind>Shape.sphere || rotation>7) return false;
        if (kind!=Shape.flat && (selection.valid(w,h) || !camera.setup(w,h,rotation))) return false;
        if (kind==Shape.flat || kind==Shape.sphere) solo=false;
        angle=rotation; shape=kind; repeatView=0;
        lit=land=normals=false;
        return true;
    }
    Area selection;
    Point pan;
    double zoom = 1;

    void close()
    {
        file.close(); backdrop.free(); task=TaskCard.init;
        path[0] = 0;
        hidden = layer = 0;
        lit = draft = false;
        normals=land=false; repeatView=0; lighting=1;
        sharedLinks=review=0;
        angle=face=0;shape=Shape.flat;solo=cutout=false;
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
        if (!file.source.bytes.length || file.imported) return true;
        return parse(file.source.bytes,vectorSource) && vectorSource.layers.page.width == w &&
            vectorSource.layers.page.height == h &&
            renderPixels(backdrop,vectorSource.content(),false,vectorSource.layers.page);
    }
    Hit hit(double x,double y) const
    {
        return shape==Shape.sphere?camera.sphere(x,y):camera.block(x,y);
    }
    Pixel modelPixel(double x,double y,bool original,bool paper) const
    {
        auto point=hit(x,y);
        auto r=&file.image;
        const bg=Pixel(1090,1325,1840,65535);
        if (!point.shown) return paper?bg:Pixel.init;
        const i=point.x,j=point.y;
        Pixel p;
        if (paper && review)
        {
            const q=r.scalar(colorCount+review-1,i,j,original);
            p=r.transfer.ink((q/257u)*0x10101u);
        }
        else p=color(i,j,false,original,&point.local);
        if (cutout)
        {
            p=attenuate(p,r.scalar(Plane.opacity,i,j,original));
            if (paper) p=over(p,bg);
        }
        if (paper && projecting && solo && point.face!=face)
            p=over(attenuate(p,16384),bg);
        return p;
    }
    uint display(int x, int y, bool paper, bool original = false) const
    {
        if (!file.opened) return 0xffffffff;
        auto r = &file.image;
        if (model) return r.transfer.display(modelPixel(x+.5,y+.5,original,paper));
        if (normals) return r.normal(x,y,original).encoded((r.surface.flags&SurfaceFlag.flipGreen)!=0);
        const channel=paper && review?colorCount+review-1:layer;
        if (!lit && !land && channel>=colorCount && !isMask(channel))
        {
            const v = r.scalar(channel,x,y,original)/257u;
            return 0xff000000u | v*0x010101u;
        }
        return r.transfer.display(color(x,y,paper,original));
    }

    private Pixel color(int x,int y,bool paper,bool original,const(Frame)* basis=null) const
    {
        auto r = &file.image;
        auto p = land ? overview(*r,x,y,original) : r.composite(x,y,hidden,original);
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
        if (lit || basis)
        {
            const tangent=r.normal(x,y,original);
            const n=basis?basis.transform(tangent):tangent,sun=lightAt(lighting);
            const diff = limit(n.dot(sun),0,1);
            const rough = r.scalar(Plane.roughness,x,y,original)/65535.0;
            const metal = r.scalar(Plane.metallic,x,y,original)/65535.0;
            const ao = r.scalar(Plane.occlusion,x,y,original)/65535.0;
            const factor = (.25+diff*.95)*(1-.68*ao);
            const half=Direction(sun.x,sun.y,sun.z+1).normalized;
            auto spec=limit(n.dot(half),0,1);
            spec*=spec; spec*=spec; spec*=spec;
            const reflection=(1-rough)*(.06+.45*metal)*spec+
                              r.scalar(Plane.emission,x,y,original)/65535.0;
            p = over(p,Pixel(17170,18642,20617,65535));
            p.r = cast(ushort)limit(p.r*factor+reflection*65535,0,65535);
            p.g = cast(ushort)limit(p.g*factor+reflection*65535,0,65535);
            p.b = cast(ushort)limit(p.b*factor+reflection*65535,0,65535);
        }
        else if (paper) p = over(p,Pixel(65535,65535,65535,65535));
        return p;
    }

    // Sample a regular grid in linear light for the zoomed-out canvas.
    // The sample count is bounded even on very large pages.
    Point unroll(Point p) const
    {
        if (repeatView==1) return Point(3*p.x-w,3*p.y-h);
        if (repeatView==2) return Point(p.x+w/2,p.y+h/2);
        return p;
    }
    int u(double x) const { return repeatView?periodic(cast(int)x-(x<cast(int)x),w):intLimit(cast(int)x,0,w-1); }
    int v(double y) const { return repeatView?periodic(cast(int)y-(y<cast(int)y),h):intLimit(cast(int)y,0,h-1); }
    uint filtered(double left,double top,double sx,double sy,bool original=false) const
    {
        if (repeatView)
        {
            const p=unroll(Point(left,top)); left=p.x; top=p.y;
            if (repeatView==1) {sx*=3;sy*=3;}
        }
        const n = sx>2.65 && !lit && !normals && !land && !model ? 3 : sx>1.10 ? 2 : 1;
        if (n==1 || !file.opened)
            return display(u(left+sx*.5),v(top+sy*.5),true,original);
        uint red,green,blue;
        Direction total=Direction(0,0,0);
        const channel=review?colorCount+review-1:layer;
        const data=!lit && !land && channel>=colorCount && !isMask(channel);
        const div = n*n;
        foreach (j;0..n)
        {
            const y = v(top+sy*(j+.5)/n);
            foreach (i;0..n)
            {
                const x = u(left+sx*(i+.5)/n);
                if (model)
                {
                    const q=modelPixel(left+sx*(i+.5)/n,top+sy*(j+.5)/n,original,true);
                    red+=q.r;green+=q.g;blue+=q.b;
                }
                else if (normals)
                {
                    const q=file.image.normal(x,y,original);
                    total.x+=q.x; total.y+=q.y; total.z+=q.z;
                }
                else if (data) red += file.image.scalar(channel,x,y,original);
                else
                {
                    const p = color(x,y,true,original);
                    red+=p.r; green+=p.g; blue+=p.b;
                }
            }
        }
        if (normals) return total.normalized.encoded((file.image.surface.flags&SurfaceFlag.flipGreen)!=0);
        if (data && !model) return 0xff000000u | ((red/div)/257u)*0x10101u;
        auto lut = file.image.transfer.srgb.ptr;
        return 0xff000000u | (lut[(red+div/2)/div]<<16) |
               (lut[(green+div/2)/div]<<8) | lut[(blue+div/2)/div];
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
    bool terrainBusy;
    @disable this(this);
    private Book[3] books;
    private uint[2] active = [0,1];
    private uint spare = 2;
    bool maps, full, swap, collapsed, screen;
    bool settings, extraTips, sampleAll, autoTilt;
    uint pane, feather, moveBy=8;
    StrokeRef chosen;
    private uint choiceRevision;
    private Patch proposedArea;
    // Lock nib orientation on pen down. A mouse, a vertical pen or a
    // tablet without tilt keeps the angle selected by the artist.
    uint penAngle(int x,int y,bool available) const
    {
        if (!autoTilt || !available || x< -90 || x>90 || y< -90 || y>90 || x*x+y*y<9)
            return brush.dynamics.angle;
        enum int[8] dx=[1000,924,707,383,0,-383,-707,-924];
        enum int[8] dy=[0,383,707,924,1000,924,707,383];
        int high;
        uint nearest;
        foreach (i;0u..8u)
        {
            const dot=x*dx[i]+y*dy[i];
            const v=dot<0?-dot:dot;
            if (v>high) { high=v; nearest=i; }
        }
        return nearest;
    }
    bool sharing, proposed, compareOriginal;
    const(wchar)[] access;
    void repaint() { invalid = true; }
    void repaint(Area change)
    {
        if (dirty.valid(book.w,book.h)) invalid = true;
        dirty = change;
    }
    Recipe brush;
    private struct Preset
    {
        uint signature=0x31524247, format=1;
        Recipe settings;
        uint checksum;
        uint digest() const
        {
            uint hash=2166136261;
            auto data=cast(const(ubyte)*)&this;
            foreach (i;0..Preset.checksum.offsetof) hash=(hash^data[i])*16777619u;
            return hash;
        }
    }
    bool preset(const(wchar)* path,bool save)
    {
        import studio.platform.files : writeFile;
        Preset p;
        if (save)
        {
            p.settings=brush;
            p.settings.clip=Area(0,0,1,1);
            p.settings.plane=0;
            p.settings.dynamics.visible=0;
            if (!p.settings.valid(1,1,false)) return false;
            p.checksum=p.digest();
            return writeFile(path,(cast(ubyte*)&p)[0..Preset.sizeof],false);
        }
        Block data;
        scope(exit) data.free();
        if (!readProject(path,data) || data.bytes.length!=Preset.sizeof) return false;
        (cast(ubyte*)&p)[0..Preset.sizeof]=(cast(const(ubyte)*)data.bytes.ptr)[0..Preset.sizeof];
        if (p.signature!=0x31524247 || p.format!=1 || !p.settings.valid(1,1,false) ||
            p.settings.dynamics.visible || p.settings.erase || p.checksum!=p.digest()) return false;
        brush=p.settings; brush.clip=Area.init;
        extraTips=brush.tip>=Tip.air; tool=DeskAction.pen; sampleAll=autoTilt=false;
        return true;
    }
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
    private uint[120*95] thumbnail;
    private int thumbWidth, thumbHeight;
    private Box overview;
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
    bool checkpoint(const(wchar)* path)
    {
        import studio.platform.files : writeFile;
        import core.sys.windows.objbase : CoCreateGuid;
        import core.sys.windows.basetyps : GUID;
        auto b=book;
        if (sharing || drag!=DeskAction.none || !b.file.opened || b.file.image.active ||
            b.file.interrupted || !b.shareable || b.file.preview) return false;
        TaskCard card;
        GUID guid;
        if (!card.nameFrom(path) || CoCreateGuid(&guid)<0) return false;
        card.id[]=(cast(ubyte*)&guid)[0..16];
        card.revision=b.file.image.revision;
        card.plane=b.layer;card.hidden=b.hidden;card.locked=b.file.image.locked;
        card.selection=b.selection;
        card.flags=(b.solo?1u:0)|(b.cutout?2u:0)|(sampleAll?4u:0)|(autoTilt?8u:0);
        card.mapping=b.shape;card.angle=b.angle;card.light=b.lighting;card.face=b.face;
        card.preset=brush;
        card.preset.clip=Area(0,0,1,1);card.preset.plane=0;card.preset.dynamics.visible=0;
        Block data;scope(exit) data.free();
        if (!card.valid() || !b.file.snapshot(data,TaskCard.sizeof)) return false;
        card.checksum=card.digest(data.bytes[TaskCard.sizeof..$]);
        data.bytes[0..TaskCard.sizeof]=(cast(const(char)*)&card)[0..TaskCard.sizeof];
        if (!writeFile(path,data.bytes,false)) return false;
        b.task=card;
        return true;
    }

    bool resumeTask(const(wchar)* source,const(wchar)* work)
    {
        import studio.platform.files : writeFile;
        if (!source || !work || sharing || drag!=DeskAction.none || book.file.preview ||
            book.file.image.active) return false;
        Block data;scope(exit) data.free();
        if (!readProject(source,data,maxJournal+TaskCard.sizeof) ||
            data.bytes.length<TaskCard.sizeof+40) return false;
        auto card=cast(TaskCard*)data.bytes.ptr;
        auto journal=data.bytes[TaskCard.sizeof..$];
        if (!card.valid() || card.checksum!=card.digest(journal) ||
            journal[0..8]!="GSPAINT1" || !writeFile(work,journal,false)) return false;
        auto b=&books[spare];
        bool installed;
        scope(exit) if (!installed) b.close();
        if (!b.remember(work) || b.file.open(work)!=Status.ok || b.file.interrupted ||
            b.file.durable!=journal.length || b.file.image.revision!=card.revision ||
            !validPlane(card.plane,b.file.image.material) ||
            (card.mapping && (!b.file.image.material || card.plane>=groundBase)) ||
            (card.selection!=Area.init && !card.selection.valid(b.w,b.h)) || !b.background())
            return false;
        b.layer=card.plane; b.hidden=card.hidden; b.file.image.locked=card.locked;
        b.selection=card.selection;
        if (!b.projectView(cast(Shape)card.mapping,card.angle)) return false;
        b.face=card.face;b.solo=(card.flags&1)!=0;b.cutout=(card.flags&2)!=0;
        b.lighting=card.light;b.task=*card;
        brush=card.preset;brush.clip=Area.init;
        sampleAll=(card.flags&4)!=0;autoTilt=(card.flags&8)!=0;
        extraTips=brush.tip>=Tip.air;
        clearKeys();pane=0;settings=false;
        installed=install(b.file.image.material);
        return installed;
    }

    bool fromPng(const(wchar)* input,const(wchar)* destination)
    {
        if (drag!=DeskAction.none || book.file.image.active || sharing) return false;
        Block data;
        scope(exit) data.free();
        uint w,h;
        auto b=&books[spare];
        if (!readPixels(input,data,w,h) || !b.remember(destination) ||
            b.file.create(destination,w,h,false,data.bytes,128,true)!=Status.ok)
        { b.close(); return false; }
        return install(false);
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
        if (!maps && pane>3) pane=0;
        const old = active[maps?1:0];
        active[maps?1:0] = spare; spare = old;
        books[spare].close();
        chosen=StrokeRef.init; compareOriginal=false;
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
    private float rightSize() const { return width < 800 ? 166 : 210+40*dockWidth; }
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
    void navigate(Point p)
    {
        if (drag != DeskAction.none || !inside(overview,p)) return;
        auto b = book;
        b.pan = Point((.5-(p.x-overview.left)/(overview.right-overview.left))*b.w*scale,
                      (.5-(p.y-overview.top)/(overview.bottom-overview.top))*b.h*scale);
        layout();
    }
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
    // Save presentation only. The profile has no path, document, active
    // target, protection, pending operation or assistant permission.
    uint dockWidth;
    bool profile(const(wchar)* path,bool save)
    {
        import studio.platform.files : writeFile;
        if (sharing || drag!=DeskAction.none || book.file.preview) return false;
        uint[3] record=[0x31445347u,0,0];
        if (save)
        {
            if (dockWidth>2) return false;
            record[1]=(dockWidth<<2)|(swap?1u:0)|(collapsed?2u:0);
            record[2]=~record[1];
            return writeFile(path,(cast(const(ubyte)*)record.ptr)[0..record.sizeof]);
        }
        Block bytes;
        if (!readProject(path,bytes)) return false;
        scope(exit) bytes.free();
        if (bytes.bytes.length!=record.sizeof) return false;
        const data=cast(const(uint)*)bytes.bytes.ptr;
        if (data[0]!=record[0] || data[1]>=12 || data[2]!=~data[1]) return false;
        swap=(data[1]&1)!=0; collapsed=(data[1]&2)!=0; dockWidth=data[1]>>2;
        full=settings=false;pane=0;
        if (width>0 && height>0) layout();
        return true;
    }

    private Label[128] controlNames;
    private Label filter;
    bool finding, aiming;
    private DeskHit focus;
    private size_t focusIndex;
    Point cursor;
    void clearKeys()
    {
        finding=aiming=false;
        filter.used=0;
        focus=DeskHit.init;
    }
    private void describe(size_t index,DeskAction op,uint arg,const(wchar)[] caption)
    {
        auto n=&controlNames[index]; n.used=0;
        alias A=DeskAction;
        static immutable wstring[8] tuning=["Flow"w,"Edge"w,"Spacing"w,"Pickup"w,"Scatter"w,"Smooth"w,"Angle"w,"Seed"w];
        static immutable wstring[4] grade=["Opacity"w,"Light"w,"Contrast"w,"Chroma"w];
        static immutable wstring[4] shifts=["Move left"w,"Move right"w,"Move up"w,"Move down"w];
        switch (op)
        {
            case A.smaller: n.add("Smaller brush"w);return;
            case A.larger: n.add("Larger brush"w);return;
            case A.less: n.add("Decrease opacity"w);return;
            case A.more: n.add("Increase opacity"w);return;
            case A.zoomOut: n.add("Zoom out"w);return;
            case A.zoomIn: n.add("Zoom in"w);return;
            case A.tip: n.add(tips[arg]);return;
            case A.popup: n.add("Brush menu"w);return;
            case A.tooth: n.add("Nib tooth "w);n.number(arg+1);return;
            case A.navigator: n.add("Navigator"w);return;
            case A.palette:
                n.add("Color #"w);
                foreach_reverse(i;0..6)
                {
                    wchar[1] digit;
                    digit[0]="0123456789ABCDEF"w[(swatches[arg]>>(4*i))&15];
                    n.add(digit[]);
                }
                return;
            case A.strength: n.add(caption);n.add(" Value "w);n.number(arg);return;
            case A.lock: case A.visible:
                n.add(op==A.lock?(caption=="Free"w?"Unlock "w:"Lock "w):
                    (caption=="On"w?"Hide "w:"Show "w));
                if (maps && !arg) n.add("base color"w);
                else if (arg<colorCount) { n.add("layer "w);n.number(arg+1); }
                else if (arg<maskBase) n.add(dataNames[arg-colorCount]);
                else if (arg>=groundBase && arg-groundBase<groundNames.length) n.add(groundNames[arg-groundBase]);
                else n.add(caption);
                return;
            case A.shift: n.add(shifts[arg]);return;
            case A.nextLight: n.add(arg?"Next light"w:"Previous light"w);return;
            case A.cameraStep: n.add(arg?"Next view"w:"Previous view"w);return;
            case A.faceStep: n.add(arg?"Next face"w:"Previous face"w);return;
            case A.pageGroup: n.add(arg?"Next layers"w:"Previous layers"w);return;
            case A.changeLayer: n.add(arg?"Next layer"w:"Previous layer"w);return;
            case A.feather: n.add("Feather"w);break;
            case A.tweak: n.add(tuning[arg/2]);break;
            case A.adjust: n.add(grade[arg/2]);break;
            case A.linkValue: n.add(dataNames[arg/2]);break;
            case A.surfaceOption:
                if (arg<2 || arg>5) { n.add(caption);return; }
                n.add(arg<4?"Physical width"w:"Relief"w);break;
            default: n.add(caption);return;
        }
        n.add(arg%2?" increase"w:" decrease"w);
    }
    private static wchar lower(wchar c) { return c>='A' && c<='Z'?cast(wchar)(c+32):c; }
    private bool matches(size_t i,bool prefixOnly=false)
    {
        const op=hits[i].action;
        if (op==DeskAction.navigator) return false;
        if (book.file.preview && op!=DeskAction.accept && op!=DeskAction.decline &&
            op!=DeskAction.compare) return false;
        if (sharing && op!=DeskAction.stop && op!=DeskAction.compare && op!=DeskAction.accept &&
            op!=DeskAction.decline && op!=DeskAction.reviewMap && op!=DeskAction.fit &&
            op!=DeskAction.zoomIn && op!=DeskAction.zoomOut) return false;
        auto s=controlNames[i].value;
        if (!s.length) return false;
        foreach(start;0..s.length)
        {
            if (prefixOnly && start) return false;
            if (start+filter.used>s.length) return false;
            size_t k;
            while(k<filter.used && lower(s[start+k])==filter.data[k]) ++k;
            if (k==filter.used) return true;
        }
        return false;
    }
    void seekControl(int direction=0)
    {
        if (drag!=DeskAction.none) return;
        if (!finding) { clearKeys();finding=true; }
        size_t pos=direction && focus.action!=DeskAction.none ? focusIndex :
            (direction<0 || !hitCount?0:hitCount-1);
        focus=DeskHit.init;
        // Prefer a control beginning with the query. "Layer 2" must
        // select that layer before actions like "Hide layer 2".
        foreach(pass;0..(direction || !filter.used?1:2))
        foreach(k;0..hitCount)
        {
            pos=direction<0?(pos+hitCount-1)%hitCount:(pos+1)%hitCount;
            if (!matches(pos,!direction && !pass)) continue;
            focus=hits[pos]; focusIndex=pos;return;
        }
    }
    void typeControl(wchar c)
    {
        if (!finding) return;
        if (c==8) { if (filter.used) --filter.used; }
        else if (c>=32 && c<127 && filter.used<22)
            filter.data[filter.used++]=lower(c);
        else return;
        seekControl();
    }
    DeskHit selectedControl()
    {
        if (!finding || focus.action==DeskAction.none || focusIndex>=hitCount ||
            hits[focusIndex].action!=focus.action || hits[focusIndex].arg!=focus.arg ||
            !matches(focusIndex)) return DeskHit.init;
        return hits[focusIndex];
    }
    bool named(size_t i) const { return i<hitCount && controlNames[i].used!=0; }
    private void constrainCursor()
    {
        const l=page.left>canvas.left?page.left:canvas.left;
        const t=page.top>canvas.top?page.top:canvas.top;
        const r=page.right<canvas.right?page.right:canvas.right;
        const b=page.bottom<canvas.bottom?page.bottom:canvas.bottom;
        if (r<=l || b<=t) { aiming=false;return; }
        cursor.x=limit(cursor.x,l,r-.0001);cursor.y=limit(cursor.y,t,b-.0001);
    }
    void startCursor()
    {
        if (sharing || book.file.preview || drag!=DeskAction.none) return;
        clearKeys(); aiming=true;
        cursor=Point((canvas.left+canvas.right)*.5,(canvas.top+canvas.bottom)*.5);
        constrainCursor();
    }
    void stepCursor(int dx,int dy,uint time)
    {
        if (!aiming || sharing || book.file.preview) return;
        const step=drag==DeskAction.move?1.0:scale;
        cursor.x+=dx*step;cursor.y+=dy*step;
        constrainCursor();
        if (drag!=DeskAction.none) move(cursor,time);
    }

    DeskHit find(Point p) const
    {
        foreach_reverse (ref hit; hits[0..hitCount]) if (inside(hit.area,p)) return hit;
        return DeskHit.init;
    }
    void resolveArea(DeskAction op)
    {
        auto b=book;
        if (!b.file.preview) return;
        if (op==DeskAction.compare) { compareOriginal=!compareOriginal; invalid=true; return; }
        if (op==DeskAction.accept && !compareOriginal)
        {
            const code=b.file.commit();
            if (code==Status.ok && proposedArea.transform) b.selection=proposedArea.destination;
            result(code);
        }
        else if (op==DeskAction.decline) { b.file.cancel(); report="Preview discarded"w; }
        else { report="Apply or discard this preview first."w; return; }
        compareOriginal=false; invalid=true;
    }

    bool revisionReady() { return chosen.id && chosen.brush.plane==book.layer &&
        choiceRevision==book.file.image.revision && !book.file.image.active; }

    bool revise(const(wchar)* path)
    {
        auto b=book;
        if (!revisionReady) { report="Select the recorded stroke again."w; return false; }
        const code=b.file.revise(path,choiceRevision,b.layer,chosen.id,brush);
        if (code!=Status.ok)
        {
            report=code==Status.empty?"Change the color, size or opacity first."w :
                code==Status.locked?"Unlock the layers before replay."w :
                "Could not replay the edit or create a new copy. Your original stays open."w;
            return false;
        }
        const layer=b.layer,hidden=b.hidden,selection=b.selection,zoom=b.zoom,pan=b.pan;
        if (!open(path)) return false;
        book.layer=layer; book.hidden=hidden; book.selection=selection;
        book.zoom=zoom; book.pan=pan; layout();
        report="Replayed the later edits in a new copy. Original kept."w;
        return true;
    }

    private void finishing(DeskAction op,uint arg)
    {
        auto b=book;
        auto r=&b.file.image;
        const at=owner(b.layer);
        const area=b.selection.valid(b.w,b.h)?b.selection:r.page;
        if (op==DeskAction.layers || op==DeskAction.pane)
        {
            pane=op==DeskAction.layers?(pane?0:1):(arg<=3?arg:0);
            settings=false;
            if (full) { full=false; layout(); }
            return;
        }
        if (op==DeskAction.pageGroup || op==DeskAction.changeLayer)
        {
            if (at>=colorCount || maps) return;
            const step=op==DeskAction.pageGroup?4u:1u;
            b.layer=(at+(arg?step:16-step))%16; invalid=true;
            chosen=StrokeRef.init;
            return;
        }
        if (op==DeskAction.feather) { feather=intLimit(cast(int)feather+(arg?2:-2),0,512); return; }
        if (op==DeskAction.distance) { moveBy=moveBy>=128?1:moveBy*2; return; }
        if (op==DeskAction.resizeSelection)
        {
            if (!b.selection.valid(b.w,b.h)) { report="Draw a rectangle first."w; return; }
            int step=cast(int)moveBy*(arg?1:-1);
            auto a=Area(intLimit(area.left-step,0,b.w),intLimit(area.top-step,0,b.h),
                        intLimit(area.right+step,0,b.w),intLimit(area.bottom+step,0,b.h));
            if (a.valid(b.w,b.h)) b.selection=a;
            else report="Use a smaller step."w;
            return;
        }
        if (!b.file.opened) { report="Start a painting first."w; return; }
        if (op==DeskAction.browse)
        {
            StrokeRef picked;
            const pivot=arg<2 && revisionReady ? chosen.id:0;
            const code=b.file.findStroke(b.layer,pivot,(arg&1)!=0,picked);
            if (code==Status.ok) { chosen=picked; choiceRevision=r.revision; }
            else report=code==Status.empty ? "No more brush strokes on this layer."w : "Unable to read recorded marks."w;
            return;
        }
        if (op==DeskAction.recall)
        {
            if (!revisionReady) return;
            brush=chosen.brush; brush.plane=0; brush.clip=Area.init;
            brush.dynamics.visible=0; extraTips=brush.tip>=Tip.air;
            return;
        }
        if (op==DeskAction.patch || op==DeskAction.shift)
        {
            if ((b.hidden&layerBit(b.layer)) || b.inspecting) { report="Show the layer and return to the single, unlit view."w; return; }
            if (b.solo && b.shape==Shape.islands) {report="Turn off face isolation before area edits."w;return;}
            Patch q;
            q.area=area; q.plane=b.layer;
            q.op=op==DeskAction.shift?RegionOp.move:cast(RegionOp)arg;
            q.rgb=brush.rgb; q.value=brush.value;
            if (q.transform)
            {
                if (!b.selection.valid(b.w,b.h)) {report="Draw a rectangle to transform."w; return;}
                const step=cast(int)moveBy;
                if (op==DeskAction.shift)
                {
                    q.dx=arg==0?-step:arg==1?step:0;
                    q.dy=arg==2?-step:arg==3?step:0;
                }
                if (!q.destination.valid(b.w,b.h)) {report="The patch would cross the page edge."w;return;}
            }
            else
            {
                q.feather=feather;
                if (q.op==RegionOp.fill) q.opacity=cast(uint)(brush.opacity*65535+.5);
            }
            const status=b.file.stage(r.revision,q);
            if (status==Status.ok) { proposedArea=q; compareOriginal=false; invalid=true; }
            result(status);
            return;
        }
        if (at>=colorCount) { report="Choose a color layer first."w; return; }
        auto f=r.style(at);
        if (op==DeskAction.editMask)
        {
            if (b.layer>=maskBase) { b.layer=at; invalid=true; return; }
            if (!f.has(Effect.mask))
            {
                f.flags|=Effect.mask;
                const status=b.file.finish(r.revision,at,f);
                if (status!=Status.ok) {result(status);return;}
            }
            b.layer=maskBase+at; tool=DeskAction.pen; b.lit=b.normals=b.land=false; invalid=true;
            brush.value=65535;
            if (brush.tip==Tip.wet || brush.tip==Tip.smudge) brush.tip=Tip.soft;
            report="Editing mask. Brush hides and eraser reveals. Invert reverses this."w;
            return;
        }
        if (op==DeskAction.effect)
        {
            if (!at && (arg==Effect.clipped || arg==Effect.adjustment))
            {report="Choose a layer above Layer 1."w; return;}
            f.flags^=arg;
            if (arg==Effect.adjustment && f.has(Effect.adjustment))
            { f.flags=(f.flags|Effect.grade)&~Effect.clipped; }
            if (arg==Effect.clipped && f.has(Effect.clipped)) f.flags&=~Effect.adjustment;
            if (arg==Effect.invert || arg==Effect.protectMask) f.flags|=Effect.mask;
        }
        else if (op==DeskAction.mixMode) f.mode=cast(Mode)((f.mode+1)%modeNames.length);
        else if (op==DeskAction.adjust)
        {
            const change=(arg&1)?5:-5;
            if (arg<2) f.opacity=intLimit(cast(int)f.opacity+change,0,100);
            else
            {
                f.flags|=Effect.grade;
                if (arg<4) f.light=intLimit(f.light+change,-100,100);
                else if (arg<6) f.contrast=intLimit(f.contrast+change,-100,100);
                else f.saturation=intLimit(f.saturation+change,-100,100);
            }
        }
        else return;
        result(b.file.finish(r.revision,at,f)); invalid=true;
    }
    void choose(DeskAction op, uint arg = 0)
    {
        if (drag != DeskAction.none) return;
        auto b = book;
        auto r = &b.file.image;
        report = null;
        if (b.file.preview) { resolveArea(op); return; }
        if (op>=DeskAction.surfacePane) { materialControl(op,arg); return; }
        if (op>=DeskAction.layers) { finishing(op,arg); return; }
        switch (op)
        {
            case DeskAction.paint: case DeskAction.material:
                maps = op == DeskAction.material; tool = DeskAction.pen; chosen=StrokeRef.init; pane=0; layout(); break;
            case DeskAction.findControl: seekControl();break;
            case DeskAction.keyCursor: startCursor();break;
            case DeskAction.dockSize: dockWidth=arg%3;layout();break;
            case DeskAction.resetLayout:
                clearKeys();full=swap=collapsed=settings=false;pane=dockWidth=0;
                layout(); report="Default layout restored. Save layout to keep it."w;break;
            case DeskAction.full: full = !full; layout(); break;
            case DeskAction.swap: swap = !swap; layout(); break;
            case DeskAction.controls: collapsed = !collapsed; layout(); break;
            case DeskAction.settings: pane=0; settings=!settings; break;
            case DeskAction.shelf: extraTips=!extraTips; break;
            case DeskAction.resetPreset:
                auto rgb=brush.rgb;
                brush=Recipe.init; brush.rgb=rgb; sampleAll=autoTilt=false; extraTips=false;
                tool=DeskAction.pen; break;
            case DeskAction.sampleAll: sampleAll=!sampleAll; break;
            case DeskAction.tilt: autoTilt=!autoTilt; break;
            case DeskAction.tooth:
                if (arg<16 && brush.dynamics.teeth!=(1u<<arg)) brush.dynamics.teeth^=1u<<arg;
                break;
            case DeskAction.tweak:
                if (arg>=16) break;
                const delta = arg%2==1 ? .05 : -.05;
                final switch (cast(Control)(arg/2))
                {
                    case Control.flow: brush.flow=cast(float)limit(brush.flow+delta,.01,1); break;
                    case Control.hardness: brush.hardness=cast(float)limit(brush.hardness+delta,0,1); break;
                    case Control.spacing: brush.spacing=cast(float)limit(brush.spacing+delta,.025,1); break;
                    case Control.pickup: brush.dynamics.pickup=cast(float)limit(brush.dynamics.pickup+delta,0,1); break;
                    case Control.scatter: brush.dynamics.scatter=cast(float)limit(brush.dynamics.scatter+delta,0,1); break;
                    case Control.smooth: brush.dynamics.smooth=cast(float)limit(brush.dynamics.smooth+delta,0,.95); break;
                    case Control.angle: brush.dynamics.angle=(brush.dynamics.angle+(arg%2?1:7))%8; break;
                    case Control.seed: brush.seed=arg%2?(brush.seed+1)%100000:(brush.seed+99999)%100000; break;
                }
                break;
            case DeskAction.undo: case DeskAction.redo:
                result(b.file.step(op == DeskAction.undo,r.revision)); invalid = true; break;
            case DeskAction.smaller: brush.size = cast(float)limit(brush.size/1.26,.5,1024); break;
            case DeskAction.larger: brush.size = cast(float)limit(brush.size*1.26,.5,1024); break;
            case DeskAction.less: brush.opacity = cast(float)limit(brush.opacity-.05,.05,1); break;
            case DeskAction.more: brush.opacity = cast(float)limit(brush.opacity+.05,.05,1); break;
            case DeskAction.strength: brush.value = arg > 65535 ? 65535 : arg; break;
            case DeskAction.tip:
                if (arg <= Tip.max) { brush.tip = cast(Tip)arg; tool = DeskAction.pen; extraTips=arg>=Tip.air; }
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
                if (maps && arg == uint.max) { b.shape=Shape.flat;b.solo=false;b.lit = !b.lit; b.normals=b.land=false; }
                else if (validPlane(arg,maps))
                {
                    if (b.layer!=arg) chosen=StrokeRef.init;
                    if (arg>=groundBase) {b.shape=Shape.flat;b.solo=false;}
                    b.layer = arg; b.lit=b.normals=b.land=false;
                }
                invalid = true; break;
            case DeskAction.visible:
                if (arg < colorCount) b.hidden ^= 1u << arg;
                invalid = true; break;
            case DeskAction.lock:
                if (arg < planeCount) r.locked ^= layerBit(arg);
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
    bool down(Point p, uint time, float pressure = 1, bool middle = false, uint tiltAngle=uint.max)
    {
        if (drag != DeskAction.none || !inside(canvas,p) || book.file.preview) return false;
        auto b = book;
        if (middle || tool == DeskAction.move)
        {
            drag = DeskAction.move; origin = b.pan; anchor = p; return true;
        }
        if (!paper(p)) return false;
        if (b.repeatView && (tool==DeskAction.selection || !b.file.image.surface.wraps))
        {
            report="Use single view to select. Enable Wrap to paint across repeats."w;
            return false;
        }
        anchor = local(p);
        if ((b.shape!=Shape.flat || b.solo) && tool==DeskAction.selection)
        { report="Return to the flat texture and release face isolation to select."w; return false; }
        if (tool == DeskAction.selection)
        {
            drag = tool; savedClip = b.selection; move(p,time,pressure); return true;
        }
        if (tool == DeskAction.sampler)
        {
            const at=b.unroll(anchor);
            int x = b.u(at.x), y = b.v(at.y);
            if (b.model)
            {
                const hit=b.hit(at.x,at.y);
                if (!hit.shown) return false;
                x=hit.x; y=hit.y;
            }
            if (b.layer >= colorCount) brush.value = b.file.image.scalar(b.layer,x,y);
            else if (b.model) brush.rgb=b.file.image.transfer.display(b.file.image.composite(x,y,b.hidden))&0xffffff;
            else brush.rgb = b.display(x,y,false)&0xffffff;
            tool = DeskAction.pen; return false;
        }
        if (!b.file.opened || (b.hidden & layerBit(b.layer)))
        {
            report = "Open a painting and show its layer before painting."w;
            return false;
        }
        auto pen = brush;
        if (b.shape==Shape.sphere) { report="Sphere is an inspection view. Paint in Flat or Block."w; return false; }
        if (b.projecting)
        {
            if (b.solo && !b.camera.sides[b.face].visible)
            { report="Turn the view to the isolated face."w;return false; }
            if (b.layer>=groundBase || !projectionTip(pen.tip))
            {report="Block needs a material channel and ink, soft, liner or air."w;return false;}
            pen.dynamics.angle=b.angle;pen.dynamics.visible=0;
        }
        if (tiltAngle<8 && (pen.tip==Tip.rake || pen.tip==Tip.pencil)) pen.dynamics.angle=tiltAngle;
        pen.plane = b.layer;
        pen.erase = tool == DeskAction.erase;
        if (pen.tip==Tip.wet || pen.tip==Tip.smudge)
        {
            if (!pen.erase && b.layer>=colorCount)
            {
                report="Wet paint and smudge need a color layer."w;
                return false;
            }
            if (sampleAll) pen.dynamics.visible=(~b.hidden)&65535u;
        }
        if (b.projecting && dirty.valid(b.w,b.h)) invalid=true;
        pen.clip = b.paintArea;
        auto code = b.file.begin(b.file.image.revision,pen,maps && !b.layer && b.file.image.surface.links!=0,b.projecting);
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
        const at=b.unroll(p);
        const mx=b.repeatView?b.w+1024:1024, my=b.repeatView?b.h+1024:1024;
        auto sample = Sample(cast(float)limit(at.x,-mx,b.w+mx),
            cast(float)limit(at.y,-my,b.h+my),pressure,time-startTime);
        if (buffered && sample.x == last.x && sample.y == last.y &&
            sample.pressure==last.pressure && (brush.tip!=Tip.air || sample.milliseconds<=last.milliseconds)) return;
        if (buffered && sample.milliseconds < last.milliseconds) sample.milliseconds = last.milliseconds;
        deposit(sample);
    }
    bool spraying() const
    {
        return (drag==DeskAction.pen || drag==DeskAction.erase) && buffered && brush.tip==Tip.air;
    }
    void hold(uint time)
    {
        if (!spraying) return;
        const elapsed=time-startTime;
        if (elapsed<last.milliseconds || elapsed-last.milliseconds<8 || elapsed>3_600_000) return;
        auto p=last; p.milliseconds=elapsed;
        deposit(p);
    }
    private void deposit(Sample sample)
    {
        auto b=book;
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
        if (b.file.image.active && !proposed && !b.file.preview)
        {
            if (cancel) { b.file.cancel(); invalid = true; }
            else
            {
                const code = b.file.commit();
                result(code);
                if (code != Status.ok || brush.dynamics.smooth) invalid = true;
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
        if (enabled && hitCount < hits.length)
        {
            describe(hitCount,action,arg,s);
            hits[hitCount++] = DeskHit(action,arg,b);
        }
    }

    // Keep the output row independent from the sampled document coordinates.
    // DMD 2.112 can miscompile the nested indexed store when optimized.
    private static void paintRow(Book* b, uint* dest, int count, double top, double origin, double step, double sy, bool original)
    {
        pragma(inline,false);
        foreach (i; 0 .. count)
        {
            *dest++ = b.filtered(origin+i*step,top,step,sy,original);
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
            if (b.projecting) dirty=b.file.image.projectedDamage;
            const all = invalid || !dirty.valid(b.w,b.h) || b.repeatView || b.shape==Shape.sphere ||
                b.lit || b.normals || (b.land && b.layer==Plane.height);
            const left = all ? 0 : intLimit(cast(int)((dirty.left-ox)/sx)-1,0,w);
            const top = all ? 0 : intLimit(cast(int)((dirty.top-oy)/sy)-1,0,h);
            const right = all ? w : intLimit(cast(int)((dirty.right-ox)/sx)+2,0,w);
            const bottom = all ? h : intLimit(cast(int)((dirty.bottom-oy)/sy)+2,0,h);
            auto row = (cast(uint*)view.bytes.ptr)+top*w+left;
            for (int j=top; j<bottom && left<right; ++j)
            {
                paintRow(b,row,right-left,oy+j*sy,ox+left*sx,sx,sy,compareOriginal);
                row += w;
            }
            invalid = false; dirty = Area.init;
            if (b.projecting) b.file.image.projectedDamage=Area(b.w,b.h,0,0);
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
        if (b.shape==Shape.islands)
        {
            foreach(i,ref side;b.camera.sides)
            {
                const c=side.cell;
                auto region=Box(page.left+cast(float)((c.left+c.pad)*scale),page.top+cast(float)((c.top+c.pad)*scale),
                    page.left+cast(float)((c.right-c.pad)*scale),page.top+cast(float)((c.bottom-c.pad)*scale));
                const selected=i==b.face;
                target.rectangle(&region,tint(0x263346),3,null);
                target.rectangle(&region,tint(selected?accent:teal),1.5f,null);
                if (region.right-region.left>80 && region.bottom-region.top>34)
                {
                    const badge=Box(region.left+4,region.top+4,region.left+75,region.top+28);
                    rect(badge,band);
                    label(badge,faceNames[i],selected?accent:light,true);
                }
            }
        }
        if (b.land && !b.repeatView)
        {
            const x=(page.left+page.right)*.5f,y=(page.top+page.bottom)*.5f;
            target.line(XY(page.left,y),XY(page.right,y),tint(0x243339),1,null);
            target.line(XY(x,page.top),XY(x,page.bottom),tint(0x243339),1,null);
        }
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
        const preview=book.file.preview;
        if (!sharing && !preview)
        {
            button(Box(start,2,start+52,37),DeskAction.file,"File"w);
            button(Box(start+52,2,start+114,37),DeskAction.open,"Open"w);
            if (width>=980) button(Box(start+120,2,start+240,37),DeskAction.screenMode,
                                 screen ? "Exit full screen"w : "Full screen"w,screen);
            if (width>=980) button(Box(416,2,494,37),DeskAction.layoutMenu,"Layout"w);
            if (width>=1100) button(Box(495,2,581,37),DeskAction.findControl,"Find   F6"w);
        }
        const edge = width-8;
        const span = width < 720 ? 67f : 82f;
        const first = edge-span*5;
        if (preview)
        {
            rect(Box(36,0,width,39),band);
            label(Box(47,0,width-301,39),"Selection preview"w,accent);
            button(Box(width-296,1,width-191,37),DeskAction.compare,compareOriginal?"Edited"w:"Original"w,compareOriginal);
            button(Box(width-191,1,width-99,37),DeskAction.accept,"Apply"w,true,0,!compareOriginal);
            button(Box(width-99,1,width-6,37),DeskAction.decline,"Discard"w);
        }
        else if (sharing)
        {
            rect(Box(36,0,width,39),band);
            if (book.sharedLinks)
            {
                Label title; title.add(book.review?dataNames[book.review-1]:"Base color"w); title.add("   ›"w);
                button(Box(42,1,181,37),DeskAction.reviewMap,title.value,true);
                if (width>=800) label(Box(190,0,width-390,39),access,accent);
            }
            else label(Box(47,0,width-390,39),access,accent);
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
            const startSettings=width>=980?584f:505f;
            button(Box(startSettings,42,startSettings+96,74),DeskAction.settings,"Settings"w,settings);
            if (width>=980) button(Box(684,42,772,74),DeskAction.layers,"Layers"w,pane!=0);
            if (width>=1120)
            {
                Label flow; flow.add("Flow  "w); flow.number(cast(uint)(brush.flow*100+.5)); flow.add("%"w);
                button(Box(781,42,811,74),DeskAction.tweak,"−"w,false,0);
                label(Box(811,42,904,74),flow.value,light,true);
                button(Box(904,42,934,74),DeskAction.tweak,"+"w,false,1);
            }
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
        button(Box(x+6,77,x+158,108),DeskAction.shelf,extraTips ? "Mix & texture    2 / 2"w : "Studio brushes   1 / 2"w);
        foreach (slot; 0 .. 5)
        {
            const i=slot+(extraTips?5:0);
            const y = 110f+slot*55;
            const chosen = i == brush.tip;
            if (chosen) rect(Box(x+6,y,x+158,y+54),0x47372f);
            const usable=!book.model || (book.projecting && projectionTip(i));
            button(Box(x+6,y,x+158,y+54),DeskAction.tip,null,chosen,i,usable);
            foreach (k; 0 .. 107)
            {
                const v = k/106.0f;
                const f = 4*v*(1-v);
                const py = y+17+f*30*(v-.5f);
                const rad = (.18f+f)*(i==3 ? 1f : i==0 ? 3f : 6f);
                const col = chosen ? accent : light;
                if (i==2 || i==9)
                {
                    foreach (j;0..7)
                    {
                        const t = py+rad*((k*17+j*31+j*k*5)%41-20)*.048f;
                        rect(Box(x+24+k,t,x+25+k,t+1.6f),col,.7f);
                    }
                }
                else if (i==4 || i==8)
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
                    const tone = (i==6 || i==7) ? (v>.48f?teal:accent) : col;
                    target.fillEllipse(&oval,tint(tone,(i==1 || i==5)?.09f:i==6?.18f:1f));
                }
            }
            label(Box(x+16,y+29,x+155,y+54),tips[i],chosen ? accent : light);
            if (!usable) rect(Box(x+6,y,x+158,y+54),panel,.68f);
        }
        if (height >= 540)
        {
            label(Box(x+12,393,x+160,429),"Selection"w,muted);
            button(Box(x+8,430,x+156,461),DeskAction.selection,"Rectangle"w,tool == DeskAction.selection,0,book.shape==Shape.flat);
            button(Box(x+8,464,x+156,495),DeskAction.clearSelection,"Clear selection"w);
        }
        if (height >= 665)
        {
            rect(Box(x+8,height-151,x+156,height-36),well);
            const ratio = book.w/cast(float)book.h;
            const h = ratio>120f/95 ? 120/ratio : 95, w = h*ratio;
            const l = x+82-w*.5f, t = height-94-h*.5f;
            overview = Box(l,t,l+w,t+h);
            rect(overview,0xffffff);
            if (book.file.opened)
            {
                const tw = intLimit(cast(int)(w+.5f),1,120), th = intLimit(cast(int)(h+.5f),1,95);
                if (invalid || tw!=thumbWidth || th!=thumbHeight || dirty.valid(book.w,book.h))
                {
                    const sx=cast(double)book.w/tw, sy=cast(double)book.h/th;
                    foreach (j;0..th)
                        paintRow(book,thumbnail.ptr+j*tw,tw,j*sy,0,sx,sy,compareOriginal);
                    thumbWidth=tw; thumbHeight=th;
                }
                IUnknown bitmap;
                auto options=BitmapOptions(87,1);
                if (target.createBitmap(Pixels(tw,th),thumbnail.ptr,tw*4,&options,&bitmap)>=0)
                {
                    target.drawBitmap(bitmap,&overview,1,1,null);
                    release(bitmap);
                }
                button(overview,DeskAction.navigator,null);
            }
            const top = local(Point(canvas.left,canvas.top));
            const end = local(Point(canvas.right,canvas.bottom));
            const area = Box(l+cast(float)limit(top.x/book.w,0,1)*w,t+cast(float)limit(top.y/book.h,0,1)*h,
                             l+cast(float)limit(end.x/book.w,0,1)*w,t+cast(float)limit(end.y/book.h,0,1)*h);
            target.rectangle(&area,tint(accent),1.5f,null);
            label(Box(x+12,height-182,x+160,height-152),"Navigator"w,muted);
        }
    }

    private enum Control : uint { flow, hardness, spacing, pickup, scatter, smooth, angle, seed }
    private void settingsPanel(float x)
    {
        const w=rightSize, edge=x+w;
        const row=cast(float)limit((height-227)/8,21,36);
        rect(Box(x,77,edge,height-27),panel);
        label(Box(x+9,77,edge-52,109),"Brush setup"w,accent);
        button(Box(edge-54,77,edge-2,109),DeskAction.settings,"Done"w);
        const d=brush.dynamics;
        float[8] values=[brush.flow,brush.hardness,brush.spacing,d.pickup,d.scatter,d.smooth,0,0];
        enum wstring[8] names=["Flow"w,"Edge"w,"Spacing"w,"Pickup"w,"Scatter"w,"Smooth"w,"Angle"w,"Seed"w];
        foreach (i,s;names)
        {
            const y=111+i*row;
            Label shown;
            if (i==6)
            {
                shown.number(d.angle*45/2);
                if (d.angle&1) shown.add(".5"w);
                shown.add("°"w);
            }
            else if (i==7) shown.number(brush.seed);
            else { shown.number(cast(uint)(values[i]*100+.5)); shown.add("%"w); }
            label(Box(x+9,y,edge-97,y+row),s,muted);
            button(Box(edge-103,y,edge-78,y+row-1),DeskAction.tweak,"−"w,false,cast(uint)i*2);
            label(Box(edge-78,y,edge-28,y+row),shown.value,light,true);
            button(Box(edge-28,y,edge-3,y+row-1),DeskAction.tweak,"+"w,false,cast(uint)i*2+1);
            if (i<6) rect(Box(x+9,y+row-2,x+9+(w-16)*values[i],y+row-1),teal);
        }
        const y=115+8*row;
        button(Box(x+5,y,edge-5,y+26),DeskAction.sampleAll,
            sampleAll?"Pick up visible paint"w:"Pick up active layer"w,sampleAll);
        if (height>=515) label(Box(x+10,y+28,edge-5,y+53),"Nib  /  split & pencil"w,muted);
        const top=y+(height>=515?54:29);
        foreach (i;0..16)
        {
            const l=x+7+i*(w-14)/16;
            const box=Box(l,top,l+(w-14)/16-1,top+18);
            rect(box,(d.teeth & (1u<<i)) ? accent : coal);
            button(box,DeskAction.tooth,null,false,i);
        }
        const bottom=top+22;
        button(Box(x+4,bottom,x+w*.35f,bottom+24),DeskAction.loadPreset,"Open"w);
        button(Box(x+w*.35f,bottom,x+w*.65f,bottom+24),DeskAction.savePreset,"Save"w);
        button(Box(x+w*.65f,bottom,edge-4,bottom+24),DeskAction.resetPreset,"Reset"w);
        if (height>bottom+87)
            button(Box(x+6,bottom+30,edge-6,bottom+58),DeskAction.tilt,autoTilt?"Pen tilt on contact"w:"Fixed nib angle"w,autoTilt);
        if (height>bottom+157)
        {
            label(Box(x+11,bottom+70,edge-4,bottom+93),"Active tip"w,muted);
            button(Box(x+6,bottom+93,edge-6,bottom+122),DeskAction.popup,tips[brush.tip],true);
        }
    }

    private void materialControl(DeskAction op,uint arg)
    {
        if (!maps) return;
        auto b=book;
        auto r=&b.file.image;
        auto m=r.surface;
        invalid=true;
        if (op==DeskAction.reviewMap)
        {
            if (!sharing || !b.sharedLinks) return;
            do { b.review=(b.review+1)%7; }
            while (b.review && !(b.sharedLinks&(1u<<(b.review-1))));
            return;
        }
        if (op==DeskAction.surfacePane)
        {
            pane=arg<=4?4+arg:0; settings=false;
            if (full) { full=false; layout(); }
            return;
        }
        if (op==DeskAction.geometry || op==DeskAction.cameraStep)
        {
            const shape=op==DeskAction.geometry?cast(Shape)arg:b.shape;
            const angle=op==DeskAction.geometry?b.angle:(b.angle+(arg?1:7))%8;
            if (shape!=Shape.flat && b.layer>=groundBase)
            {report="Select Base color or a material map in Maps first."w;return;}
            if (!b.projectView(shape,angle)) report="Clear the selection. Use a material at least 12 × 8 pixels."w;
            else if (b.projecting && !projectionTip(brush.tip))
                report="For projection choose ink, soft, liner or air."w;
            return;
        }
        if (op==DeskAction.faceStep) { b.face=(b.face+(arg?1:5))%6;return; }
        if (op==DeskAction.faceOnly)
        {
            if (b.projecting || b.shape==Shape.islands) b.solo=!b.solo;
            return;
        }
        if (op==DeskAction.cutout) { b.cutout=!b.cutout;return; }
        if (op==DeskAction.inspectMap)
        {
            b.solo=false;b.shape=Shape.flat;
            if (arg<3)
            {
                if (arg && b.selection.valid(b.w,b.h))
                { report="Clear the selection before changing the tile view."w;return; }
                b.repeatView=arg;
            }
            else { b.lit=arg==3; b.normals=arg==4; b.land=arg==6; }
            return;
        }
        if (op==DeskAction.nextLight)
        {
            b.lighting=(b.lighting+(arg?1:7))%8;
            if (!b.model) { b.shape=Shape.flat; b.solo=false; }
            b.lit=!b.model; b.normals=b.land=false; return;
        }
        if (!b.file.opened) { report="Start a material first."w;return; }
        if (op==DeskAction.surfaceOption)
        {
            switch(arg)
            {
                case 0: m.flags^=SurfaceFlag.repeat; break;
                case 1: m.flags^=SurfaceFlag.flipGreen; break;
                case 2: m.widthMm=m.widthMm<=1?1:m.widthMm/2; break;
                case 3: m.widthMm=m.widthMm>=5000000?10000000:m.widthMm*2; break;
                case 4: m.reliefUm/=2; break;
                case 5: m.reliefUm=!m.reliefUm?1:m.reliefUm>=50000000?100000000:m.reliefUm*2; break;
                case 6: m.zeroLevel=m.zeroLevel==0?32768:m.zeroLevel==32768?65535:0; break;
                case 7: m.links=0; break;
                default: return;
            }
        }
        else if (op==DeskAction.linkMap && arg<6) m.links^=1u<<arg;
        else if (op==DeskAction.linkValue && arg<12)
        {
            const i=arg/2;
            m.values[i]=cast(ushort)intLimit(cast(int)m.values[i]+((arg&1)?4096:-4096),0,65535);
        }
        else return;
        result(b.file.configure(r.revision,m));
    }

    private void materialPanel(float x)
    {
        auto b=book;
        auto r=&b.file.image;
        const m=r.surface;
        const w=rightSize,edge=x+w,l=x+4,last=edge-4,mid=x+w/2;
        const step=cast(float)limit((height-184)/11,20,36);
        rect(Box(x,77,edge,height-27),panel);
        rect(Box(x,77,edge,110),band);
        enum tabs=["Tile"w,"Link"w,"Maps"w,"Land"w,"3D"w];
        foreach(i,t;tabs)
            button(Box(x+i*w/5,77,x+(i+1)*w/5,110),DeskAction.surfacePane,t,pane==4+i,cast(uint)i);
        float y=114;
        if (pane==4)
        {
            button(Box(l,y,last,y+step-1),DeskAction.surfaceOption,"Wrap brush"w,m.wraps,0);
            y+=step;
            enum views=["Single"w,"3 × 3"w,"Offset"w];
            foreach(i,t;views) button(Box(l+i*(w-8)/3,y,l+(i+1)*(w-8)/3,y+step-1),DeskAction.inspectMap,t,b.repeatView==i,cast(uint)i);
            y+=step;
            button(Box(l,y,mid,y+step-1),DeskAction.inspectMap,"Channel"w,!b.lit&&!b.normals&&!b.land,5);
            button(Box(mid,y,last,y+step-1),DeskAction.inspectMap,"Normals"w,b.normals,4);
            y+=step;
            Label lighting; lighting.add("Light   "w);lighting.number(b.lighting+1);
            button(Box(l,y,l+30,y+step-1),DeskAction.nextLight,"‹"w,false,0);
            button(Box(l+30,y,last-30,y+step-1),DeskAction.inspectMap,lighting.value,b.lit,3);
            button(Box(last-30,y,last,y+step-1),DeskAction.nextLight,"›"w,false,1);
            y+=step;
            label(Box(l,y,last,y+step),"Physical scale"w,teal,true);
            y+=step;
            foreach(i;0..2)
            {
                Label distance;
                distance.number(i?m.reliefUm:m.widthMm);distance.add(i?" µm relief"w:" mm wide"w);
                button(Box(l,y,l+23,y+step-1),DeskAction.surfaceOption,"−"w,false,2+2*i);
                label(Box(l+23,y,last-23,y+step),distance.value,light,true);
                button(Box(last-23,y,last,y+step-1),DeskAction.surfaceOption,"+"w,false,3+2*i);
                y+=step;
            }
            Label density; density.number(cast(uint)(m.texelsPerMeter(b.w)+.5)); density.add(" texels / m"w);
            label(Box(l,y,last,y+step),density.value,muted,true);
            y+=step;
            Label zero; zero.add("Zero height   "w); zero.number(m.zeroLevel);
            button(Box(l,y,last,y+step-1),DeskAction.surfaceOption,zero.value,false,6);
            y+=step;
            button(Box(l,y,last,y+step-1),DeskAction.surfaceOption,
                m.flags&SurfaceFlag.flipGreen?"Normal Y down"w:"Normal Y up"w,false,1);
            y+=step;
            button(Box(l,y,last,y+step-1),DeskAction.png,"Export PNG"w,false,0,b.file.opened);
        }
        else if (pane==5)
        {
            label(Box(l,y,last,y+step),"Link to base brush"w,teal,true);
            y+=step;
            foreach(i;0..6)
            {
                const right=last-86;
                button(Box(l,y,right,y+step-1),DeskAction.linkMap,dataNames[i],(m.links&(1u<<i))!=0,i);
                button(Box(right,y,right+20,y+step-1),DeskAction.linkValue,"−"w,false,2*i);
                Label level; level.number((cast(uint)m.values[i]*100+32767)/65535); level.add("%"w);
                label(Box(right+20,y,last-20,y+step),level.value,light,true);
                button(Box(last-20,y,last,y+step-1),DeskAction.linkValue,"+"w,false,2*i+1);
                y+=step;
            }
            button(Box(l,y,last,y+step-1),DeskAction.surfaceOption,"Unlink all"w,false,7,m.links!=0);
            y+=step;
            button(Box(l,y,last,y+step-1),DeskAction.plane,"Paint base color"w,b.layer==0,0);
            y+=step;
            label(Box(l,y,last,y+step),"One stroke, one undo"w,muted,true);
        }
        else if (pane==6)
        {
            foreach(i;0..9)
            {
                const id=i==0?0u:cast(uint)(colorCount+i-1);
                const locked=(r.locked&layerBit(id))!=0;
                button(Box(l,y,last-48,y+step-1),DeskAction.plane,i==0?"Base color"w:dataNames[i-1],b.layer==id,id);
                button(Box(last-48,y,last,y+step-1),DeskAction.lock,locked?"Free"w:"Lock"w,locked,id,b.file.opened);
                y+=step;
            }
            button(Box(l,y,last,y+step-1),DeskAction.inspectMap,"Derived normals"w,b.normals,4);
            y+=step;
            button(Box(l,y,last,y+step-1),DeskAction.png,"Export PNG"w,false,0,b.file.opened);
        }
        else if (pane==7)
        {
            button(Box(l,y,mid,y+step-1),DeskAction.inspectMap,"Channel"w,!b.inspecting,5);
            button(Box(mid,y,last,y+step-1),DeskAction.inspectMap,"2 × 2"w,b.land,6,!b.repeatView);
            y+=step;
            foreach(i,t;groundNames)
            {
                const id=groundBase+cast(uint)i;
                const locked=(r.locked&layerBit(id))!=0;
                button(Box(l,y,last-48,y+step-1),DeskAction.plane,t,b.layer==id,id);
                button(Box(last-48,y,last,y+step-1),DeskAction.lock,locked?"Free"w:"Lock"w,locked,id,b.file.opened);
                y+=step;
            }
            button(Box(l,y,last,y+step-1),DeskAction.plane,"Height"w,b.layer==Plane.height,Plane.height);
            y+=step;
            button(Box(l,y,mid,y+step-1),DeskAction.saveGround,"Tile pack"w,false,0,b.file.opened && !terrainBusy);
            button(Box(mid,y,last,y+step-1),DeskAction.checkGround,"Verify"w,false,0,b.file.opened && !terrainBusy);
        }
        else
        {
            enum captions=["Flat"w,"UV layout"w,"Block"w,"Sphere"w];
            foreach (i,t;captions)
            {
                button(Box(i%2?mid:l,y,i%2?last:mid,y+step-1),DeskAction.geometry,t,
                    b.shape==i && !b.lit && !b.land && !b.normals,cast(uint)i);
                if (i%2) y+=step;
            }
            Label angle;angle.add("View   "w);angle.number(b.angle+1);
            button(Box(l,y,l+30,y+step-1),DeskAction.cameraStep,"‹"w,false,0,b.model);
            label(Box(l+30,y,last-30,y+step),angle.value,light,true);
            button(Box(last-30,y,last,y+step-1),DeskAction.cameraStep,"›"w,false,1,b.model);
            y+=step;
            Label sun;sun.add("Light   "w);sun.number(b.lighting+1);
            button(Box(l,y,l+30,y+step-1),DeskAction.nextLight,"‹"w,false,0);
            label(Box(l+30,y,last-30,y+step),sun.value,light,true);
            button(Box(last-30,y,last,y+step-1),DeskAction.nextLight,"›"w,false,1);
            y+=step;
            button(Box(l,y,last,y+step-1),DeskAction.cutout,"Use opacity map"w,b.cutout,0,b.model);
            y+=step;
            const islands=b.projecting || b.shape==Shape.islands;
            button(Box(l,y,l+30,y+step-1),DeskAction.faceStep,"‹"w,false,0,islands);
            label(Box(l+30,y,last-30,y+step),faceNames[b.face],accent,true);
            button(Box(last-30,y,last,y+step-1),DeskAction.faceStep,"›"w,false,1,islands);
            y+=step;
            button(Box(l,y,last,y+step-1),DeskAction.faceOnly,"Paint this face only"w,b.solo,0,islands);
            y+=step;
            Label channel;
            if (b.layer>=groundBase) channel.add("Select a material map"w);
            else if (b.shape==Shape.sphere) channel.add("Inspection only"w);
            else if (b.layer>=colorCount && b.layer<maskBase) channel.add(dataNames[b.layer-colorCount]);
            else if (!b.layer) channel.add(m.links?"Base + linked maps"w:"Base color"w);
            else { channel.add(isMask(b.layer)?"Mask "w:"Layer "w);channel.number(owner(b.layer)+1); }
            label(Box(l,y,last,y+step),channel.value,teal,true);
            y+=step;
            button(Box(l,y,last,y+step-1),DeskAction.png,b.model?"Export view"w:"Export texture"w,false,0,b.file.opened);
            y+=step;
            if (b.projecting && y+step<=height-69)
                label(Box(l,y,last,y+step),"Ink, soft, liner or air"w,muted,true);
        }
        button(Box(l,height-68,last,height-30),DeskAction.surfacePane,"Back to tools"w,false,5);
    }

    private void finishPanel(float x)
    {
        const w=rightSize, edge=x+w;
        auto b=book;
        const at=owner(b.layer), mask=isMask(b.layer), data=at>=colorCount;
        const f=b.file.image.style(at);
        const step=cast(float)limit((height-174)/12,21,35);
        const l=x+5, r=edge-5, mid=x+w*.5f;
        rect(Box(x,77,edge,height-27),panel);
        rect(Box(x,77,edge,110),band);
        enum tabs=["Layer"w,"Area"w,"History"w];
        foreach (i,t;tabs)
            button(Box(x+i*w/3,77,x+(i+1)*w/3,110),DeskAction.pane,t,pane==i+1,cast(uint)i+1);
        Label name;
        if (data) name.add(at>=groundBase?groundNames[at-groundBase]:dataNames[at-colorCount]);
        else { name.add(mask?"Mask "w:"Layer "w); name.number(at+1); }
        float y=113;
        if (!maps) button(Box(l,y,l+28,y+step),DeskAction.changeLayer,"‹"w,false,0);
        label(Box(l+28,y,r-28,y+step),name.value,accent,true);
        if (!maps) button(Box(r-28,y,r,y+step),DeskAction.changeLayer,"›"w,false,1);
        y+=step+3;
        if (pane==1 && !data)
        {
            button(Box(l,y,mid,y+step-1),DeskAction.effect,"Keep alpha"w,f.has(Effect.keepAlpha),Effect.keepAlpha);
            button(Box(mid,y,r,y+step-1),DeskAction.effect,"Clip below"w,f.has(Effect.clipped),Effect.clipped,at!=0);
            y+=step;
            button(Box(l,y,r,y+step-1),DeskAction.mixMode,modeNames[f.mode],f.mode!=Mode.normal,0,!f.has(Effect.adjustment));
            y+=step;
            enum controls=["Opacity"w,"Light"w,"Contrast"w,"Chroma"w];
            int[4] values=[cast(int)f.opacity,f.light,f.contrast,f.saturation];
            foreach (i,title;controls)
            {
                Label number;
                if (values[i]<0) number.add("−"w);
                number.number(values[i]<0?-values[i]:values[i]);
                label(Box(l+3,y,r-87,y+step),title,muted);
                button(Box(r-87,y,r-62,y+step-1),DeskAction.adjust,"−"w,false,cast(uint)i*2);
                label(Box(r-62,y,r-25,y+step),number.value,light,true);
                button(Box(r-25,y,r,y+step-1),DeskAction.adjust,"+"w,false,cast(uint)i*2+1);
                y+=step;
            }
            button(Box(l,y,mid,y+step-1),DeskAction.effect,"Grade"w,f.has(Effect.grade),Effect.grade);
            button(Box(mid,y,r,y+step-1),DeskAction.effect,"Grade below"w,f.has(Effect.adjustment),Effect.adjustment,at!=0);
            y+=step;
            rect(Box(l,y,r,y+1),well);
            button(Box(l,y+1,mid,y+step-1),DeskAction.effect,"Mask"w,f.has(Effect.mask),Effect.mask);
            button(Box(mid,y+1,r,y+step-1),DeskAction.effect,"Invert"w,f.has(Effect.invert),Effect.invert);
            y+=step;
            button(Box(l,y,r,y+step-1),DeskAction.effect,"Protect hidden paint"w,f.has(Effect.protectMask),Effect.protectMask);
            y+=step;
            button(Box(l,y,r,y+step-1),DeskAction.editMask,mask?"Return to paint"w:"Paint mask"w,mask);
            y+=step;
            if (mask && height>y+step+68)
            {
                button(Box(l,y,mid,y+step),DeskAction.strength,"Black"w,brush.value==0,0);
                button(Box(mid,y,r,y+step),DeskAction.strength,"White"w,brush.value==65535,65535);
            }
        }
        else if (pane==1)
        {
            label(Box(l+4,y,r,y+step),"Linear data"w,teal);
            label(Box(l+4,y+step,r,y+2*step),"Use Area to fill"w,muted);
            label(Box(l+4,y+2*step,r,y+3*step),"or move values."w,muted);
        }
        else if (pane==2)
        {
            const selected=b.selection.valid(b.w,b.h);
            button(Box(l,y,mid,y+step-1),DeskAction.selection,"Select"w,tool==DeskAction.selection);
            button(Box(mid,y,r,y+step-1),DeskAction.clearSelection,"Deselect"w,false,0,selected);
            y+=step;
            Label distance; distance.add("Step    "w); distance.number(moveBy); distance.add(" px"w);
            button(Box(l,y,r,y+step-1),DeskAction.distance,distance.value);
            y+=step;
            button(Box(l,y,mid,y+step-1),DeskAction.resizeSelection,"Shrink"w,false,0,selected);
            button(Box(mid,y,r,y+step-1),DeskAction.resizeSelection,"Grow"w,false,1,selected);
            y+=step;
            Label softness; softness.add("Feather   "w); softness.number(feather);
            button(Box(l,y,l+28,y+step-1),DeskAction.feather,"−"w,false,0);
            label(Box(l+28,y,r-28,y+step),softness.value,muted,true);
            button(Box(r-28,y,r,y+step-1),DeskAction.feather,"+"w,false,1);
            y+=step;
            if (!data && !mask) rect(Box(l+1,y+4,l+14,y+step-4),brush.rgb);
            button(Box(l+14,y,mid,y+step-1),DeskAction.patch,"Fill"w,false,RegionOp.fill);
            button(Box(mid,y,r,y+step-1),DeskAction.patch,"Clear"w,false,RegionOp.clear);
            y+=step;
            label(Box(l,y,r,y+step),selected?"Move selected pixels"w:"Select to transform"w,muted,true);
            y+=step;
            enum arrows=["←"w,"→"w,"↑"w,"↓"w];
            foreach (i,arrow;arrows)
                button(Box(l+i*(r-l)/4,y,l+(i+1)*(r-l)/4,y+step-1),DeskAction.shift,arrow,false,cast(uint)i,selected);
            y+=step;
            button(Box(l,y,mid,y+step-1),DeskAction.patch,"Flip H"w,false,RegionOp.flipX,selected);
            button(Box(mid,y,r,y+step-1),DeskAction.patch,"Flip V"w,false,RegionOp.flipY,selected);
            y+=step;
            button(Box(l,y,mid,y+step-1),DeskAction.patch,"−90°"w,false,RegionOp.counterClockwise,selected);
            button(Box(mid,y,r,y+step-1),DeskAction.patch,"+90°"w,false,RegionOp.clockwise,selected);
            y+=step;
            if (mask) button(Box(l,y,r,y+step-1),DeskAction.patch,"Mask from alpha"w,false,RegionOp.silhouette);
        }
        else
        {
            button(Box(l,y,mid,y+step-1),DeskAction.browse,"First"w,false,3);
            button(Box(mid,y,r,y+step-1),DeskAction.browse,"Latest"w,false,2);
            y+=step;
            button(Box(l,y,mid,y+step-1),DeskAction.browse,"Earlier"w,false,0,revisionReady);
            button(Box(mid,y,r,y+step-1),DeskAction.browse,"Later"w,false,1,revisionReady);
            y+=step;
            if (revisionReady)
            {
                Label id;
                id.add("Edit "w);id.number(chosen.id);id.add("   /   "w);id.add(tips[chosen.brush.tip]);
                label(Box(l+2,y,r,y+step),id.value,accent);
                y+=step;
                Label input;
                input.number(chosen.points); input.add(" pts    "w); input.number(cast(uint)(chosen.brush.size+.5f)); input.add(" px"w);
                label(Box(l+2,y,r,y+step),input.value,muted);
                y+=step;
                button(Box(l,y,r,y+step-1),DeskAction.recall,"Use recorded brush"w);
                y+=step;
                if (data || mask)
                {
                    Label amount; amount.add("Current   "w); amount.number(brush.value);
                    label(Box(l+4,y,r,y+step),amount.value,light);
                }
                else
                {
                    rect(Box(l,y+4,l+22,y+step-4),chosen.brush.rgb);
                    rect(Box(l+26,y+4,l+48,y+step-4),brush.rgb);
                    button(Box(l+52,y,r,y+step-1),DeskAction.color,"New color"w);
                }
                y+=step;
                label(Box(l+2,y,r,y+step),"Current size, opacity"w,muted);
                label(Box(l+2,y+step,r,y+2*step),"and paint will replace"w,muted);
                label(Box(l+2,y+step*2,r,y+3*step),"this mark in a copy."w,muted);
                y+=step*3;
                button(Box(l,y,r,y+step-1),DeskAction.revise,"Save revision…"w,true);
            }
            else label(Box(l+2,y,r,y+step),"Choose a brush stroke"w,muted);
        }
        button(Box(l,height-60,r,height-30),DeskAction.layers,"Back to tools"w);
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
        if (maps)
        {
            button(Box(x+4,top,x+w/2,top+29),DeskAction.surfacePane,"Surface"w,true);
            button(Box(x+w/2,top,edge,top+29),DeskAction.layers,"Edit"w);
        }
        else
        {
            button(Box(x+2,top,x+31,top+29),DeskAction.pageGroup,"‹"w,false,0);
            button(Box(x+31,top,x+w-31,top+29),DeskAction.layers,"Layer controls"w);
            button(Box(x+w-31,top,x+w-2,top+29),DeskAction.pageGroup,"›"w,false,1);
        }
        const count = maps ? 6 : 4;
        const step = cast(float)limit((height-top-64)/count,20,39);
        foreach (i;0..count)
        {
            const t = top+32+i*step;
            const index = maps ? targets[i] : owner(b.layer)/4*4+cast(uint)(3-i);
            const sel = maps && index==uint.max ? b.lit : index==owner(b.layer);
            Label name;
            if (maps) name.add(fields[i]);
            else
            {
                const f=b.file.image.style(index);
                if (sel && b.layer>=maskBase) name.add("Mask "w);
                else if (f.has(Effect.adjustment)) name.add("Grade "w);
                else name.add(f.has(Effect.clipped)?"↳ L"w:"Layer "w);
                name.number(index+1);
                if (f.has(Effect.mask)) name.add(" •"w);
            }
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
    private void keyboardOverlay(ref Label status)
    {
        if (finding)
        {
            status.add("Find   "w);status.add(filter.used?filter.value:"type a name"w);
            status.add("    /    "w);
            const hit=selectedControl();
            if (hit.action==DeskAction.none) status.add("No match    /    Backspace or Esc"w);
            else
            {
                status.add(controlNames[focusIndex].value);
                status.add(width>=880?"    /    Arrows browse    Enter choose    Esc close"w:"    /    ↑ ↓   Enter   Esc"w);
                Box box=hit.area;
                box.left+=1.5f;box.top+=1.5f;box.right-=1.5f;box.bottom-=1.5f;
                target.rectangle(&box,tint(coal),3.0f,null);
                target.rectangle(&box,tint(light),1.5f,null);
            }
        }
        else if (aiming)
        {
            constrainCursor();
            if (!aiming) return;
            const x=cast(float)cursor.x,y=cast(float)cursor.y;
            target.pushClip(&canvas,1);
            foreach(i;0..2)
            {
                auto pen=tint(i?light:coal);
                const weight=i?1.5f:3.5f;
                target.line(XY(x-11,y),XY(x+11,y),pen,weight,null);
                target.line(XY(x,y-11),XY(x,y+11),pen,weight,null);
            }
            target.popClip();
            if (report.length) return;
            const p=local(cursor);
            status.add(tool==DeskAction.selection?"Select  "w:tool==DeskAction.move?"Pan  "w:
                       tool==DeskAction.sampler?"Pick  "w:tool==DeskAction.erase?"Erase  "w:"Brush  "w);
            status.number(cast(uint)p.x);status.add(", "w);status.number(cast(uint)p.y);
            status.add(drag==DeskAction.none?"    /    Arrows    Enter start    F2 exit"w:
                "    /    Enter finish    Esc cancel"w);
        }
    }

    private void describeTarget(ref Label status)
    {
        auto b=book;
        const id=b.layer;
        if (id>=groundBase) status.add(groundNames[id-groundBase]);
        else if (isMask(id)) { status.add("Mask "w);status.number(owner(id)+1); }
        else if (id>=colorCount) status.add(dataNames[id-colorCount]);
        else if (maps && !id) status.add("Base color"w);
        else { status.add("Layer "w);status.number(id+1); }
        if (b.file.image.locked&layerBit(id)) status.add("  Locked"w);
        if (b.hidden&layerBit(id)) status.add("  Hidden"w);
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
            if (maps && pane>=4) materialPanel(swap ? 0 : width-rightSize);
            else if (pane) finishPanel(swap ? 0 : width-rightSize);
            else if (settings) settingsPanel(swap ? 0 : width-rightSize);
            else properties(swap ? 0 : width-rightSize);
        }
        artwork();
        rect(Box(0,height-27,width,height),band);
        auto b = book;
        const info = report.length ? report : proposed ?
            (compareOriginal ? "Original visible   /   edits paused"w : "Proposed stroke   /   waiting for your decision"w) :
            sharing ? "Assistant enabled   /   Esc to take over"w :
            b.file.preview ? "Preview   /   Enter to apply    Esc to discard"w :
            b.file.image.active ? "Painting  /  pending release"w :
            terrainBusy ? "Checking the terrain snapshot in the background"w :
            b.projecting && b.solo && !b.camera.sides[b.face].visible ? "Isolated face is behind the block. Turn the view."w :
            b.projecting ? (b.solo?"Block projection   /   isolated face"w:"Block projection   /   visible faces"w) :
            b.model ? "Sphere   /   inspection only"w :
            b.layer>=groundBase ? groundNames[b.layer-groundBase] :
            isMask(b.layer) ? "Mask target   /   L for layer controls"w :
            !b.file.opened ? "Ready  /  automatic local draft on first stroke"w :
            !b.file.writable ? "Read only  /  save a copy"w :
            maps && !b.layer && b.file.image.surface.links ? "Base color + linked maps   /   Surface to review targets"w :
            b.draft ? "Local draft saved  /  File > Open local draft  /  Ctrl+S to name"w :
            "Saved  /  Ctrl+Tab for the vector studio"w;
        Label hint,status;
        keyboardOverlay(hint);
        describeTarget(status);
        const reserve=width<880?165f:318f;
        if (width>=880 && !finding)
        {
            status.add("     Rev "w);status.number(b.file.image.revision);
            status.add("     "w);status.number(cast(uint)(scale*dpi/96*100/(b.repeatView==1?3:1)+.5));status.add("%"w);
        }
        const divide=width-(finding?165f:reserve);
        label(Box(11,height-27,divide,height),hint.used?hint.value:info,report.length&&!finding?accent:teal);
        label(Box(divide,height-27,width,height),status.value,muted,true);
        target = null; paint = null; regular = key = null;
    }
}
