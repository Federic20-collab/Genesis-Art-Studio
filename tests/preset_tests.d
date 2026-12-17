// SPDX-License-Identifier: 0BSD
module preset_tests;

import studio.curves;
import studio.editor;
import studio.view;
import studio.presets;
import studio.platform.files;
import studio.platform.swatchfile;
import core.sys.windows.winbase : ExitProcess, GetFileAttributesW;

private __gshared Editor e;
private __gshared Stroke sample;
private __gshared SwatchFile db, stale;
private __gshared PalettePage slots, other;
private enum file = "personal.gaspalette"w;

private int transfer()
{
    foreach (i; 0 .. 4) if (!e.palette(i).valid()) return 1;
    if (e.palette(-1) || e.palette(4) || e.personal != builtins[0]) return 2;
    sample.id = 1;
    sample.defaultName();
    sample.loop.box(Point(100,100),Point(500,300),false);
    sample.style.paint.fillOpacity = 37;
    sample.style.paint.strokeOpacity = 63;
    e.load((&sample)[0..1]);
    const p = &builtins[1].ramps[3];
    if (e.applyPreset(*p)) return 3;
    e.selectId(1);
    if (!e.applyPreset(*p)) return 4;
    auto s = &e.strokes[0];
    if (s.gradient.count() != 6 || s.gradient.start != Point(300,100) || s.gradient.end != Point(300,300) ||
        s.style.paint.fillOpacity != 37 || s.style.paint.strokeOpacity != 63 ||
        s.gradient.at(2,0) != ColorStop(44,0xffda88,92)) return 5;
    const painted = *s;
    if (!e.personal.ramps[0].capture(*s) || e.personal.ramps[0] != *p) return 6;
    if (!e.applyPreset(*p)) return 7;
    e.undo();
    if (*s != sample || e.dirty() || e.canUndo()) return 8;
    e.redo();
    if (*s != painted) return 9;
    e.toggleGradient();
    e.selectStop(4);
    if (!e.applyPreset(builtins[1].ramps[5]) || e.stopIndex() != 0 ||
        s.gradient.start != Point(300,200) || s.gradient.end != Point(300,400)) return 10;
    s.gradient.start = Point(240,130);
    if (!e.applyPreset(builtins[2].ramps[3]) || s.gradient.start != Point(240,130)) return 11;
    s.locked = true;
    if (e.applyPreset(*p) || p.apply(*s)) return 12;
    s.locked = false;
    s.style.paint.solid = false;
    if (e.applyPreset(*p) || p.apply(*s)) return 13;
    e.load(null);
    if (e.personal.ramps[0] != *p) return 14;
    return 0;
}

private int storage()
{
    if (GetFileAttributesW(file.ptr) != uint.max) return 20;
    scope(exit) { db.close(); stale.close(); }
    if (!db.open(file,slots) || !stale.open(file,other) || slots != initialPalette) return 21;
    slots.colors[15] = 0x012345;
    slots.ramps[1] = builtins[1].ramps[3];
    foreach (pos; [5,99]) if (slots.ramps[1].gradient.insert(pos,slots.ramps[1].first) < 0) return 22;
    slots.ramps[1].gradient.startOpacity = 0;
    foreach (ref p; slots.ramps) p = slots.ramps[1];
    if (!db.save(slots) || stale.save(other)) return 23;
    if (!stale.open(file,other) || slots != other) return 24;
    slots.colors[1] = 0xfedcba;
    if (!db.save(slots) || stale.save(other)) return 25;
    if (!db.open(file,other) || slots != other) return 26;
    other.ramps[0].gradient.middle[0].position = 0;
    if (db.save(other)) return 27;
    Block bytes;
    if (!readProject(file.ptr,bytes)) return 28;
    scope(exit) bytes.free();
    if (parsePalette(bytes.bytes[0..$-6],other) || parsePalette("GenesisArtStudioPalette 9",other)) return 29;
    bytes.bytes[$-1] = '!';
    if (!writeFile(file.ptr,bytes.bytes) || db.save(slots) || stale.open(file,other) ||
        stale.save(slots) || !unchanged(file.ptr,bytes)) return 30;
    return 0;
}

