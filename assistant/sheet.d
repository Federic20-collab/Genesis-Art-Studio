// SPDX-License-Identifier: 0BSD
module assistant.sheet;

import studio.curves : Stroke, Finish, finishKeys, FillKind, validName;
import studio.document : Document, parse, Writer, serialize, matchesDocument, studioVersion;
import studio.pose : jointKeys, measureKeys;
import studio.view : Page, ResizeAnchor;
import studio.transform : boundsOf;
import studio.selection : illuminate;
import studio.platform.files : maxInput;
import studio.platform.swatchfile : GuideLayout, parseLayout, VariantPreset;
import studio.platform.png : writePngAtSize;
import std.algorithm : canFind, sort;
import std.array : split;
import std.conv : to;
import std.digest.sha : sha256Of;
import std.digest : toHexString;
import std.exception : enforce;
import std.file : exists, mkdir, read, write, getSize;
import std.format : format;
import std.json : J = JSONValue, Kind = JSONType, parseJSON;
import std.path : buildPath;
import core.sys.windows.winbase : GetStdHandle, WriteFile, STD_OUTPUT_HANDLE, STD_ERROR_HANDLE;
import std.utf : toUTF8, toUTF16z, toUTF16;
import std.uuid : randomUUID;

private void report(string line, bool error = false)
{
    auto stream = GetStdHandle(error ? STD_ERROR_HANDLE : STD_OUTPUT_HANDLE);
    line ~= "\n";
    while (line.length)
    {
        uint count;
        if (!WriteFile(stream,line.ptr,cast(uint)line.length,&count,null) || !count) return;
        line = line[count..$];
    }
}

immutable string[4] views = ["Front","Side","Back","ThreeQuarter"];

private string digest(const(ubyte)[] data) { return sha256Of(data).toHexString.idup; }

private ubyte[] load(string path, size_t limit = maxInput)
{
    enforce(getSize(path) <= limit,"File too large: "~path);
    auto bytes = cast(ubyte[])read(path,limit+1);
    enforce(bytes.length && bytes.length <= limit,"Bad file length: "~path);
    return bytes;
}

private string feature(ref const Stroke s)
{
    // A group takes priority. Independent shapes can share a prefix instead.
    if (s.groupName.length) return s.groupName.toUTF8;
    return s.label.toUTF8.split(" / ")[0];
}

private uint pigment(ref const Stroke s)
{
    return s.lighting.material != Finish.none ? s.lighting.base :
        s.closed && s.style.paint.solid ? s.style.paint.fill : s.style.paint.stroke;
}

private string hex(uint c) { return format!"%06X"(c); }
private uint color(string word)
{
    enforce(word.length == 6,"Use six RGB digits without a prefix.");
    foreach (c; word) enforce("0123456789ABCDEFabcdef".canFind(c),"Invalid RGB value.");
    return word.to!uint(16);
}

private struct ViewData
{
    Document* art;
    GuideLayout layout;
    VariantPreset expression;
    ubyte[] source, guides, choices;
    uint[uint] index;

    void open(string folder, string name)
    {
        const path = buildPath(folder,name);
        art = new Document;
        source = load(path~".genart");
        enforce(parse(cast(char[])source,*art) && art.count,"Invalid or empty drawing: "~name);
        foreach (i, ref s; art.content()) index[s.id] = cast(uint)i;
        guides = load(path~".gasguides",65536);
        enforce(parseLayout(cast(char[])guides,layout) && layout.pose.present,"Expected pose landmarks: "~name);
        if (exists(path~".gaslook"))
        {
            choices = load(path~".gaslook",65536);
            enforce(expression.parse(cast(char[])choices,art.layers),"Expression does not belong to this view: "~name);
        }
    }

