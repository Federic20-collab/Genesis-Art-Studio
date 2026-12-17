// SPDX-License-Identifier: 0BSD
module studio.paintlive;

import studio.desktop : Desktop, Book, DeskAction;
import studio.raster;
import studio.document : Writer, Reader, liveLineBytes;
import studio.platform.files : Block;
import studio.platform.png : writePixels;
import studio.preview : base64;

enum Permission : uint { closed, inspect, propose, live }
private bool end(ref Reader r) { r.skip(); return !r.failed && r.pos == r.text.length; }
private bool isWord(const(char)[] s, string key)
{
    if (s.length != key.length) return false;
    foreach (i,c;s) if (key[i] != c) return false;
    return true;
}
private void bounds(ref Writer w,Area a)
{
    w.put('['); w.number(a.left); w.put(','); w.number(a.top); w.put(',');
    w.number(a.right); w.put(','); w.number(a.bottom); w.put(']');
}
private bool error(ref Writer w, string code)
{
    w.add("error "); w.add(code);
    return false;
}

struct PaintSession
{
    @disable this(this);
    private Desktop* desk;
    private Book* doc;
    private Area clip;
    private uint grant, plane, lastID, lastRevision, links;
    private char[liveLineBytes] previous;
    private size_t previousSize;
    private Permission permission;
    private Block image;
    private uint serial, nextOffset;
    private uint pictureWidth, pictureHeight;
    private Area crop;
    private bool restricted;

    bool start(ref Desktop workspace, Permission mode, uint token,bool allowLinks=false)
    {
        if (desk || !token || mode == Permission.closed ||
            workspace.drag != DeskAction.none || !workspace.book.file.opened ||
            workspace.book.file.image.active || workspace.book.inspecting) return false;
        auto b = workspace.book;
        const bit = layerBit(b.layer);
        if ((b.hidden & bit) || (mode != Permission.inspect &&
            (!b.file.writable || (b.file.image.locked & bit) ||
            (b.layer<colorCount && b.file.image.style(b.layer).has(Effect.adjustment))))) return false;
        const targets=allowLinks?b.file.image.surface.links:0;
        if (allowLinks && (!targets || b.layer!=0 || !b.file.image.material ||
            (b.file.image.locked&(targets<<colorCount)))) return false;
        links=targets;
        b.sharedLinks=links; b.review=0;
        desk = &workspace; doc = b;
        plane = b.layer; grant = token; permission = mode;
        restricted = b.selection.valid(b.w,b.h);
        clip = restricted ? b.selection : b.file.image.page;
        lastID = lastRevision = 0;
        previousSize = 0;
        desk.sharing = true;
        desk.report = null;
        desk.access = mode == Permission.inspect ?
            (restricted ? "Inspect  /  selection"w : "Inspect  /  full page"w) :
            mode == Permission.propose ? (restricted ? "Proposals  /  selection"w : "Proposals  /  full page"w) :
            (restricted ? "Live  /  selection"w : "Live  /  full page"w);
        return true;
    }

    private bool current()
    {
        if (!desk || desk.book != doc || desk.drag != DeskAction.none || doc.layer != plane ||
            doc.inspecting || (doc.hidden & layerBit(plane))) return false;
        if (links && (links!=doc.file.image.surface.links || (doc.file.image.locked&(links<<colorCount)))) return false;
        if (permission != Permission.inspect && doc.file.image.locked & layerBit(plane)) return false;
        return restricted ? doc.selection == clip : !doc.selection.valid(doc.w,doc.h);
    }
    void stop()
    {
        if (desk)
        {
            if (desk.proposed) doc.file.cancel();
            doc.sharedLinks=doc.review=0;
            desk.sharing = desk.proposed = desk.compareOriginal = false;
            desk.access = null; desk.report = "Assistant stopped. You have control."w;
            desk.repaint();
        }
        desk = null; doc = null; grant = 0;
        image.free(); permission = Permission.closed;
    }

