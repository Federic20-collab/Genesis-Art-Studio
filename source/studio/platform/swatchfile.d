// SPDX-License-Identifier: 0BSD
module studio.platform.swatchfile;

import core.sys.windows.winbase;
import core.sys.windows.winerror : ERROR_FILE_NOT_FOUND;
import core.sys.windows.winnt;
import studio.curves;
import studio.brushes;
import studio.transform : LimbMode, LimbReference, LimbWarp, limbScope;
import studio.pose : pivotJoint, Pose, jointKeys, jointCount, poseUnit, FootAction, footKeys;
import studio.pencil : Stabilizer;
import studio.view : Point, FigureGuides, Landmarks, FaceGuides;
import studio.presets;
import studio.layers : LayerStack, Placement, maxVariantFolders;
import studio.platform.files;
import studio.document : Reader, Writer, profiles;

// A named combination is a list of explicit layer choices. Save only
// folders that are shown, eligible and already displaying one alternative.
enum variantFileLimit = 512 * maxVariantFolders;
struct VariantPreset
{
    uint[maxVariantFolders] ids;
    int count;
    const(uint)[] choices() const { return ids[0..count]; }

    static VariantPreset capture(ref const LayerStack stack, const(Stroke)[] items)
    {
        VariantPreset result;
        foreach (ref row; stack.rows[0..stack.count])
            if (stack.variantStatus(row.id,items) == Placement.unchanged)
                result.ids[result.count++] = row.id;
        return result;
    }

    bool save(const(wchar)* path, ref const LayerStack stack, const(Stroke)[] items) const
    {
        if (count < 1 || count > maxVariantFolders || this != capture(stack,items)) return false;
        return saveChoices(path,stack,items);
    }

    // Save only the explicit choices of the comparison. Recapturing the
    // stack would include unrelated folders that happen to show one base.
    bool saveChoices(const(wchar)* path, ref const LayerStack stack, const(Stroke)[] items) const
    {
        if (count < 1 || count > maxVariantFolders ||
            stack.variantPlan(items,choices()) != Placement.unchanged) return false;
        char[variantFileLimit] text;
        auto w = Writer(text[]);
        w.add("GenesisArtStudioVariants 1\nchoices "); w.number(count); w.put('\n');
        foreach (id; choices())
        {
            const row = &stack.rows[stack.find(id)];
            w.add("base "); w.number(id);
            w.add(" \""); w.name(row.folderLabel());
            w.add("\" \""); w.name(row.label()); w.add("\"\n");
        }
        return !w.failed && writeFile(path,text[0..w.used]);
    }

    // IDs survive reordering. Both names must still match, since another
    // drawing or a replacement layer could reuse the same numeric ID.
    bool parse(const(char)[] bytes, ref const LayerStack stack)
    {
        if (bytes.length > variantFileLimit) return false;
        auto r = Reader(bytes);
        if (!r.take("GenesisArtStudioVariants") || !r.take("1") || !r.take("choices")) return false;
        VariantPreset next;
        next.count = r.number(maxVariantFolders);
        if (r.failed || !next.count) return false;
        foreach (i; 0 .. next.count)
        {
            if (!r.take("base")) return false;
            const id = r.number(uint.max-1);
            const rank = stack.find(id);
            ObjectName folder = 0, name = 0;
            if (r.failed || rank < 0 || !r.name(folder) || !r.name(name)) return false;
            const row = &stack.rows[rank];
            if (row.clipped || row.folder != folder || row.name != name) return false;
            foreach (prior; next.ids[0..i])
                if (stack.rows[stack.find(prior)].folder == folder) return false;
            next.ids[i] = id;
        }
        r.skip();
        if (r.failed || r.pos != bytes.length) return false;
        this = next;
        return true;
    }

    // A comparison can outlive a rename, a deletion or a Live edit. The
    // captured layer names remain authoritative even if the preset file moves.
    bool matches(ref const LayerStack snapshot, ref const LayerStack current) const
    {
        if (count < 1 || count > maxVariantFolders) return false;
        foreach (id; choices())
        {
            const a = snapshot.find(id), b = current.find(id);
            if (a < 0 || b < 0 || snapshot.rows[a].folder != current.rows[b].folder ||
                snapshot.rows[a].name != current.rows[b].name) return false;
        }
        return true;
    }