    J describe()
    {
        J data = parseJSON("{}");
        data["drawing"] = digest(source);
        data["guides"] = digest(guides);
        data["look"] = choices.length ? J(digest(choices)) : J.init;
        data["choices"] = expression.choices.dup;
        auto page = art.layers.page;
        data["page"] = [page.width,page.height];
        data["objectCount"] = art.count;
        data["halfHeads"] = layout.figures.halves;
        J[string] marks, measures;
        foreach (i, key; jointKeys)
        {
            auto p = layout.pose.joints[i].pixels(page);
            marks[key] = [p.x,p.y];
        }
        foreach (i, key; measureKeys)
            measures[key] = layout.pose.measure(cast(int)i,page)/page.height;
        data["joints"] = marks;
        data["ratios"] = measures;
        J[][string] features;
        uint[][string] palette;
        foreach (ref s; art.content())
        {
            auto b = boundsOf(s);
            auto ink = hex(pigment(s));
            J part = parseJSON("{}");
            part["id"] = s.id;
            part["name"] = s.label.toUTF8;
            part["layer"] = s.layer;
            part["bounds"] = [b.left,b.top,b.right,b.bottom];
            part["anchors"] = s.closed ? s.loop.count : 2;
            part["color"] = ink;
            part["material"] = finishKeys[s.lighting.material];
            part["link"] = s.lighting.link;
            part["angle"] = s.lighting.angle;
            part["locked"] = s.frozen;
            part["visible"] = !s.invisible;
            part["local"] = s.component.local;
            features[feature(s)] ~= part;
            palette[ink] ~= s.id;
        }
        data["features"] = features;
        data["palette"] = palette;
        return data;
    }

    void encode()
    {
        auto buffer = new char[maxInput];
        auto w = Writer(buffer);
        enforce(serialize(w,art.content(),art.layers) && !w.failed &&
            matchesDocument(buffer[0..w.used],art.content(),art.layers),"Lossy drawing conversion.");
        source = cast(ubyte[])buffer[0..w.used];
    }

    void emit(string path)
    {
        write(path~".genart",source);
        write(path~".gasguides",guides);
        if (choices.length) write(path~".gaslook",choices);
        enforce(writePngAtSize((path~".png").toUTF16z,art.content(),art.layers.page,
            Page(512,768),ResizeAnchor.center),"Preview render failed.");
    }
}

private struct Character
{
    ViewData[4] drawings;
    J record;
    string stamp;

    void open(string folder)
    {
        foreach (i, name; views) drawings[i].open(folder,name);
    }

    J crossView()
    {
        import std.math : abs;
        J[string] comparisons;
        auto front = drawings[0].describe();
        foreach (i; 1 .. views.length)
        {
            auto other = drawings[i].describe();
            J result = parseJSON("{}");
            string[] unseen, extra, levels;
            foreach (tag; front["features"].object.keys)
                if (!(tag in other["features"].object)) unseen ~= tag;
            foreach (tag; other["features"].object.keys)
                if (!(tag in front["features"].object)) extra ~= tag;
            result["frontOnly"] = unseen.sort().release;
            result["otherOnly"] = extra.sort().release;
            result["halfHeadDelta"] = other["halfHeads"].get!int - front["halfHeads"].get!int;
            J[string] delta;
            foreach (key; measureKeys)
                delta[key] = other["ratios"][key].get!double - front["ratios"][key].get!double;
            result["ratioDelta"] = delta;
            foreach (key; jointKeys)
            {
                const relative = other["joints"][key][1].get!double / other["page"][1].get!double -
                                 front["joints"][key][1].get!double / front["page"][1].get!double;
                if (abs(relative) > 0.02) levels ~= key;
            }
            result["levelDriftOverTwoPercent"] = levels;
            comparisons[views[i]] = result;
        }
        return J(comparisons);
    }

    void verify(string folder)
    {
        auto bytes = load(buildPath(folder,"Character.json"),32*1024*1024);
        record = parseJSON(cast(string)bytes);
        enforce(record["schema"].get!uint == 1 && record["version"].get!uint > 0 &&
            validName(record["name"].str.toUTF16),"Unknown character definition.");
        open(folder);
        foreach (i, name; views)
        {
            auto current = drawings[i].describe();
            auto stored = record["views"][name];
            foreach (key; ["drawing","guides","look"])
                enforce(current[key] == stored[key],"Stale "~key~" in "~name);
            auto canonical = parseJSON(current.toString);
            foreach (key, val; canonical.object)
                enforce(val == stored[key],"Stale measurement "~key~" in "~name);
            enforce(digest(load(buildPath(folder,name~".png"),8*1024*1024)) == stored["preview"].str,
                    "Stale preview in "~name);
        }
        enforce(record["versusFront"] == parseJSON(crossView().toString),"Stale view comparison.");
        stamp = digest(bytes);
    }

