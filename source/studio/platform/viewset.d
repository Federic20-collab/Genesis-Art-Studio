// SPDX-License-Identifier: 0BSD
module studio.platform.viewset;

import studio.curves : Stroke;
import studio.document : Writer, studioVersion;
import core.sys.windows.wincrypt : HCRYPTPROV, HCRYPTHASH, PROV_RSA_AES, CRYPT_VERIFYCONTEXT,
    ALG_CLASS_HASH, ALG_TYPE_ANY, HP_HASHVAL, CryptAcquireContextW, CryptReleaseContext,
    CryptCreateHash, CryptHashData, CryptGetHashParam, CryptDestroyHash;
import studio.platform.files : Block, writeFile;
import studio.platform.png : renderViewColumn;
import studio.platform.swatchfile : GuideLayout, writeLayout;
import studio.view : Page;

// PNG already compresses the image data. Store each file directly. Names
// are fixed ASCII basenames, never local paths or user-entered labels.
private immutable string[4] images = ["Front.png","Side.png","Back.png","Three-quarter.png"];

private uint[256] makeTable()
{
    uint[256] table;
    foreach (i, ref entry; table)
    {
        uint value = cast(uint)i;
        foreach (n; 0 .. 8) value = (value >> 1) ^ ((value & 1) ? 0xedb88320u : 0u);
        entry = value;
    }
    return table;
}

private uint crc32(const(char)[] data)
{
    static immutable table = makeTable();
    uint crc = uint.max;
    foreach (c; data) crc = (crc >> 8) ^ table[(crc ^ c) & 255];
    return ~crc;
}

private struct Member
{
    string name;
    const(char)[] data;
    uint offset, checksum;
}

private void word(ref Writer w, uint value)
{
    w.put(cast(char)value);
    w.put(cast(char)(value>>8));
}

private void dword(ref Writer w, uint value)
{
    word(w,value);
    word(w,value>>16);
}

private void header(ref Writer w, ref const Member m, bool directory)
{
    dword(w,directory ? 0x02014b50 : 0x04034b50);
    if (directory) word(w,20);
    word(w,20);
    word(w,0); // flags
    word(w,0); // stored
    word(w,0);
    word(w,33); // fixed 1980-01-01 timestamp for reproducible exports
    dword(w,m.checksum);
    dword(w,cast(uint)m.data.length);
    dword(w,cast(uint)m.data.length);
    word(w,cast(uint)m.name.length);
    word(w,0);
    if (directory)
    {
        word(w,0); word(w,0); word(w,0);
        dword(w,0);
        dword(w,m.offset);
    }
    w.add(m.name);
}

private bool archive(const(wchar)* path, Member[] files)
{
    size_t size = 22;
    foreach (ref m; files) size += 76+2*m.name.length+m.data.length;
    Block zip;
    if (size > 64*1024*1024 || !zip.allocate(size)) return false;
    scope(exit) zip.free();
    auto w = Writer(zip.bytes);
    foreach (ref m; files)
    {
        m.offset = cast(uint)w.used;
        m.checksum = crc32(m.data);
        header(w,m,false);
        if (w.failed || m.data.length > size-w.used) return false;
        zip.bytes[w.used..w.used+m.data.length] = m.data[];
        w.used += m.data.length;
    }
    const start = cast(uint)w.used;
    foreach (ref m; files) header(w,m,true);
    const length = cast(uint)w.used-start;
    dword(w,0x06054b50);
    word(w,0); word(w,0);
    word(w,cast(uint)files.length); word(w,cast(uint)files.length);
    dword(w,length); dword(w,start);
    word(w,0);
    return !w.failed && w.used == size && writeFile(path,zip.bytes,false);
}