    bool load(const(wchar)* path, ref const LayerStack stack)
    {
        Block data;
        if (!readProject(path,data)) return false;
        scope(exit) data.free();
        return parse(data.bytes,stack);
    }
}

// A named layout is portable across canvases. No page size, drawing data,
// computer-specific path or current zoom is part of the preset.
struct GuideLayout
{
    FigureGuides figures;
    Landmarks landmarks;
    bool showMarks;
    FaceGuides face;
    bool showFace;
    Pose pose;

    bool valid() const { return figures.valid() && landmarks.valid() && face.valid() && pose.valid(); }
}

bool saveLayout(const(wchar)* path, ref const GuideLayout layout)
{
    char[2048] text;
    auto w = Writer(text[]);
    return writeLayout(w,layout) && writeFile(path,text[0..w.used]);
}

bool writeLayout(ref Writer w, ref const GuideLayout layout)
{
    if (!layout.valid()) return false;
    // Retain byte compatibility when the extra fields carry no information.
    const extended = layout.pose.present || layout.showFace || layout.face != FaceGuides.init;
    const customGap = layout.pose.present || layout.face.spacing != FaceGuides.init.spacing;
    w.add("GenesisArtStudioGuides ");
    const base = layout.pose.headGuide.pitch ? 10 : layout.pose.headGuide.features.present ? 9 :
        layout.pose.headGuide.present ? 8 :
        layout.pose.forms.view.custom ? 7 : layout.pose.forms.present ? 6 :
        layout.pose.ground.present ? 5 : layout.pose.present ? 4 : customGap ? 3 : extended ? 2 : 1;
    const grip = &layout.pose.palms.bases.fingers.thumbs.shape.grip;
    const shoes = &layout.pose.ground.shoes;
    if (grip.present || shoes.present)
    {
        w.add("17\ncontacts ");
        w.number((grip.present ? 1 : 0)+(shoes.present ? 2 : 0));
        w.add("\nlayout ");
    }
    w.number(layout.pose.palms.bases.fingers.thumbs.shape.present ? 16 :
             layout.pose.palms.bases.fingers.thumbs.present ? 15 :
             layout.pose.palms.bases.fingers.bends.present ? 14 : layout.pose.palms.bases.fingers.present ? 13 :
             layout.pose.palms.bases.present ? 12 :
             layout.pose.palms.present ? 11 : base);
    if (layout.pose.palms.present) { w.add("\nbase "); w.number(base); }
    w.add("\ncolumns "); w.number(layout.figures.columns);
    w.add("\nhalfHeads "); w.number(layout.figures.halves);
    w.add("\nmargin "); w.number(layout.figures.margin);
    w.add("\ndivisions "); w.number(layout.figures.subdivisions);
    w.add("\nlandmarks "); w.number(layout.showMarks);
    w.add("\nshoulders "); w.number(layout.landmarks.percent[0]);
    w.add("\nwaist "); w.number(layout.landmarks.percent[1]);
    w.add("\nhips "); w.number(layout.landmarks.percent[2]);
    w.add("\nknees "); w.number(layout.landmarks.percent[3]);
    if (extended)
    {
        w.add("\nface "); w.number(layout.showFace);
        w.add("\neyes "); w.number(layout.face.percent[0]);
        w.add("\nnose "); w.number(layout.face.percent[1]);
        w.add("\nmouth "); w.number(layout.face.percent[2]);
        if (customGap) { w.add("\nspacing "); w.number(layout.face.spacing); }
    }
    if (layout.pose.present)
    {
        w.add("\npose "); w.number(jointCount);
        foreach (i, ref p; layout.pose.joints)
        {
            w.put('\n'); w.add(jointKeys[i]);
            w.put(' '); w.number(p.x); w.put(' '); w.number(p.y);
        }
        if (layout.pose.forms.present || layout.pose.headGuide.present) { w.add("\nfeet "); w.number(layout.pose.ground.present); }
        if (layout.pose.ground.present)
        {
            w.add("\nfloor "); w.number(layout.pose.ground.floor);
            foreach (i, ref p; layout.pose.ground.marks)
            {
                w.put('\n'); w.add(footKeys[FootAction.leftHeel+i]);
                w.put(' '); w.number(p.x); w.put(' '); w.number(p.y);
            }
        }
        if (layout.pose.headGuide.present) { w.add("\nforms "); w.number(layout.pose.forms.present); }
        if (layout.pose.forms.present)
        {
            layout.pose.forms.writeTo(w,'\n');
            if (layout.pose.headGuide.present) { w.add("\ncustom "); w.number(layout.pose.forms.view.custom); }
            if (layout.pose.forms.view.custom) layout.pose.forms.view.writeTo(w,'\n');
        }
        if (layout.pose.headGuide.present) layout.pose.headGuide.writeTo(w,'\n');
        if (layout.pose.palms.present) layout.pose.palms.writeTo(w,'\n');
        if (layout.pose.palms.bases.present) layout.pose.palms.bases.writeTo(w,'\n');
        if (layout.pose.palms.bases.fingers.present) layout.pose.palms.bases.fingers.writeTo(w,'\n');
        if (layout.pose.palms.bases.fingers.bends.present) layout.pose.palms.bases.fingers.bends.writeTo(w,'\n');
        if (layout.pose.palms.bases.fingers.thumbs.present) layout.pose.palms.bases.fingers.thumbs.writeTo(w,'\n');
        if (layout.pose.palms.bases.fingers.thumbs.shape.present) layout.pose.palms.bases.fingers.thumbs.shape.writeTo(w,'\n');
        if (grip.present) grip.writeTo(w,'\n');
        if (shoes.present) shoes.writeTo(w,'\n');
    }
    w.put('\n');
    return !w.failed;
}