    // Only fixed leaf names are consumed. JSON is metadata, never a path list.
    void publish(string destination, string name, uint versionNumber, string parent, J changes)
    {
        enforce(validName(name.toUTF16) && versionNumber,"Invalid character name or version.");
        enforce(!exists(destination),"Choose a new folder. Versions are never replaced.");
        auto stage = destination~".partial-"~randomUUID().toString;
        mkdir(stage);
        J meta = parseJSON("{}");
        meta["name"] = name;
        meta["schema"] = 1;
        meta["version"] = versionNumber;
        meta["generator"] = studioVersion;
        meta["parentSHA256"] = parent;
        meta["changes"] = changes;
        J[string] catalog;
        string[][string] presence;
        foreach (i, view; views)
        {
            auto data = &drawings[i];
            auto path = buildPath(stage,view);
            data.emit(path);
            auto info = data.describe();
            info["preview"] = digest(load(path~".png"));
            catalog[view] = info;
            foreach (key; info["features"].object.keys) presence[key] ~= view;
        }
        meta["views"] = catalog;
        meta["featureViews"] = presence;
        meta["versusFront"] = crossView();
        write(buildPath(stage,"Character.json"),meta.toPrettyString~"\n");
        Character proof;
        proof.verify(stage);
        // A fresh target is mandatory, including after an intervening creation.
        enforce(!exists(destination),"Destination appeared during review.");
        import core.sys.windows.winbase : MoveFileW;
        enforce(MoveFileW(stage.toUTF16z,destination.toUTF16z),"Could not install version. Check the destination.");
        report(format!"Created %s  version %s  %s"(destination,versionNumber,proof.stamp));
    }
}

// Preserve gesture, local gradients, identity, manual tweaks and overrides.
// A move of the same named part can keep the shared pigment. Reused numeric
// IDs alone are insufficient to establish a correspondence.
private J preview(ref Character original, ref Character work, string tag,
                  uint oldColor, uint newColor, string[] omit)
{
    foreach (item; omit) enforce(views[].canFind(item),"Unknown excluded view: "~item);
    enforce(oldColor != newColor && validName(tag.toUTF16),"Specify a feature and two distinct colors.");
    J report = parseJSON("{}");
    report["feature"] = tag;
    report["from"] = hex(oldColor);
    report["to"] = hex(newColor);
    J[string] actions;
    uint total;
    foreach (i, view; views)
    {
        auto source = &original.drawings[i], target = &work.drawings[i];
        enforce(source.art.layers.page == target.art.layers.page,"Page size changed in "~view);
        uint[] edits, spared, missing;
        foreach (ref before; source.art.content())
        {
            if (feature(before) != tag || pigment(before) != oldColor) continue;
            const idx = before.id in target.index;
            if (!idx) { missing ~= before.id; continue; }
            auto s = &target.art.items[*idx];
            if (omit.canFind(view) || !s.editable() || s.maskFor || s.component.local ||
                s.layer != before.layer || s.name != before.name || s.group != before.group ||
                s.closed != before.closed || pigment(*s) != oldColor ||
                s.style.paint != before.style.paint || s.lighting != before.lighting ||
                s.gradient != before.gradient)
            { spared ~= s.id; continue; }
            if (s.lighting.material != Finish.none)
            {
                auto light = s.lighting;
                light.base = newColor;
                enforce(illuminate(*s,light),"Cannot regenerate the lighting in "~view);
            }
            else if (s.closed && s.style.paint.solid && s.gradient.kind == FillKind.solid)
                s.style.paint.fill = newColor;
            else if (s.style.paint.outline && (!s.closed || !s.style.paint.solid))
                s.style.paint.stroke = newColor;
            else { spared ~= s.id; continue; }
            edits ~= s.id;
            ++total;
        }
        J entry = parseJSON("{}");
        entry["changed"] = edits;
        entry["preserved"] = spared;
        entry["missing"] = missing;
        entry["excluded"] = omit.canFind(view);
        entry["inputSHA256"] = digest(target.source);
        actions[view] = entry;
        if (edits.length) target.encode();
    }
    enforce(total,"No eligible shared paint. Inspect the feature, local overrides and exclusions.");
    report["views"] = actions;
    report["changed"] = total;
    return report;
}