// Hash the same in-memory bytes that will be written into the archive.
// A verification context needs no user key store. Only fixed basenames
// and build information are included, even for an unsaved document.
private bool digest(ref Writer w, HCRYPTPROV provider, const(char)[] data)
{
    enum sha256 = ALG_CLASS_HASH | ALG_TYPE_ANY | 12; // CALG_SHA_256
    HCRYPTHASH hash;
    if (data.length > uint.max || !CryptCreateHash(provider,sha256,0,0,&hash)) return false;
    scope(exit) CryptDestroyHash(hash);
    ubyte[32] result;
    uint size = result.length;
    if (!CryptHashData(hash,cast(ubyte*)data.ptr,cast(uint)data.length,0) ||
        !CryptGetHashParam(hash,HP_HASHVAL,result.ptr,&size,0) || size != result.length)
        return false;
    enum digits = "0123456789abcdef";
    foreach (b; result)
    {
        w.put(digits[b >> 4]);
        w.put(digits[b & 15]);
    }
    return !w.failed;
}

private bool savePackage(const(wchar)* path, ref Member[10] files, size_t count, bool planes)
{
    if (count >= files.length) return false;
    HCRYPTPROV provider;
    if (!CryptAcquireContextW(&provider,null,null,PROV_RSA_AES,CRYPT_VERIFYCONTEXT)) return false;
    scope(exit) CryptReleaseContext(provider,0);
    char[2048] record;
    auto w = Writer(record[]);
    w.add("{\n  \"version\":1,\"generator\":\"Genesis Art Studio\",\"generatorVersion\":\"");
    w.add(studioVersion);
    w.add("\",\n  \"kind\":\""); w.add(planes ? "reference-planes" : "figure-views");
    w.add("\",\"artworkLicense\":\"NOASSERTION\",\n  \"files\":[\n");
    foreach (i, ref m; files[0..count])
    {
        if (i) w.add(",\n");
        w.add("    {\"file\":\""); w.add(m.name);
        w.add("\",\"bytes\":"); w.number(cast(uint)m.data.length);
        w.add(",\"sha256\":\"");
        if (!digest(w,provider,m.data)) return false;
        w.add("\"}");
    }
    w.add("\n  ]\n}\n");
    if (w.failed) return false;
    files[count] = Member("Origin.json",record[0..w.used]);
    return archive(path,files[0..count+1]);
}

struct PlaneScale
{
    uint millimeters = 1000;

    static PlaneScale parse(const(wchar)[] input) nothrow
    {
        if (input.length > 6) return PlaneScale(0);
        uint height;
        foreach (c; input)
        {
            if (c < '0' || c > '9') return PlaneScale(0);
            height = height*10+c-'0';
        }
        return PlaneScale(height);
    }

    bool valid() const nothrow { return millimeters > 0 && millimeters <= 999999; }

    // Guide percentages start at the crown. Modeling measurements start
    // at the ground. Keep hundredths of a millimeter until the final division.
    uint hundredths(int percent) const nothrow { return millimeters*(100-percent); }
    double meters() const { return millimeters/1000.0; }
    double metersPerPixel(Page page, ref const GuideLayout layout) const
    {
        const g = layout.figures;
        return meters()/(g.level(page,g.halves)-g.level(page,0));
    }
}

private double modelFaceHeight(Page page, ref const GuideLayout layout, PlaneScale scale, int index)
{
    const g = layout.figures;
    return (g.level(page,g.halves)-layout.face.level(page,g,index))*scale.metersPerPixel(page,layout);
}

// Append a sibling to the body landmarks. The caller closes the last set.
private void facePositions(ref Writer w, Page page, ref const GuideLayout layout, const(PlaneScale)* scale)
{
    if (!layout.showFace) return;
    w.add("},\"face\":{");
    foreach (i,key; ["eyes","nose","mouth"])
    {
        if (i) w.put(',');
        w.put('"'); w.add(key); w.add("\":");
        const index = cast(int)i;
        w.decimal(scale ? modelFaceHeight(page,layout,*scale,index) :
                          layout.face.level(page,layout.figures,index));
    }
    const axis = layout.figures.axis(page,0);
    const unit = scale ? scale.metersPerPixel(page,layout) : 1.0;
    w.add("},\"eyeCenters\":{\"spacingPercent\":"); w.number(layout.face.spacing);
    foreach (right; [false,true])
    {
        const x = layout.face.eyeX(page,layout.figures,right);
        w.add(right ? ",\"rightX\":" : ",\"leftX\":");
        w.decimal(scale ? (x-axis)*unit : x);
    }
}

