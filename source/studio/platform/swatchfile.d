// SPDX-License-Identifier: 0BSD
module studio.platform.swatchfile;

import core.sys.windows.winbase;
import core.sys.windows.winerror : ERROR_FILE_NOT_FOUND;
import core.sys.windows.winnt;
import studio.curves;
import studio.brushes;
import studio.pencil : Stabilizer;
import studio.view : Point;
import studio.presets;
import studio.platform.files;
import studio.document : Reader, Writer, profiles;

// The same bounded payload is used for local persistence and Live inspection.
void writePalette(ref Writer w, ref const PalettePage page)
{
    w.add("colors");
    foreach (rgb; page.colors) { w.put(' '); w.color(rgb); }
    foreach (ref p; page.ramps)
    {
        w.add(p.gradient.kind == FillKind.radial ? " radial " : " linear ");
        w.stopsOf(p.gradient,p.first);
    }
}

bool parsePalette(const(char)[] bytes, ref PalettePage result)
{
    if (bytes.length > 2048) return false;
    auto r = Reader(bytes);
    if (!r.take("GenesisArtStudioPalette") || !r.take("1") || !r.take("colors")) return false;
    PalettePage page;
    foreach (ref rgb; page.colors) if (!r.rgb(rgb)) return false;
    foreach (ref p; page.ramps)
    {
        const pos = r.pos;
        FillKind mode = FillKind.linear;
        if (!r.take("linear"))
        {
            r.pos = pos;
            if (!r.take("radial")) return false;
            mode = FillKind.radial;
        }
        p.gradient = Gradient(mode,0,Point(0,0),Point(0,1));
        if (!r.readStops(p.gradient,p.first,false)) return false;
    }
    r.skip();
    if (r.failed || r.pos != bytes.length || !page.valid()) return false;
    result = page;
    return true;
}

void writeBrushes(ref Writer w, ref const BrushBook book)
{
    w.add("brushes");
    foreach (ref b; book.slots)
    {
        w.put(' '); w.number(b.width); w.put(' '); w.add(profiles[b.taper]);
        w.put(' '); w.color(b.rgb); w.put(' '); w.number(b.opacity);
        w.put(' '); w.add(steadyKeys[b.steady]);
        foreach (level; b.pressure.levels) { w.put(' '); w.number(level); }
    }
}

private int choice(alias labels)(ref Reader r)
{
    const pos = r.pos;
    foreach (i,label; labels)
    {
        r.pos = pos;
        if (r.take(label)) return cast(int)i;
    }
    return -1;
}

bool parseBrushes(const(char)[] bytes, ref BrushBook result)
{
    if (bytes.length > 2048) return false;
    auto r = Reader(bytes);
    if (!r.take("GenesisArtStudioBrushes") || !r.take("1") || !r.take("brushes")) return false;
    BrushBook book;
    foreach (ref b; book.slots)
    {
        b.width = r.number(maxWidth);
        const taper = choice!profiles(r);
        if (taper < 0 || !r.rgb(b.rgb)) return false;
        b.taper = cast(Profile)taper;
        b.opacity = r.number(100);
        const steady = choice!steadyKeys(r);
        if (steady < 0) return false;
        b.steady = cast(Stabilizer)steady;
        foreach (ref level; b.pressure.levels) level = cast(ubyte)r.number(100);
        if (r.failed || !b.valid()) return false;
    }
    r.skip();
    if (r.failed || r.pos != bytes.length) return false;
    result = book;
    return true;
}

alias SwatchFile = LibraryFile!(PalettePage, initialPalette, "Personal.gaspalette"w,
    "GenesisArtStudioPalette 1\n", parsePalette, writePalette);
alias BrushFile = LibraryFile!(BrushBook, starterBrushes, "Brushes.gasbrushes"w,
    "GenesisArtStudioBrushes 1\n", parseBrushes, writeBrushes);

// Separate paths and baselines. Both libraries use the same checked
// write and never replace a file that a different window has changed.
private struct LibraryFile(Page, Page defaults, wstring leaf, string header, alias decode, alias encode)
{
    private FilePath path = 0;
    private Block baseline;
    private bool ready;

    bool initialize(ref Page page)
    {
        FilePath file = 0;
        size_t n = GetEnvironmentVariableW("LOCALAPPDATA"w.ptr,file.ptr,file.length);
        if (n < 3 || n >= pathLimit-80 || file[1] != ':' || file[2] != '\\') return false;
        foreach (c; "\\Genesis Art Studio"w) file[n++] = c;
        CreateDirectoryW(file.ptr,null);
        const attrs = GetFileAttributesW(file.ptr);
        if (attrs == uint.max || !(attrs & FILE_ATTRIBUTE_DIRECTORY) || (attrs & FILE_ATTRIBUTE_REPARSE_POINT)) return false;
        file[n++] = '\\';
        foreach (c; leaf) file[n++] = c;
        return open(file[0..n],page);
    }

    void close()
    {
        baseline.free();
        ready = false;
    }

    bool open(const(wchar)[] file, ref Page page)
    {
        close();
        if (!file.length || file.length >= path.length-12) return false;
        foreach (i,c; file) path[i] = c;
        path[file.length] = 0;
        const attrs = GetFileAttributesW(path.ptr);
        if (attrs == uint.max)
        {
            if (GetLastError() != ERROR_FILE_NOT_FOUND) return false;
            page = defaults;
        }
        else
        {
            if ((attrs & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) ||
                !readProject(path.ptr,baseline)) return false;
            if (!decode(baseline.bytes,page)) { close(); return false; }
        }
        ready = true;
        return true;
    }

    // Reject unreadable files and stale windows. Update memory only after
    // re-parsing the serialized copy and replacing the exact previous file.
    bool save(ref const Page next)
    {
        if (!ready || !next.valid()) return false;
        Block copy;
        if (!copy.allocate(2048)) return false;
        auto w = Writer(copy.bytes);
        w.add(header);
        encode(w,next);
        w.put('\n');
        copy.bytes = copy.bytes[0..w.used];
        Page check;
        const exists = baseline.bytes.length != 0;
        if (w.failed || !decode(copy.bytes,check) || check != next ||
            !writeFile(path.ptr,copy.bytes,exists,exists ? &baseline : null))
        {
            copy.free();
            return false;
        }
        baseline.free();
        baseline = copy;
        return true;
    }
}