private int layouts()
{
    enum path = "sheet.gasguides"w;
    if (GetFileAttributesW(path.ptr) != uint.max) return 31;
    const sheet = GuideLayout(FigureGuides(4,16,10,false),Landmarks([18,44,51,75]),true);
    GuideLayout loaded;
    if (loadLayout(path.ptr,loaded) || !saveLayout(path.ptr,loaded) ||
        !saveLayout(path.ptr,sheet) || !loadLayout(path.ptr,loaded) || loaded != sheet) return 32;
    if (loaded.landmarks.level(Page.init,loaded.figures,1) != 452 ||
        loaded.landmarks.level(Page(900,2000),loaded.figures,1) != 904) return 33;
    Block bytes;
    scope(exit) bytes.free();
    if (!readProject(path.ptr,bytes)) return 34;
    auto broken = loaded;
    broken.landmarks.percent[2] = 44;
    if (saveLayout(path.ptr,broken) || !unchanged(path.ptr,bytes)) return 35;
    broken = GuideLayout.init;
    broken.figures.columns = 0;
    if (saveLayout(path.ptr,broken) || !unchanged(path.ptr,bytes)) return 36;
    enum head = "GenesisArtStudioGuides 1 columns 4 halfHeads 16 margin 10 divisions 0 landmarks 1 ";
    enum tail = "shoulders 14 waist 41 hips 57 knees 80";
    foreach (bad; ["GenesisArtStudioGuides 2","GenesisArtStudio 18",head,head~tail~" unknown",
                   head~"shoulders 14 waist 41 hips 40 knees 80",head~"shoulders 14 waist 41 hips 57 knees 100",
                   head~"waist 41 shoulders 14 hips 57 knees 80",
                   "GenesisArtStudioGuides 1 columns 1 halfHeads 24 margin 26 divisions 0 landmarks 1 "~tail,
                   "GenesisArtStudioGuides 1 columns 1 halfHeads 24 margin 25 divisions 2 landmarks 1 "~tail])
        if (parseLayout(bad,loaded) || loaded != sheet) return 37;
    char[513] excess = ' ';
    excess[0..head.length] = head[];
    excess[head.length..head.length+tail.length] = tail[];
    if (parseLayout(excess[],loaded) || loaded != sheet ||
        parseLayout(bytes.bytes[0..$-3],loaded) || loaded != sheet) return 38;
    if (!parseLayout(head~tail,loaded) || loaded.landmarks.percent != [14,41,57,80]) return 39;
    // Touching no face settings preserves the original body-only format.
    enum oldBytes = "GenesisArtStudioGuides 1\ncolumns 4\nhalfHeads 16\nmargin 10\ndivisions 0\n" ~
                    "landmarks 1\nshoulders 18\nwaist 44\nhips 51\nknees 75\n";
    if (bytes.bytes != oldBytes) return 40;
    GuideLayout custom = sheet;
    custom.face.percent = [42,68,85];
    foreach (visible; [false,true])
    {
        custom.showFace = visible;
        if (!saveLayout(path.ptr,custom) || !loadLayout(path.ptr,loaded) || loaded != custom ||
            loaded.face.level(Page(800,2000),loaded.figures,0) != 284) return 41;
    }
    const prefix = "GenesisArtStudioGuides 2 columns 4 halfHeads 16 margin 10 divisions 0 landmarks 1 "~tail;
    foreach (bad; ["", " face 1", " face 2 eyes 42 nose 68 mouth 85", " face 1 eyes 0 nose 68 mouth 85",
                   " face 1 eyes 42 nose 68 mouth 100", " face 1 eyes 42 nose 42 mouth 85",
                   " face 1 eyes 42 mouth 68 nose 85", " face 1 eyes 42 nose 68 mouth 85 extra"])
    {
        char[256] buffer;
        import studio.document : Writer;
        auto w = Writer(buffer[]);
        w.add(prefix); w.add(bad);
        if (w.failed || parseLayout(buffer[0..w.used],loaded) || loaded != custom) return 42;
    }
    Block validFace;
    scope(exit) validFace.free();
    if (!readProject(path.ptr,validFace)) return 43;
    custom.face.percent[0] = 71;
    if (saveLayout(path.ptr,custom) || !unchanged(path.ptr,validFace) ||
        !parseLayout(oldBytes,loaded) || loaded != sheet) return 44;
    custom = sheet;
    custom.face.spacing = 65;
    if (!saveLayout(path.ptr,custom) || !loadLayout(path.ptr,loaded) || loaded != custom ||
        loaded.showFace || loaded.face.spacing != 65) return 46;
    enum extended = "GenesisArtStudioGuides 3 columns 4 halfHeads 16 margin 10 divisions 0 landmarks 1 "~tail~
                    " face 1 eyes 42 nose 68 mouth 85";
    foreach (bad; [extended, extended~" spacing 0", extended~" spacing 100", extended~" spacing 65 trailing"])
        if (parseLayout(bad,loaded) || loaded != custom) return 47;
    if (!parseLayout(validFace.bytes,loaded) || loaded.face.spacing != 50 || !loaded.showFace ||
        !parseLayout(oldBytes,loaded) || loaded != sheet) return 48;
    // Returning to a body-only layout must remove the extension completely.
    if (!saveLayout(path.ptr,loaded) || !unchanged(path.ptr,bytes)) return 45;
    return 0;
}