private void positions(ref Writer w, Page page, ref const GuideLayout layout, bool planes, PlaneScale scale)
{
    const g = layout.figures;
    w.add("{\n  \"version\":1,\n  \"width\":"); w.number(page.width);
    w.add(",\"height\":"); w.number(page.height);
    w.add(",\n  \"topY\":"); w.decimal(g.level(page,0));
    w.add(",\"groundY\":"); w.decimal(g.level(page,g.halves));
    w.add(",\n  \"landmarks\":{");
    foreach (i,key; ["shoulders","waist","hips","knees"])
    {
        if (i) w.put(',');
        w.put('"'); w.add(key); w.add("\":");
        w.decimal(layout.landmarks.level(page,g,cast(int)i));
    }
    facePositions(w,page,layout,null);
    if (planes)
    {
        w.add("},\n  \"model\":{\"unit\":\"m\",\"up\":\"Y\",\"heightMM\":");
        w.number(scale.millimeters);
        w.add(",\"metersPerPixel\":"); w.decimal(scale.metersPerPixel(page,layout));
        w.add(",\"ground\":0,\"crown\":"); w.decimal(scale.meters());
        w.add(",\"landmarks\":{");
        foreach (i,key; ["shoulders","waist","hips","knees"])
        {
            if (i) w.put(',');
            w.put('"'); w.add(key); w.add("\":");
            w.decimal(scale.hundredths(layout.landmarks.percent[i])/100000.0);
        }
        facePositions(w,page,layout,&scale);
        w.put('}');
    }
    w.add("},\n  \"views\":[\n");
    foreach (i; 0 .. g.columns)
    {
        const part = g.columnBounds(page,i);
        if (i) w.add(",\n");
        w.add("    {\"file\":\""); w.add(images[i]);
        w.add("\",\"x\":"); w.number(part.x);
        w.add(",\"y\":0,\"width\":"); w.number(part.width);
        w.add(",\"height\":"); w.number(part.height);
        w.add(",\"axisX\":"); w.decimal(g.axis(page,i)-part.x);
        w.put('}');
    }
    w.add("\n  ]\n}\n");
}

// OBJ uses Y up, with the front facing +Z. One shared pixel scale puts
// the ground at zero and the crown at the chosen height. Use crop edges
// and fractional guide axes so uneven column widths never shift a center.
private void referencePlanes(ref Writer obj, ref Writer mtl, Page page, ref const GuideLayout layout,
                             PlaneScale scale)
{
    enum diagonal = 0.7071067811865475244;
    static immutable double[4] nx = [0,1,0,diagonal];
    static immutable double[4] nz = [1,0,-1,diagonal];
    const g = layout.figures;
    const ground = g.level(page,g.halves);
    const unit = scale.metersPerPixel(page,layout);
    const distance = scale.meters()*0.5+page.width*unit/(2*g.columns);
    obj.add("# Genesis Art Studio reference planes in meters\n# Ground Y = 0, crown Y = ");
    obj.decimal(scale.meters()); obj.put('\n');
    obj.add("mtllib References.mtl\nvt 0 0\nvt 1 0\nvt 1 1\nvt 0 1\n");
    foreach (i; 0 .. g.columns)
    {
        const part = g.columnBounds(page,i);
        const center = g.axis(page,i)-part.x;
        const name = images[i][0..$-4];
        mtl.add("newmtl "); mtl.add(name);
        mtl.add("\nKd 1 1 1\nKs 0 0 0\nillum 1\nmap_Kd "); mtl.add(images[i]);
        mtl.add("\nmap_d "); mtl.add(images[i]); mtl.put('\n');
        obj.add("\no "); obj.add(name); obj.put('\n');
        foreach (j; 0 .. 4)
        {
            const x = ((j == 0 || j == 3 ? 0 : part.width)-center)*unit;
            const y = (ground-(j < 2 ? page.height : 0))*unit;
            obj.add("v "); obj.decimal(nz[i]*x-nx[i]*distance);
            obj.put(' '); obj.decimal(y);
            obj.put(' '); obj.decimal(-nx[i]*x-nz[i]*distance); obj.put('\n');
        }
        obj.add("usemtl "); obj.add(name); obj.add("\ns off\nf");
        foreach (j; 1 .. 5)
        {
            obj.put(' '); obj.number(4*i+j);
            obj.put('/'); obj.number(j);
        }
        obj.put('\n');
    }
}