bool parseLayout(const(char)[] bytes, ref GuideLayout result)
{
    if (bytes.length > 2048) return false;
    auto r = Reader(bytes);
    if (!r.take("GenesisArtStudioGuides")) return false;
    auto word = r.token();
    uint contacts;
    if (word.length == 2 && word[0] == '1' && word[1] == '7')
    {
        if (!r.take("contacts")) return false;
        contacts = r.number(3);
        if (!contacts || !r.take("layout")) return false;
        word = r.token();
    }
    // Layout 15 adds thumbs to either straight or bent finger guides.
    const shape = word.length == 2 && word[0] == '1' && word[1] == '6';
    const thumbs = shape || (word.length == 2 && word[0] == '1' && word[1] == '5');
    const bends = word.length == 2 && word[0] == '1' && word[1] == '4';
    const fingers = thumbs || bends || (word.length == 2 && word[0] == '1' && word[1] == '3');
    const bases = fingers || (word.length == 2 && word[0] == '1' && word[1] == '2');
    const palms = bases || (word.length == 2 && word[0] == '1' && word[1] == '1');
    if (palms)
    {
        if (!r.take("base")) return false;
        word = r.token();
    }
    const schema = word.length == 1 && word[0] >= '1' && word[0] <= '9' ? word[0]-'0' :
                   word.length == 2 && word[0] == '1' && word[1] == '0' ? 10 : 0;
    if ((palms || contacts) && schema < 4) return false;
    if (!schema || (schema < 4 && bytes.length > 512)) return false;
    GuideLayout next;
    if (!r.take("columns")) return false;
    next.figures.columns = r.number(4);
    if (!r.take("halfHeads")) return false;
    next.figures.halves = r.number(24);
    if (!r.take("margin")) return false;
    next.figures.margin = r.number(25);
    if (!r.take("divisions")) return false;
    next.figures.subdivisions = r.number(1) != 0;
    if (!r.take("landmarks")) return false;
    next.showMarks = r.number(1) != 0;
    foreach (i,name; ["shoulders","waist","hips","knees"])
    {
        if (!r.take(name)) return false;
        next.landmarks.percent[i] = r.number(99);
    }
    if (schema >= 2)
    {
        if (!r.take("face")) return false;
        next.showFace = r.number(1) != 0;
        foreach (i,name; ["eyes","nose","mouth"])
        {
            if (!r.take(name)) return false;
            next.face.percent[i] = r.number(99);
        }
        if (schema >= 3)
        {
            if (!r.take("spacing")) return false;
            next.face.spacing = r.number(99);
        }
    }
    if (schema >= 4)
    {
        if (!r.take("pose") || r.number(jointCount) != jointCount) return false;
        next.pose.present = true;
        foreach (i, ref p; next.pose.joints)
        {
            if (!r.take(jointKeys[i])) return false;
            p.x = r.number(poseUnit); p.y = r.number(poseUnit);
        }
        if (schema >= 6 && !r.take("feet")) return false;
        if (schema == 5 || (schema >= 6 && r.number(1)))
        {
            if (!r.take("floor")) return false;
            next.pose.ground.present = true;
            next.pose.ground.floor = r.number(poseUnit);
            foreach (i, ref p; next.pose.ground.marks)
            {
                if (!r.take(footKeys[FootAction.leftHeel+i])) return false;
                p.x = r.number(poseUnit); p.y = r.number(poseUnit);
            }
        }
        const head = schema >= 8;
        if (head && !r.take("forms")) return false;
        if (schema >= 6 && (!head || r.number(1)))
        {
            if (!next.pose.forms.readFrom(r) || (head && !r.take("custom"))) return false;
            if ((head ? r.number(1) != 0 : schema == 7) &&
                (!next.pose.forms.view.readFrom(r) || !next.pose.forms.view.custom)) return false;
        }
        if (head && !next.pose.headGuide.readFrom(r)) return false;
        if (schema == 9 && !next.pose.headGuide.readFeatures(r)) return false;
        if (schema == 10 && !next.pose.headGuide.readPitch(r)) return false;
        if (palms && !next.pose.palms.readFrom(r)) return false;
        if (bases && !next.pose.palms.bases.readFrom(r)) return false;
        if (fingers && !next.pose.palms.bases.fingers.readFrom(r)) return false;
        auto probe = r;
        if ((bends || (thumbs && probe.take("finger-bends"))) &&
            !next.pose.palms.bases.fingers.bends.readFrom(r)) return false;
        if (thumbs && !next.pose.palms.bases.fingers.thumbs.readFrom(r)) return false;
        if (shape && !next.pose.palms.bases.fingers.thumbs.shape.readFrom(r)) return false;
        if ((contacts & 1) && (!shape || !next.pose.palms.bases.fingers.thumbs.shape.grip.readFrom(r))) return false;
        if ((contacts & 2) && (!next.pose.ground.present || !next.pose.ground.shoes.readFrom(r))) return false;
    }
    r.skip();
    if (r.failed || r.pos != bytes.length || !next.valid()) return false;
    result = next;
    return true;
}