    bool resolve(bool accept)
    {
        if (!desk || !desk.proposed || (accept && (!current() || desk.compareOriginal))) return false;
        bool success = true;
        if (accept)
        {
            success = doc.file.commit(lastID) == Status.ok;
            desk.report = success ? "Approved stroke saved"w : "Save failed. Inspect the file before continuing."w;
            if (success) lastRevision = doc.file.image.revision;
        }
        else { doc.file.cancel(); desk.report = "Proposal discarded"w; }
        desk.proposed = desk.compareOriginal = false;
        desk.repaint(); image.free();
        return success;
    }

    private void state(ref Writer w)
    {
        w.add("{\"session\":");w.number(grant);
        w.add(",\"revision\":");w.number(doc.file.image.revision);
        w.add(",\"width\":");w.number(doc.w); w.add(",\"height\":");w.number(doc.h);
        w.add(",\"plane\":");w.number(plane);
        if (doc.file.image.material)
        {
            const m=doc.file.image.surface;
            w.add(",\"wrap\":"); w.add(m.wraps?"true":"false");
            w.add(",\"widthMm\":");w.number(m.widthMm);
            w.add(",\"reliefUm\":");w.number(m.reliefUm);
            w.add(",\"zeroLevel\":");w.number(m.zeroLevel);
            w.add(",\"greenDown\":"); w.add(m.flags&SurfaceFlag.flipGreen?"true":"false");
            w.add(",\"linkedMaps\":[");
            bool comma;
            foreach (i;0..6) if (links&(1u<<i))
            {
                if (comma) w.put(',');
                w.add("{\"plane\":");w.number(colorCount+i);
                w.add(",\"value\":");w.number(m.values[i]);w.put('}');
                comma=true;
            }
            w.put(']');
        }
        const f=doc.file.image.style(owner(plane));
        w.add(",\"layer\":");w.number(owner(plane));
        w.add(",\"onMask\":");w.add(isMask(plane)?"true":"false");
        w.add(",\"terrain\":");w.add(plane>=groundBase?"true":"false");
        w.add(",\"blend\":");w.number(f.mode);
        w.add(",\"layerOpacity\":");w.number(f.opacity);
        w.add(",\"alphaLocked\":");w.add(f.has(Effect.keepAlpha)?"true":"false");
        w.add(",\"masked\":");w.add(f.has(Effect.mask)?"true":"false");
        w.add(",\"inverted\":");w.add(f.has(Effect.invert)?"true":"false");
        w.add(",\"protectMask\":");w.add(f.has(Effect.protectMask)?"true":"false");
        w.add(",\"clipped\":");w.add(f.has(Effect.clipped)?"true":"false");
        w.add(",\"adjustment\":");w.add(f.has(Effect.adjustment)?"true":"false");
        w.add(",\"graded\":");w.add(f.has(Effect.grade)?"true":"false");
        w.add(",\"scope\":");bounds(w,clip);
        w.add(",\"mode\":\"");
        w.add(permission==Permission.inspect?"inspect":permission==Permission.propose?"propose":"live");
        w.add("\",\"proposal\":");w.number(desk.proposed?lastID:0);
        w.add(",\"material\":");w.add(doc.file.image.material?"true":"false");
    }

    private bool chunk(ref Writer w)
    {
        const length = cast(uint)image.bytes.length;
        const last = length-nextOffset > 30000 ? nextOffset+30000 : length;
        state(w);
        w.add(",\"crop\":");bounds(w,crop);
        w.add(",\"pixelWidth\":");w.number(pictureWidth);
        w.add(",\"pixelHeight\":");w.number(pictureHeight);
        w.add(",\"ticket\":");w.number(serial);
        w.add(",\"offset\":");w.number(nextOffset);
        w.add(",\"total\":");w.number(length);
        w.add(",\"image\":\"");base64(w,image.bytes[nextOffset..last]);w.add("\"}");
        nextOffset = last;
        if (nextOffset == length) image.free();
        return false;
    }

    private uint sample(int x,int y,uint mode)
    {
        const prior = mode==3;
        if (mode==4) return doc.file.image.normal(x,y,false,false).encoded((doc.file.image.surface.flags&SurfaceFlag.flipGreen)!=0);
        if (mode>=5) return 0xff000000u|(doc.file.image.scalar(colorCount+mode-5,x,y)/257u)*0x10101u;
        if (mode == 2 && plane < colorCount)
            return doc.file.image.transfer.display(doc.file.image.isolated(plane,x,y));
        if (mode==2 && plane>=maskBase)
            return 0xff000000u|(doc.file.image.scalar(plane,x,y)/257u)*0x010101u;
        const c = doc.display(x,y,false,prior);
        if (mode != 1) return c;
        const v = (((c>>16)&255)*54+((c>>8)&255)*183+(c&255)*19+128)>>8;
        return (c&0xff000000u) | v*0x010101u;
    }

