// SPDX-License-Identifier: 0BSD
module studio.platform.viewset;

import studio.curves : Stroke;
import studio.document : Writer;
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

private void positions(ref Writer w, Page page, ref const GuideLayout layout)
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

// Render the complete set before creating a single new destination. A
// drawing can include blank views, which keep their transparent margins.
bool saveViewSet(const(wchar)* path, const(Stroke)[] items, Page page, ref const GuideLayout layout)
{
    const count = layout.figures.columns;
    if (!page.valid() || !layout.valid() || page.width < count) return false;
    char[2048] metadata;
    char[512] settings;
    auto json = Writer(metadata[]);
    auto guides = Writer(settings[]);
    positions(json,page,layout);
    if (json.failed || !writeLayout(guides,layout)) return false;
    Member[6] files;
    Block[4] pixels;
    scope(exit) foreach (ref b; pixels) b.free();
    foreach (i; 0 .. count)
    {
        if (!renderViewColumn(pixels[i],items,page,layout.figures.columnBounds(page,i))) return false;
        files[i] = Member(images[i],pixels[i].bytes);
    }
    files[count] = Member("Views.json",metadata[0..json.used]);
    files[count+1] = Member("Layout.gasguides",settings[0..guides.used]);
    return archive(path,files[0..count+2]);
}