bool loadLayout(const(wchar)* path, ref GuideLayout result)
{
    Block data;
    if (!readProject(path,data)) return false;
    scope(exit) data.free();
    return parseLayout(data.bytes,result);
}

// Store references only. The canonical drawing checksum detects stale
// input. It is a consistency check, never a trust or authorization token.
private bool sourceStamp(const(Stroke)[] items, ref const LayerStack layers, out uint stamp)
{
    import studio.document : serialize;
    Block bytes;
    if (!bytes.allocate(maxInput)) return false;
    scope(exit) bytes.free();
    auto w = Writer(bytes.bytes);
    LayerStack stack = layers;
    if (!serialize(w,items,stack) || w.failed) return false;
    stamp = 2166136261u;
    foreach (ubyte b; cast(ubyte[])bytes.bytes[0 .. w.used]) stamp = (stamp ^ b)*16777619u;
    return true;
}

bool parseBinding(const(char)[] bytes, const(Stroke)[] items, ref const LayerStack layers, ref LimbReference result)
{
    if (bytes.length > 16384) return false;
    auto r = Reader(bytes);
    if (!r.take("GenesisArtStudioBinding") || r.number(1) != 1 || !r.take("source")) return false;
    const saved = r.number(uint.max);
    uint stamp;
    if (!sourceStamp(items,layers,stamp) || stamp != saved || !r.take("frame")) return false;
    LimbReference next;
    next.joint = r.number(jointCount-1);
    next.mode = cast(LimbMode)r.number(LimbMode.max);
    next.transition = r.number(100);
    next.root = r.point();
    next.tip = r.point();
    LimbWarp check;
    if (!pivotJoint(next.joint) || !check.configure(layers.page,next.root,next.tip,next.root,next.tip,next.mode,next.transition) ||
        !r.take("paths")) return false;
    const n = r.number(maxCurves);
    if (!n || n > items.length) return false;
    ObjectIndex index;
    index.build(items);
    foreach (i; 0 .. n)
    {
        const id = r.number(uint.max-1);
        if (!id || !next.parts.add(index.find(id))) return false;
    }
    r.skip();
    if (r.failed || r.pos != bytes.length || !limbScope(items,next.parts)) return false;
    result = next;
    return true;
}