    private bool view(ref Reader r,ref Writer w)
    {
        const x = r.number(doc.w), y = r.number(doc.h);
        const width = r.number(doc.w), height = r.number(doc.h);
        const edge = r.number(1024), mode = r.number(10);
        if (!end(r) || !edge || !width || !height || !clip.contains(x,y) ||
            !clip.contains(x+width-1,y+height-1)) return error(w,"bounds");
        if (mode==4 && (!doc.file.image.material || restricted ||
            (plane!=Plane.height && !(links&1)))) return error(w,"target");
        if (mode>=5 && !(links & (1u<<(mode-5)))) return error(w,"target");
        image.free();
        crop = Area(x,y,x+width,y+height);
        const longest = width>height?width:height;
        pictureWidth = edge>=longest ? width : (edge*width+longest-1)/longest;
        pictureHeight = edge>=longest ? height : (edge*height+longest-1)/longest;
        Block bitmap;
        const count = pictureWidth * pictureHeight;
        if (!bitmap.allocate(count*4)) return error(w,"memory");
        scope(exit) bitmap.free();
        auto dest = cast(uint*)bitmap.bytes.ptr;
        foreach (j;0..pictureHeight)
        {
            const row = y+(2*j+1)*height/(2*pictureHeight);
            foreach (i;0..pictureWidth)
            {
                const col = x+(2*i+1)*width/(2*pictureWidth);
                *dest++ = sample(col,row,mode);
            }
        }
        auto data = cast(const(uint)*)bitmap.bytes.ptr;
        if (!writePixels(null,data[0..count],pictureWidth,pictureHeight,&image)) return error(w,"encode");
        nextOffset = 0;
        if (!++serial) ++serial;
        return chunk(w);
    }