// Separate wire objects let the modeler import the guides without the
// artwork, or hide just one height. Each cross shares its center vertex.
private void referenceLevels(ref Writer w, Page page, ref const GuideLayout layout, PlaneScale scale)
{
    static immutable string[9] names = ["Crown","Shoulders","Waist","Hips","Knees","Ground",
                                        "Eyes","Nose","Mouth"];
    const unit = scale.metersPerPixel(page,layout);
    const bodyRadius = unit*page.width/(2*layout.figures.columns);
    w.add("# Genesis Art Studio reference levels in meters, Y up\n");
    foreach (i, name; names)
    {
        if (i >= 6 && !layout.showFace) break;
        const index = cast(int)i-6;
        const radius = i < 6 ? bodyRadius : unit*layout.face.radius(page,layout.figures,index);
        const height = i == 0 ? scale.meters() : i == 5 ? 0.0 :
            i >= 6 ? modelFaceHeight(page,layout,scale,index) :
            scale.hundredths(layout.landmarks.percent[i-1])/100000.0;
        w.add("\no "); w.add(name); w.put('\n');
        foreach (p; 0 .. 5)
        {
            w.add("v "); w.decimal(p == 1 ? -radius : p == 2 ? radius : 0);
            w.put(' '); w.decimal(height);
            w.put(' '); w.decimal(p == 3 ? -radius : p == 4 ? radius : 0); w.put('\n');
        }
        const start = cast(uint)(5*i+1);
        foreach (k; 1 .. 5)
        {
            w.add("l "); w.number(start); w.put(' '); w.number(start+k); w.put('\n');
        }
    }
}

// Render the complete set before creating a single new destination. A
// drawing can include blank views, which keep their transparent margins.
bool saveViewSet(const(wchar)* path, const(Stroke)[] items, Page page, ref const GuideLayout layout,
                 bool planes = false, PlaneScale scale = PlaneScale.init)
{
    const count = layout.figures.columns;
    if (!page.valid() || !layout.valid() || page.width < count || (planes && !scale.valid())) return false;
    char[2048] metadata;
    char[512] settings;
    auto json = Writer(metadata[]);
    auto guides = Writer(settings[]);
    positions(json,page,layout,planes,scale);
    if (json.failed || !writeLayout(guides,layout)) return false;
    Member[10] files;
    Block[4] pixels;
    scope(exit) foreach (ref b; pixels) b.free();
    foreach (i; 0 .. count)
    {
        if (!renderViewColumn(pixels[i],items,page,layout.figures.columnBounds(page,i))) return false;
        files[i] = Member(images[i],pixels[i].bytes);
    }
    files[count] = Member("Views.json",metadata[0..json.used]);
    files[count+1] = Member("Layout.gasguides",settings[0..guides.used]);
    if (!planes) return savePackage(path,files,count+2,false);
    char[4096] geometry;
    char[1024] materials;
    auto obj = Writer(geometry[]);
    auto mtl = Writer(materials[]);
    referencePlanes(obj,mtl,page,layout,scale);
    if (obj.failed || mtl.failed) return false;
    files[count+2] = Member("References.obj",geometry[0..obj.used]);
    files[count+3] = Member("References.mtl",materials[0..mtl.used]);
    char[4096] coordinates;
    auto levels = Writer(coordinates[]);
    referenceLevels(levels,page,layout,scale);
    if (levels.failed) return false;
    files[count+4] = Member("Landmarks.obj",coordinates[0..levels.used]);
    return savePackage(path,files,count+5,true);
}
