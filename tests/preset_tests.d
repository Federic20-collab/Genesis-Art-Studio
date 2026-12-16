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

extern(C) void presetTestEntry()
{
    int code = transfer();
    if (!code) code = storage();
    ExitProcess(code ? code : layouts());
}