    bool request(const(char)[] line,ref Writer w)
    {
        if (!current()) return error(w,"scope");
        Reader r = Reader(line);
        const op = r.token();
        if (isWord(op,"paint-info") && end(r))
        {
            state(w);
            auto p=&desk.brush;
            w.add(",\"brush\":{\"tip\":"); w.number(p.tip);
            w.add(",\"rgb\":\""); w.color(p.rgb); w.put('"');
            w.add(",\"value\":"); w.number(p.value);
            w.add(",\"size\":"); w.decimal(p.size);
            w.add(",\"flow\":"); w.decimal(p.flow);
            w.add(",\"hardness\":"); w.decimal(p.hardness);
            w.add(",\"spacing\":"); w.decimal(p.spacing);
            w.add(",\"opacity\":"); w.decimal(p.opacity);
            w.add(",\"seed\":"); w.number(p.seed);
            w.add(",\"pickup\":"); w.decimal(p.dynamics.pickup);
            w.add(",\"scatter\":"); w.decimal(p.dynamics.scatter);
            w.add(",\"smooth\":"); w.decimal(p.dynamics.smooth);
            w.add(",\"angle\":"); w.number(p.dynamics.angle);
            w.add(",\"teeth\":"); w.number(p.dynamics.teeth);
            w.add(",\"sampleVisible\":"); w.add(desk.sampleAll?"true":"false");
            w.add("}}");
            return false;
        }
        const token = r.number(uint.max), revision = r.number(uint.max);
        if (r.failed || token != grant) return error(w,"session");
        const useLinks = isWord(op,"paint-linked");
        const detailed = useLinks || isWord(op,"paint-brush");
        const editing = detailed || isWord(op,"paint-stroke");
        uint id;
        if (editing)
        {
            if (permission==Permission.inspect) return error(w,"read-only");
            id = r.number(uint.max);
            if (!id || r.failed) return error(w,"id");
            if (line.length>previous.length) return error(w,"length");
            if (id == lastID)
            {
                if (previousSize!=line.length || previous[0..previousSize]!=line || (!desk.proposed &&
                    (revision+1 != lastRevision || doc.file.image.revision != lastRevision)))
                    return error(w,"id-already-used");
                state(w);w.add(",\"duplicate\":true}");return false;
            }
        }
        if (revision != doc.file.image.revision) return error(w,"stale");
        if (isWord(op,"paint-view")) return view(r,w);
        if (isWord(op,"paint-more"))
        {
            const ticket = r.number(uint.max), offset = r.number(uint.max);
            if (!end(r) || !image.bytes.length || ticket != serial || offset != nextOffset)
                return error(w,"stale-preview");
            return chunk(w);
        }
        if (isWord(op,"paint-sample"))
        {
            const x = r.number(doc.w), y = r.number(doc.h);
            if (!end(r) || !clip.contains(x,y)) return error(w,"bounds");
            state(w);
            w.add(",\"argb\":"); w.number(sample(x,y,0));
            w.add(",\"originalArgb\":"); w.number(sample(x,y,3));
            w.add(",\"planeValue\":"); w.number(plane<colorCount?sample(x,y,2):doc.file.image.scalar(plane,x,y));
            w.put('}');return false;
        }
        if (!editing) return error(w,"unknown");
        if (desk.proposed || doc.file.image.active) return error(w,"awaiting-owner");
        if (id < lastID) return error(w,"id-already-used");
        Recipe recipe;
        recipe.clip = clip;
        recipe.plane = r.number(planeCount-1);
        recipe.tip = cast(Tip)r.number(Tip.max);
        if (recipe.plane != plane || !r.rgb(recipe.rgb)) return error(w,"target");
        recipe.value = r.number(65535);
        recipe.size = cast(float)r.decimal();
        recipe.hardness = cast(float)r.decimal();
        recipe.flow = cast(float)r.decimal();
        recipe.opacity = cast(float)r.decimal();
        recipe.spacing = cast(float)r.decimal();
        recipe.seed = r.number(uint.max);
        recipe.erase = r.number(1);
        if (detailed)
        {
            recipe.dynamics.pickup=cast(float)r.decimal();
            recipe.dynamics.scatter=cast(float)r.decimal();
            recipe.dynamics.smooth=cast(float)r.decimal();
            recipe.dynamics.angle=r.number(7);
            recipe.dynamics.teeth=r.number(65535);
            if (r.number(1) && (recipe.tip==Tip.smudge || recipe.tip==Tip.wet))
                recipe.dynamics.visible=(~doc.hidden)&65535u;
        }
        const count = r.number(1024);
        if (!count || r.failed || !recipe.valid(doc.w,doc.h,doc.file.image.material))
            return error(w,"brush");
        Sample[1024] samples = void;
        foreach (i;0..count)
        {
            auto p = &samples[i];
            p.x = cast(float)r.decimal(); p.y = cast(float)r.decimal();
            p.pressure = cast(float)r.decimal(); p.milliseconds = r.number(3_600_000);
            if (r.failed) return error(w,"point");
        }
        if (!end(r)) return error(w,"format");
        if (useLinks && !links) return error(w,"target");
        if (doc.file.begin(revision,recipe,useLinks) != Status.ok) return error(w,"locked");
        foreach (p;samples[0..count])
        {
            if (doc.file.append(p)!=Status.ok) { doc.file.cancel(); return error(w,"stroke"); }
        }
        if (doc.file.image.finishPath()!=Status.ok) { doc.file.cancel(); return error(w,"stroke"); }
        const damage = doc.file.image.damage;
        if (!damage.valid(doc.w,doc.h)) { doc.file.cancel(); return error(w,"empty"); }
        if (permission == Permission.propose) desk.proposed = true;
        else if (doc.file.commit(id) != Status.ok)
        {
            desk.report = "Assistant edit failed. Check storage before continuing."w;
            desk.repaint();
            return error(w,"commit");
        }
        lastID = id; lastRevision = doc.file.image.revision;
        previousSize = line.length;
        previous[0..previousSize] = line[];
        desk.repaint(damage); desk.report = null; image.free();
        state(w); w.add(",\"changed\":");bounds(w,damage); w.put('}');
        return true;
    }
}