private int expressions()
{
    import studio.layers : Layer, LayerStack, Placement, layerName;
    enum path = "expression.gaslook"w;
    if (GetFileAttributesW(path.ptr) != uint.max) return 50;
    LayerStack stack;
    stack.count = 8;
    static __gshared Stroke[8] paths;
    foreach (i,label; ["Open"w,"Blink softly"w,"Sourire \u00e9"w,"Rest"w,"Blue"w,"Grey"w,"Short"w,"Long"w])
    {
        const id = cast(uint)(i+1);
        auto row = Layer(id,layerName(label));
        row.folder = layerName(i < 2 ? "Eyes"w : i < 4 ? "Mouth"w : i < 6 ? "Colors"w : "Hair"w);
        row.hidden = i == 0 || i == 3 || i == 7;
        row.collapsed = i < 2;
        row.folderHidden = i >= 6;
        stack.rows[i] = row;
        auto s = &paths[i];
        *s = Stroke.init;
        s.id = id;
        s.defaultName();
        s.span(Point(20,50+i*15),Point(120,50+i*15));
        stack.bind(cast(int)i,*s);
    }
    if (!stack.valid() || !stack.ordered(paths[])) return 51;
    // The collapsed folder counts. Colors shows two bases and Hair is hidden.
    const saved = VariantPreset.capture(stack,paths[]);
    VariantPreset loaded;
    if (saved.count != 2 || saved.ids[0] != 2 || saved.ids[1] != 3 ||
        loaded.load(path.ptr,stack) || !saved.save(path.ptr,stack,paths[])) return 52;
    Block bytes;
    scope(exit) bytes.free();
    enum head = "GenesisArtStudioVariants 1\nchoices ";
    enum eyes = "base 2 \"Eyes\" \"Blink softly\"\n";
    enum mouth = "base 3 \"Mouth\" \"Sourire \u00e9\"\n";
    enum expected = head~"2\n"~eyes~mouth;
    if (!readProject(path.ptr,bytes) || bytes.bytes != expected) return 53;

    e.load(paths[],stack);
    const uint[2] alternate = [1,4];
    if (e.setVariants(alternate[]) != Placement.ready || saved.save(path.ptr,e.layers,e.scene()) ||
        loaded.save(path.ptr,e.layers,e.scene()) || !unchanged(path.ptr,bytes)) return 54;
    auto before = e.layers;
    e.markSaved();
    if (!loaded.load(path.ptr,e.layers) || loaded != saved || e.dirty() ||
        e.setVariants(loaded.choices()) != Placement.ready || e.layers != stack ||
        e.scene() != paths[] || !e.dirty()) return 55;
    const rev = e.revision();
    if (e.setVariants(loaded.choices()) != Placement.unchanged || e.revision() != rev) return 56;
    e.undo();
    if (e.layers != before || e.dirty()) return 57;
    e.redo();
    if (e.layers != stack || e.scene() != paths[]) return 58;

    foreach (bad; ["", "GenesisArtStudioVariants 2\nchoices 1\n"~eyes,head~"0\n",head~"9\n",
                   head~"2\n"~eyes,head~"2\n"~eyes~eyes,head~"2\n"~eyes~"base 1 \"Eyes\" \"Open\"\n",
                   head~"1\nbase 99 \"Eyes\" \"Blink softly\"\n",head~"1\nbase 2 \"Eyes\" \"\xff\"\n",
                   expected~"extra",expected~"\0"])
        if (loaded.parse(bad,stack) || loaded != saved) return 59;
    char[variantFileLimit+1] excess = ' ';
    excess[0..expected.length] = expected[];
    if (loaded.parse(excess[],stack) || loaded != saved) return 60;
    // A row move keeps its identity. Reusing an ID or a name alone is insufficient.
    auto moved = stack;
    moved.rows[0] = stack.rows[1];
    moved.rows[1] = stack.rows[0];
    if (!loaded.parse(bytes.bytes,moved) || loaded != saved) return 61;
    foreach (kind; 0 .. 4)
    {
        auto changed = stack;
        if (kind == 0) changed.rows[2].name = layerName("Smile"w);
        if (kind == 1) changed.rows[2].folder = layerName("mouth"w);
        if (kind == 2) changed.rows[2].id = 17;
        if (kind == 3) changed.rows[1].clipped = true;
        if (loaded.parse(bytes.bytes,changed) || loaded != saved) return 62;
    }
    // A lock in the second folder blocks the entire recall, including Eyes.
    auto locked = before;
    locked.rows[3].locked = true;
    foreach (i, ref s; paths) locked.bind(cast(int)i,s);
    e.load(paths[],locked);
    if (VariantPreset.capture(locked,paths[]).count != 1 || !loaded.load(path.ptr,locked) ||
        e.setVariants(loaded.choices()) != Placement.locked || e.layers != locked ||
        e.scene() != paths[] || e.canUndo() || e.dirty()) return 63;
    // Long UTF-8 names in all 64 folders exceed the previous 4 KiB file budget.
    import studio.layers : maxLayers;
    LayerStack full;
    full.count = maxLayers;
    foreach (i; 0 .. full.count)
    {
        wchar[48] label = 0x4e00;
        label[0] += i;
        full.rows[i] = Layer(i+1,layerName(label[]));
        full.rows[i].hidden = !!(i%2);
        label[0] = cast(wchar)(0x5200+i/2);
        full.rows[i].folder = layerName(label[]);
    }
    const all = VariantPreset.capture(full,null);
    if (!full.valid() || all.count != maxLayers/2 || !all.save("Full.gaslook"w.ptr,full,null) ||
        !loaded.load("Full.gaslook"w.ptr,full) || loaded != all) return 64;
    return 0;
}

