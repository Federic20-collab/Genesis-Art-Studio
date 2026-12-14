// SPDX-License-Identifier: CC0-1.0
module studio.platform.swatchfile;

import core.sys.windows.winbase;
import core.sys.windows.winerror : ERROR_FILE_NOT_FOUND;
import core.sys.windows.winnt;
import studio.curves;
import studio.view : Point;
import studio.presets;
import studio.platform.files;
import studio.document : Reader, Writer;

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

struct SwatchFile
{
    private FilePath path = 0;
    private Block baseline;
    private bool ready;

    bool initialize(ref PalettePage page)
    {
        FilePath file = 0;
        size_t n = GetEnvironmentVariableW("LOCALAPPDATA"w.ptr,file.ptr,file.length);
        if (n < 3 || n >= pathLimit-80 || file[1] != ':' || file[2] != '\\') return false;
        foreach (c; "\\Genesis Art Studio"w) file[n++] = c;
        CreateDirectoryW(file.ptr,null);
        const attrs = GetFileAttributesW(file.ptr);
        if (attrs == uint.max || !(attrs & FILE_ATTRIBUTE_DIRECTORY) || (attrs & FILE_ATTRIBUTE_REPARSE_POINT)) return false;
        foreach (c; "\\Personal.gaspalette"w) file[n++] = c;
        return open(file[0..n],page);
    }

    void close()
    {
        baseline.free();
        ready = false;
    }

    bool open(const(wchar)[] file, ref PalettePage page)
    {
        close();
        if (!file.length || file.length >= path.length-12) return false;
        foreach (i,c; file) path[i] = c;
        path[file.length] = 0;
        const attrs = GetFileAttributesW(path.ptr);
        if (attrs == uint.max)
        {
            if (GetLastError() != ERROR_FILE_NOT_FOUND) return false;
            page = initialPalette;
        }
        else
        {
            if ((attrs & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) ||
                !readProject(path.ptr,baseline)) return false;
            if (!parsePalette(baseline.bytes,page)) { close(); return false; }
        }
        ready = true;
        return true;
    }

    // Reject unreadable files and stale windows. Update memory only after
    // re-parsing the serialized copy and replacing the exact previous file.
    bool save(ref const PalettePage next)
    {
        if (!ready || !next.valid()) return false;
        Block copy;
        if (!copy.allocate(2048)) return false;
        auto w = Writer(copy.bytes);
        w.add("GenesisArtStudioPalette 1\n");
        writePalette(w,next);
        w.put('\n');
        copy.bytes = copy.bytes[0..w.used];
        PalettePage check;
        const exists = baseline.bytes.length != 0;
        if (w.failed || !parsePalette(copy.bytes,check) || check != next ||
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