private J compare(ref Character base, ref Character work)
{
    J[string] results;
    foreach (i, name; views)
    {
        auto a = &base.drawings[i], b = &work.drawings[i];
        auto left = a.describe(), right = b.describe();
        J row = parseJSON("{}");
        row["pageChanged"] = left["page"] != right["page"];
        row["expressionChanged"] = left["look"] != right["look"];
        row["poseChanged"] = left["guides"] != right["guides"];
        row["measurements"] = right["ratios"];
        string[] moved;
        foreach (key; jointKeys)
            if (left["joints"][key] != right["joints"][key]) moved ~= key;
        row["movedJoints"] = moved;
        string[] absent, added;
        foreach (key; left["features"].object.keys)
            if (!(key in right["features"].object)) absent ~= key;
        foreach (key; right["features"].object.keys)
            if (!(key in left["features"].object)) added ~= key;
        row["lostFeatures"] = absent.sort().release;
        row["newFeatures"] = added.sort().release;
        uint[] changed, removed, fresh;
        foreach (ref s; a.art.content())
        {
            auto idx = s.id in b.index;
            if (!idx) removed ~= s.id;
            else if (!s.equivalent(b.art.items[*idx])) changed ~= s.id;
        }
        foreach (ref s; b.art.content()) if (!(s.id in a.index)) fresh ~= s.id;
        row["changedIds"] = changed;
        row["removedIds"] = removed;
        row["newIds"] = fresh;
        row["layersChanged"] = a.art.layers != b.art.layers;
        results[name] = row;
    }
    results["versusFront"] = work.crossView();
    return J(results);
}

// Packages are new directories. View, layer and path labels never become filenames.
private immutable string[5] plates = ["Whole","Body","Clothes","Hair","Accessories"];
private immutable int[4] azimuth = [0,90,180,45];

private size_t family(ref ViewData view, uint id)
{
    import std.algorithm : startsWith;
    auto layers = &view.art.layers;
    auto index = layers.find(id);
    enforce(index >= 0,"Unknown layer.");
    string label = layers.rows[layers.artwork(index)].label.toUTF8;
    foreach (i; 2 .. plates.length)
        if (label == plates[i] || label.startsWith(plates[i]~" / ")) return i;
    return 1;
}