// check.ps1 runs this binary two directories below the project root.
private int gallery()
{
    import studio.document : Document, loadProject;
    import studio.layers : Placement;
    static __gshared Document demo;
    enum art = "../../art/eye-001/"w;
    if (!loadProject((art~"Lagoon-Variants.genart"w).ptr,demo) ||
        demo.layers.count != 7 || demo.count != 184) return 70;
    const uint[2] initial = [2,5], alternate = [3,6];
    const current = VariantPreset.capture(demo.layers,demo.content());
    VariantPreset preset;
    if (current.choices() != initial[] || !preset.load((art~"Amber-Lift.gaslook"w).ptr,demo.layers) ||
        preset.choices() != alternate[]) return 71;
    int[7] counts;
    foreach (ref path; demo.content())
    {
        const rank = demo.layers.find(path.layer);
        if (rank < 0 || rank >= counts.length) return 72;
        ++counts[rank];
        if (path.layer == 5 || path.layer == 6)
        {
            // The wing tip rises 90 page pixels. An identical pair would hide a broken demo.
            if (path.loop.count != 8 || path.loop.nodes[3].anchor != Point(1468,path.layer == 5 ? 324 : 234))
                return 73;
        }
    }
    const int[7] expected = [19,46,46,35,1,1,36];
    if (counts != expected || demo.items[22].style.paint.fill == demo.items[68].style.paint.fill) return 74;
    e.load(demo.content(),demo.layers);
    static __gshared Document preview;
    if (!e.selectId(1)) return 78;
    const rev = e.revision(), selected = e.selected;
    if (preview.previewVariants(e.scene(),e.layers,preset.choices()) != Placement.ready ||
        VariantPreset.capture(preview.layers,preview.content()).choices() != alternate[] ||
        !preset.matches(preview.layers,e.layers) || e.layers != demo.layers || e.scene() != demo.content() ||
        rev != e.revision() || selected != e.selected || e.canUndo() || e.dirty()) return 79;
    // The full comparison includes a lifted wing. A proposal for just the
    // iris must never capture an incidental wing choice.
    enum trial = "proposal.gaslook"w;
    VariantPreset iris, again;
    iris.count = 1;
    iris.ids[0] = 3;
    if (GetFileAttributesW(trial.ptr) != uint.max ||
        iris.save(trial.ptr,preview.layers,preview.content()) ||
        !iris.saveChoices(trial.ptr,preview.layers,preview.content()) ||
        !again.load(trial.ptr,demo.layers) || again != iris || e.revision() != rev ||
        e.selected != selected || e.canUndo() || e.layers != demo.layers || e.dirty()) return 86;
    Block bytes;
    scope(exit) bytes.free();
    if (!readProject(trial.ptr,bytes) ||
        bytes.bytes != "GenesisArtStudioVariants 1\nchoices 1\nbase 3 \"Iris\" \"Amber\"\n" ||
        iris.saveChoices(trial.ptr,e.layers,e.scene())) return 87;
    auto bad = iris;
    bad.ids[1] = 3;
    bad.count = 2;
    if (bad.saveChoices(trial.ptr,preview.layers,preview.content()) || !unchanged(trial.ptr,bytes)) return 88;
    if (e.setVariants(again.choices()) != Placement.ready ||
        VariantPreset.capture(e.layers,e.scene()).choices() != [3u,5u]) return 89;
    e.undo();
    if (e.layers != demo.layers || e.dirty() || e.canUndo()) return 90;
    if (e.setVariants(alternate[1..2]) != Placement.ready || e.setVariants(again.choices()) != Placement.ready ||
        VariantPreset.capture(e.layers,e.scene()).choices() != alternate[]) return 91;
    e.load(demo.content(),demo.layers);
    if (!e.selectId(1)) return 92;
    auto changed = demo.layers;
    changed.rows[5].name = demo.layers.rows[4].name;
    if (preset.matches(preview.layers,changed)) return 80;
    changed = demo.layers;
    changed.rows[5].folder = demo.layers.rows[1].folder;
    if (preset.matches(preview.layers,changed)) return 81;
    changed = demo.layers;
    changed.rows[5].id = 42;
    if (preset.matches(preview.layers,changed)) return 82;
    changed = demo.layers;
    changed.rows[4].locked = true;
    const rejected = preview.previewVariants(e.scene(),changed,current.choices());
    if (rejected != Placement.locked ||
        VariantPreset.capture(preview.layers,preview.content()).choices() != alternate[]) return 83;
    // A real paint edit after preview must survive applying and undoing the choices.
    auto revised = demo.items[0].style.paint.fill ^ 0x0000ff;
    demo.items[0].style.paint.fill = revised;
    e.accept(demo.content(),false,&demo.layers);
    if (preview.items[0].style.paint.fill == revised || !preset.matches(preview.layers,e.layers) ||
        e.setVariants(preset.choices()) != Placement.ready || e.scene()[0].style.paint.fill != revised) return 84;
    e.undo();
    if (e.scene() != demo.content() || e.layers != demo.layers) return 85;
    demo.items[0].style.paint.fill ^= 0x0000ff;
    e.load(demo.content(),demo.layers);
    if (e.setVariants(preset.choices()) != Placement.ready ||
        VariantPreset.capture(e.layers,e.scene()).choices() != alternate[]) return 75;
    foreach (ref path; e.scene())
        if (path.layerHidden != (path.layer == 2 || path.layer == 5)) return 76;
    e.undo();
    if (e.dirty() || e.canUndo() || e.layers != demo.layers || e.scene() != demo.content()) return 77;
    return 0;
}

extern(C) void presetTestEntry()
{
    int code = transfer();
    if (!code) code = storage();
    if (!code) code = layouts();
    if (!code) code = expressions();
    ExitProcess(code ? code : gallery());
}