bool loadBinding(const(wchar)* path, const(Stroke)[] items, ref const LayerStack layers, ref LimbReference frame)
{
    Block bytes;
    if (!readProject(path,bytes)) return false;
    scope(exit) bytes.free();
    return parseBinding(bytes.bytes,items,layers,frame);
}

bool saveBinding(const(wchar)* path, const(Stroke)[] items, ref const LayerStack layers, ref const LimbReference frame)
{
    uint stamp;
    if (!sourceStamp(items,layers,stamp) || !limbScope(items,frame.parts)) return false;
    char[16384] bytes = void;
    auto w = Writer(bytes[]);
    w.add("GenesisArtStudioBinding 1\nsource "); w.number(stamp);
    w.add("\nframe "); w.number(frame.joint); w.put(' '); w.number(frame.mode); w.put(' '); w.number(frame.transition);
    w.point(frame.root); w.point(frame.tip);
    w.add("\npaths "); w.number(frame.parts.count);
    foreach (i, ref item; items) if (frame.parts.has(cast(int)i)) { w.put(' '); w.number(item.id); }
    w.put('\n');
    LimbReference verified;
    return !w.failed && parseBinding(bytes[0 .. w.used],items,layers,verified) && verified == frame &&
           writeFile(path,bytes[0 .. w.used]);
}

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
        w.put(' '); w.lineWidth(b.width); w.put(' '); w.add(profiles[b.taper]);
        w.put(' '); w.color(b.rgb); w.put(' '); w.number(b.opacity);
        w.put(' '); w.add(steadyKeys[b.steady]);
        foreach (level; b.pressure.levels) { w.put(' '); w.number(level); }
    }
    if (!book.extended()) return;
    w.add(" extended");
    foreach (ref b; book.slots)
    {
        if (b.title[0]) { w.add(" name \""); w.name(b.caption()); w.add("\" "); }
        else w.add(" none ");
        w.envelope(b.dynamics);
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
    if (bytes.length > 4096) return false;
    auto r = Reader(bytes);
    if (!r.take("GenesisArtStudioBrushes")) return false;
    const form = r.token();
    if ((form != "1" && form != "2" && form != "3") || !r.take("brushes")) return false;
    BrushBook book;
    foreach (ref b; book.slots)
    {
        b.width = r.lineWidth(form != "1");
        const taper = choice!profiles(r);
        if (taper < 0 || !r.rgb(b.rgb)) return false;
        b.taper = cast(Profile)taper;
        b.opacity = r.number(100);
        const steady = choice!steadyKeys(r);
        if (steady < 0 || (steady == Stabilizer.adaptive && form != "3")) return false;
        b.steady = cast(Stabilizer)steady;
        foreach (ref level; b.pressure.levels) level = cast(ubyte)r.number(100);
        if (r.failed || !b.valid()) return false;
    }
    if (form == "3")
    {
        if (!r.take("extended")) return false;
        foreach (ref b; book.slots)
        {
            const tag = r.token();
            if (tag == "name") { if (!r.name(b.title)) return false; }
            else if (tag != "none") return false;
            if (!r.envelope(b.dynamics) || !b.valid()) return false;
        }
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
        if (!copy.allocate(4096)) return false;
        auto w = Writer(copy.bytes);
        static if (is(Page == BrushBook))
        {
            bool halves;
            foreach (ref slot; next.slots)
                if (slot.width != cast(int)slot.width) halves = true;
            w.add(next.extended() ? "GenesisArtStudioBrushes 3\n" : halves ? "GenesisArtStudioBrushes 2\n" : header);
        }
        else w.add(header);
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