// Exact input to the plate includes visibility, masks, order and inherited paint.
// Keep the full layer table. A structural edit invalidates all plates in that view.
private J measurePackage(ref Character original, uint height, string folder,
                         bool render, string prior = "", J previous = J.init)
{
    import studio.platform.png : writePng;
    enum maxPNG = 320*1024*1024;
    enforce(height >= 100 && height <= 10000,"Height in millimetres must be 100 to 10000.");
    J data = parseJSON("{}");
    data["schema"] = 1;
    data["character"] = original.stamp;
    data["heightMM"] = height;
    data["axes"] = "meters Z up, front faces -Y, positive yaw toward +X";
    data["renderer"] = studioVersion;
    J[string] all;
    auto buffer = new char[maxInput];
    uint reused;
    foreach (i,name; views)
    {
        auto view = &original.drawings[i];
        auto page = view.art.layers.page;
        auto g = view.layout.figures;
        enforce(g.columns == 1,"Use one column per view.");
        J info = parseJSON("{}");
        info["page"] = [page.width,page.height];
        info["yaw"] = azimuth[i];
        info["axis"] = g.axis(page,0);
        const top = g.level(page,0), ground = g.level(page,g.halves);
        info["crown"] = top;
        info["ground"] = ground;
        info["metersPerPixel"] = height / (1000.0*(ground-top));
        info["joints"] = original.record["views"][name]["joints"];
        J[string] palette;
        Stroke[][5] layers;
        layers[0] = view.art.content().dup;
        foreach (ref s; layers[0])
        {
            auto k = family(*view,s.layer);
            enforce(!s.clipBase || k == family(*view,s.clipBase),
                    "A clipped layer crosses plate families in "~name);
            layers[k] ~= s;
            auto shade = hex(pigment(s));
            string finish = finishKeys[s.lighting.material];
            J mat = parseJSON("{}");
            mat["rgb"] = shade;
            mat["finish"] = finish;
            palette[shade~"-"~finish] = mat;
        }
        info["materials"] = palette;
        J[string] files;
        foreach (k,part; plates)
        {
            auto w = Writer(buffer);
            enforce(serialize(w,layers[k],view.art.layers) && !w.failed,"Cannot encode plate "~part);
            auto key = digest(cast(ubyte[])buffer[0..w.used]);
            string leaf = name~"-"~part~".png";
            auto path = buildPath(folder,leaf);
            bool copied;
            if (prior.length)
            {
                auto old = previous["views"][name]["plates"][part];
                if (old["key"].str == key)
                {
                    auto pixels = load(buildPath(prior,leaf),maxPNG);
                    enforce(digest(pixels) == old["sha256"].str,"Changed cached plate "~leaf);
                    write(path,pixels);
                    copied = true;
                    ++reused;
                }
            }
            if (render && !copied)
                enforce(writePng(path.toUTF16z,layers[k],page),"Cannot render "~leaf);
            J plate = parseJSON("{}");
            plate["key"] = key;
            plate["paths"] = layers[k].length;
            plate["sha256"] = digest(load(path,maxPNG));
            files[part] = plate;
        }
        info["plates"] = files;
        all[name] = info;
    }
    data["views"] = all;
    if (render) report(format!"Rendered %d plates, reused %d."(20-reused,reused));
    return data;
}

private J checkPackage(ref Character original, string folder)
{
    auto data = parseJSON(cast(string)load(buildPath(folder,"Planes.json")));
    enforce(data["character"].str == original.stamp,"Wrong revision for this package.");
    auto expected = measurePackage(original,data["heightMM"].get!uint,folder,false);
    enforce(parseJSON(expected.toString) == data,"Stale plate, metadata or renderer.");
    return data;
}

private void exportPackage(ref Character original, string[] args)
{
    import core.sys.windows.winbase : MoveFileW;
    string destination = args[4], prior;
    enforce(!exists(destination),"Choose an unused package folder.");
    J previous;
    if (args.length == 7)
    {
        Character base;
        base.verify(args[5]);
        prior = args[6];
        previous = checkPackage(base,prior);
    }
    auto stage = destination~".partial-"~randomUUID().toString;
    mkdir(stage);
    auto data = measurePackage(original,args[3].to!uint,stage,true,prior,previous);
    write(buildPath(stage,"Planes.json"),data.toPrettyString~"\n");
    checkPackage(original,stage);
    enforce(MoveFileW(stage.toUTF16z,destination.toUTF16z),"Cannot install package.");
    report("Verified "~destination);
}

// Compare the saved layer choices in a separate version. Plan and apply in
// memory first so a conflict in one view cannot publish a partial character.
private void express(ref Character source, string destination)
{
    import studio.layers : Placement;
    string[] updated;
    foreach (i, ref view; source.drawings)
    {
        if (!view.expression.count) continue;
        auto d = view.art;
        auto plan = d.layers.setVariants(d.items[0..d.count],view.expression.choices);
        if (plan == Placement.unchanged) continue;
        enforce(plan == Placement.ready,"Unavailable expression in "~views[i]);
        view.encode();
        updated ~= views[i];
    }
    enforce(updated.length,"No new expression to apply.");
    J change = parseJSON("{}");
    change["expressions"] = updated;
    source.publish(destination,source.record["name"].str,source.record["version"].get!uint+1,
                   source.stamp,change);
}

private void detail(ref Character source, string[] args)
{
    import studio.view : PageRegion, RegionScale;
    import studio.platform.png : writePngRegion, PngMode;
    import std.path : extension;
    import std.uni : toLower;
    import core.sys.windows.winbase : MoveFileW;
    auto destination = args[9];
    enforce(!exists(destination) && extension(destination).toLower == ".png","Choose a fresh .png file.");
    auto region = PageRegion(args[4].to!int,args[5].to!int,args[6].to!int,args[7].to!int);
    auto scale = RegionScale(args[8].to!uint);
    foreach (i,name; views)
        if (args[3] == name)
        {
            auto d = source.drawings[i].art;
            auto size = region.pixels(d.layers.page,scale);
            enforce(size.valid(),"Invalid crop or percentage.");
            string temp = destination~".partial-"~randomUUID().toString;
            enforce(writePngRegion(temp.toUTF16z,d.content(),d.layers.page,region,
                    PngMode.transparent,null,scale),"Cannot render crop.");
            enforce(MoveFileW(temp.toUTF16z,destination.toUTF16z),"Could not install crop.");
            report(format!"%s %dx%d  %s"(name,size.width,size.height,source.stamp));
            return;
        }
    throw new Exception("Unknown view.");
}

int main(string[] args)
{
    try
    {
        if (args.length == 5 && args[1] == "capture")
        {
            Character draft;
            draft.open(args[3]);
            draft.publish(args[4],args[2],1,"",J.init);
            return 0;
        }
        if (args.length >= 3)
        {
            Character original;
            original.verify(args[2]);
            if (args.length == 4 && args[1] == "expression")
            {
                express(original,args[3]);
                return 0;
            }
            if (args.length == 10 && args[1] == "detail")
            {
                detail(original,args);
                return 0;
            }
            if ((args.length == 5 || args.length == 7) && args[1] == "planes")
            {
                exportPackage(original,args);
                return 0;
            }
            if (args.length == 5 && args[1] == "scene")
            {
                import assistant.scene : exportScenes;
                exportScenes(checkPackage(original,args[3]),args[3],args[4]);
                report("Verified four GLB views at "~original.stamp);
                return 0;
            }
            if (args.length == 4 && args[1] == "check-planes")
            {
                checkPackage(original,args[3]);
                report("Verified all 20 plates at "~original.stamp);
                return 0;
            }
            auto label = original.record["name"].str;
            const number = original.record["version"].get!uint;
            if (args.length == 3 && args[1] == "verify")
            {
                report(format!"Verified %s  v%s  %s"(label,number,original.stamp));
                return 0;
            }
            if (args.length == 4 && args[1] == "compare")
            {
                Character work;
                work.open(args[3]);
                report(compare(original,work).toPrettyString);
                return 0;
            }
            if (args.length >= 8 && args[1] == "preview")
            {
                Character work;
                work.open(args[3]);
                auto changes = preview(original,work,args[5],color(args[6]),color(args[7]),args[8..$]);
                work.publish(args[4],label,number+1,original.stamp,changes);
                return 0;
            }
            if (args.length == 5 && args[1] == "restore")
            {
                Character previous;
                previous.verify(args[3]);
                enforce(original.record["parentSHA256"].str == previous.stamp,"Wrong parent version.");
                auto report = parseJSON("{}");
                report["restored"] = previous.stamp;
                previous.publish(args[4],label,number+1,original.stamp,report);
                return 0;
            }
        }
        report("studio-sheet capture NAME SOURCE NEW | verify VERSION | compare VERSION WORK");
        report("             preview VERSION WORK NEW FEATURE OLD_RGB NEW_RGB [SKIP...]");
        report("             expression VERSION NEW");
        report("             detail VERSION VIEW X Y W H PERCENT NEW.png");
        report("             restore VERSION PARENT NEW");
        report("             planes VERSION HEIGHT_MM NEW [OLD_VERSION OLD_PACKAGE]");
        report("             check-planes VERSION PACKAGE");
        report("             scene VERSION PACKAGE NEW_FOLDER");
        return 2;
    }
    catch (Exception e) { report(e.msg,true); return 1; }
}
