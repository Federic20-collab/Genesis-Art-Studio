// SPDX-License-Identifier: 0BSD
module studio.live;

import studio.curves;
import studio.editor;
import studio.layers;
import studio.view;
import studio.pose : ContactEdit, contactFields, shapeFields, shapeMin, shapeMax, thumbFields, thumbMin, thumbMax, fingerBendFields, fingerBendMin, fingerBendMax, fingerFields, fingerMin, fingerMax, baseFields, baseMin, baseMax, palmKeys, palmFields, palmMin, palmMax, featureKeys, featureMin, featureMax, headCount, headMin, headMax, headKeys, BodyForms, formKeys, fieldKeys, fieldCount, formMin, formMax, measureCount, measureKeys, FootAction, footKeys, floorHandle, PoseEditor, jointKeys, jointCount, limbCount, hinge, BendRequest;
import studio.transform;
import studio.mirror;
import studio.pencil;
import studio.eraser;
import studio.selection : changeParts, LightChange, LightOp, lightActions, applyAppearance, AppearanceResult, Selection, assignCoat, reverseFills, matchStops, editableGradients, setGradientAxis,
                          Tone, HueShift, Saturation, toneChannels, matchingPaint, usesColor, ColorReplacement;
import studio.palette : Channel;
import studio.presets;
import studio.brushes;
import studio.platform.swatchfile : writePalette, writeBrushes;
import studio.nodes;
import studio.document;
import studio.preview;
import studio.platform.files;

enum Disk { current, refreshed, waiting, invalid, missing, locked, memory, pageMismatch }

private bool equal(const(char)[] a, string b)
{
    if (a.length != b.length) return false;
    foreach (i,c; a) if (c != b[i]) return false;
    return true;
}

private bool readPaintColor(ref Reader r, out Channel channel, out uint rgb)
{
    const token = r.token();
    if (equal(token,"stroke")) channel = Channel.stroke;
    else if (equal(token,"fill")) channel = Channel.fill;
    else return false;
    return r.rgb(rgb);
}

private bool complete(ref Reader r)
{
    r.skip();
    return !r.failed && r.pos == r.text.length;
}

private const(PalettePage)* readPage(ref Reader r, ref const Editor e)
{
    const key = r.token();
    foreach (i, label; paletteKeys)
        if (equal(key,label)) return e.palette(cast(int)i);
    return null;
}

private bool readSet(ref Reader r, ref const Editor e, out Members parts, out bool locked)
{
    const n = r.number(e.count);
    if (r.failed || !n) return false;
    ObjectIndex ids;
    if (n > 4) ids.build(e.strokes[0..e.count]);
    foreach (i; 0 .. n)
    {
        const id = r.number(uint.max-1);
        const index = n > 4 ? ids.find(id) : e.find(id);
        if (!id || r.failed || !parts.add(index)) return false;
        if (e.strokes[index].frozen()) { locked = true; return false; }
        if (e.strokes[index].layerHidden) return false;
    }
    return true;
}

private int readView(ref Reader r)
{
    const token = r.token();
    static foreach (i; 0 .. 4) if (equal(token,guideNames[i])) return i;
    return -1;
}

private bool alignGuide(ref Reader r, ref Document next, ref const Editor e, ref const GuideState guides,
                        out bool locked, out string error)
{
    Members parts;
    if (!guides.valid() || !readSet(r,e,parts,locked)) return false;
    const name = r.token();
    const expected = r.decimal();
    if (!complete(r) || !(expected >= 0 && expected <= maxPageEdge)) return false;
    FigureTarget target;
    foreach (i,key; guideNames) if (equal(name,key)) target = cast(FigureTarget)(i+1);
    if (!target) return false;
    Mapping m;
    m.page = next.layers.page;
    // Guide changes do not advance the drawing revision. Check the actual
    // requested axis, even when the overlay is hidden or the column went away.
    const position = guideCoordinate(m.page,guides.figures,guides.landmarks,target,guides.face);
    if (position < 0 || expected < position-1e-8 || expected > position+1e-8)
    {
        error = "guide-changed";
        return false;
    }
    const items = e.strokes[0..e.count];
    foreach (i, ref s; items) if (parts.has(cast(int)i) && !s.editable()) return false;
    if (!guideOffset(parts.bounds(items),m.page,guides.figures,guides.landmarks,target,m.offset,guides.face)) return false;
    return m.offset == Point.init || parts.apply(items,next.items[0..next.count],m);
}

private bool transformSet(ref Reader r, ref Document next, ref const Editor e, out bool locked)
{
    Members parts;
    if (!readSet(r,e,parts,locked)) return false;
    Mapping m;
    m.page = next.layers.page;
    m.sx = r.decimal();
    m.sy = r.decimal();
    m.angle(r.decimal());
    m.offset = r.point();
    r.skip();
    const items = e.strokes[0..e.count];
    m.pivot = r.pos == r.text.length ? parts.bounds(items).center() : r.point();
    return complete(r) && parts.apply(items,next.items[0..next.count],m);
}

private struct SampleRequest
{
    Point position;
    bool paper;

    bool parse(ref Reader r, Page canvas)
    {
        position.x = r.number(canvas.width-1);
        position.y = r.number(canvas.height-1);
        const mode = r.token();
        paper = equal(mode,"white");
        return (paper || equal(mode,"transparent")) && complete(r);
    }
}

private bool drawPencil(ref Reader r, ref Document next, uint seed, out int added,
                        const(Brush)* preset = null)
{
    Style pen;
    Stabilizer setting;
    Pressure profile;
    if (preset)
    {
        if (!preset.valid()) return false;
        preset.configure(pen);
        setting = preset.steady;
        profile = preset.pressure;
    }
    else
    {
        pen.width = r.lineWidth();
        const taper = r.token();
        bool known;
        foreach (i, label; profiles)
            if (equal(taper,label)) { pen.profile = cast(Profile)i; known = true; break; }
        if (!known || pen.width < minWidth || !r.rgb(pen.paint.stroke)) return false;
        pen.paint.strokeOpacity = r.number(100);
    }
    const mode = r.token();
    const fine = equal(mode,"fine");
    if (!fine && !equal(mode,"smooth")) return false;
    const n = r.number(128);
    if (r.failed || n < 2) return false;
    Point[128] points = void;
    foreach (i; 0 .. n)
    {
        points[i] = r.point();
        if (r.failed || !inPage(points[i],next.layers.page)) return false;
    }
    ubyte[128] force = 100;
    r.skip();
    const optional = r.pos;
    if (!preset && r.pos < r.text.length && r.take("steady"))
    {
        const level = r.token();
        if (equal(level,"low")) setting = Stabilizer.low;
        else if (equal(level,"high")) setting = Stabilizer.high;
        else if (equal(level,"adaptive")) setting = Stabilizer.adaptive;
        else if (!equal(level,"off")) return false;
    }
    else r.pos = optional;
    r.skip();
    if (r.pos < r.text.length)
    {
        const start = r.pos;
        if (r.take("pressure"))
        {
            foreach (i; 0 .. n)
            {
                force[i] = cast(ubyte)r.number(100);
                if (!force[i] || r.failed) return false;
            }
        }
        else r.pos = start;
    }
    // Symmetry belongs to this request only, independent of the UI toggle.
    PencilGuide guide;
    guide.axis.page = next.layers.page;
    guide.pivot = next.layers.page.middle();
    r.skip();
    const symmetric = r.pos < r.text.length;
    if (symmetric)
    {
        if (!r.take("symmetry")) return false;
        const direction = r.token();
        guide.kaleidoscope = equal(direction,"kaleidoscope");
        if (guide.kaleidoscope || equal(direction,"radial"))
        {
            guide.sectors = r.number(PencilGuide.maxSectors);
            if (guide.sectors < PencilGuide.minSectors) return false;
            r.skip();
            if (r.pos < r.text.length) guide.pivot = r.point();
        }
        else
        {
            guide.axis.center(equal(direction,"horizontal"));
            if (!guide.axis.horizontal && !equal(direction,"vertical")) return false;
            r.skip();
            if (r.pos < r.text.length) guide.axis.position = r.number(guide.axis.extent());
        }
        if (!guide.valid()) return false;
    }
    if (!complete(r)) return false;
    PencilTrace trace;
    trace.start(points[0],0,setting,1,force[0],next.layers.page);
    foreach (i; 1 .. n) trace.append(points[i],force[i]);
    uint nextId;
    added = trace.fit(next.items,next.count,pen,fine ? 0.65 : 2.25,seed,nextId,profile,
                      symmetric ? &guide : null,preset ? preset.dynamics : Dynamics.init);
    if (added <= 0) return false;
    next.count += added;
    return true;
}

private struct EraseResult
{
    bool applied;
    Members survivors;
}

private bool eraseStroke(ref Reader r, ref Document next, ref const Editor e,
                         ref EraseResult result, ref bool locked)
{
    const diameter = r.number(maxWidth);
    Members parts;
    if (diameter < 1 || !readSet(r,e,parts,locked)) return false;
    const items = e.strokes[0..e.count];
    foreach (i; 0 .. e.count) if (parts.has(i) && !erasable(items[i])) return false;
    const n = r.number(128);
    if (!n || r.failed) return false;
    Point[128] points = void;
    foreach (i; 0 .. n)
    {
        points[i] = r.point();
        if (r.failed || !inPage(points[i],next.layers.page)) return false;
    }
    if (!complete(r)) return false;
    Eraser cuts;
    cuts.start(e.count);
    foreach (i; 0 .. n)
        cuts.sweep(items,points[i ? i-1 : 0],points[i],diameter,&parts);
    uint seed;
    if (!cuts.build(items,next.items,e.copySeed(),seed,next.layers.page)) return false;
    next.count = cuts.count();
    result.applied = true;
    ObjectIndex originals;
    originals.build(e.strokes[0..e.count]);
    foreach (i; 0 .. next.count)
    {
        const original = originals.find(next.items[i].id);
        if (original < 0 || parts.has(original)) result.survivors.add(i);
    }
    return true;
}

private bool editLayer(ref Reader r, ref Document next, ref const Editor e, ref bool locked,
                       out LayerCopy copied)
{
    const id = r.number(uint.max-1);
    const action = r.token();
    if (r.failed || !id) return false;
    const rank = next.layers.find(id);
    if (rank >= 0 && next.layers.rows[rank].locked &&
        !equal(action,"collapse") && !equal(action,"expand"))
    {
        locked = true;
        return false;
    }
    if (equal(action,"previous-variant") || equal(action,"next-variant"))
    {
        if (!complete(r)) return false;
        uint target;
        const status = next.layers.adjacentVariant(id,equal(action,"previous-variant"),next.content(),target);
        if (status == Placement.locked) locked = true;
        return status == Placement.ready &&
            next.layers.edit(next.items[0..next.count],LayerOp.showOnly,target,ObjectName.init);
    }
    if (equal(action,"duplicate") || equal(action,"duplicate-folder"))
    {
        if (!complete(r)) return false;
        uint seed;
        const status = e.duplicateInto(id,equal(action,"duplicate-folder"),next.layers,next.items,seed,copied);
        if (status == CopyStatus.locked) locked = true;
        if (status != CopyStatus.ready) return false;
        next.count += copied.end-copied.start;
        return true;
    }
    const above = equal(action,"above") || equal(action,"folder-above");
    const below = equal(action,"below") || equal(action,"folder-below");
    if (above || below)
    {
        const target = r.number(uint.max-1);
        if (!complete(r) || !target) return false;
        const whole = equal(action,"folder-above") || equal(action,"folder-below");
        int boundary;
        const result = next.layers.reorder(LayerOrder(id,target,above,whole),boundary);
        if (result == Placement.locked) locked = true;
        if (result == Placement.unchanged) return true;
        return result == Placement.ready && next.layers.regroup(next.items[0..next.count]);
    }
    if (equal(action,"blend"))
    {
        Blend mode;
        return readBlend(r.token(),mode) && complete(r) &&
            next.layers.setBlend(next.items[0..next.count],id,mode);
    }
    if (equal(action,"opacity"))
    {
        const percent = r.number(100);
        return complete(r) && next.layers.setOpacity(next.items[0..next.count],id,percent);
    }
    LayerOp op;
    ObjectName name = 0;
    uint[maxCurves] ids = void;
    int n;
    if (equal(action,"add") || equal(action,"rename") || equal(action,"folder") || equal(action,"rename-folder"))
    {
        op = equal(action,"add") ? LayerOp.add : equal(action,"rename") ? LayerOp.rename :
             equal(action,"folder") ? LayerOp.folder : LayerOp.renameFolder;
        if (!r.name(name)) return false;
    }
    else if (equal(action,"assign"))
    {
        op = LayerOp.assign;
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        foreach (i; 0 .. e.count) if (parts.has(i)) ids[n++] = e.strokes[i].id;
    }
    else if (equal(action,"hide") || equal(action,"show"))
    {
        if (rank < 0 || !complete(r)) return false;
        if (next.layers.rows[rank].hidden == equal(action,"hide")) return true;
        op = LayerOp.visibility;
    }
    else if (equal(action,"show-only")) op = LayerOp.showOnly;
    else if (equal(action,"hide-folder")) op = LayerOp.hideFolder;
    else if (equal(action,"show-folder")) op = LayerOp.showFolder;
    else if (equal(action,"raise-folder")) op = LayerOp.raiseFolder;
    else if (equal(action,"lower-folder")) op = LayerOp.lowerFolder;
    else if (equal(action,"unfile")) op = LayerOp.unfile;
    else if (equal(action,"collapse")) op = LayerOp.collapse;
    else if (equal(action,"expand")) op = LayerOp.expand;
    else if (equal(action,"dissolve")) op = LayerOp.dissolve;
    else if (equal(action,"mask")) op = LayerOp.mask;
    else if (equal(action,"conceal")) op = LayerOp.conceal;
    else if (equal(action,"reveal")) op = LayerOp.reveal;
    else if (equal(action,"release")) op = LayerOp.releaseMask;
    else if (equal(action,"clip")) op = LayerOp.clip;
    else if (equal(action,"unclip")) op = LayerOp.unclip;
    else if (equal(action,"raise")) op = LayerOp.raise;
    else if (equal(action,"lower")) op = LayerOp.lower;
    else if (equal(action,"remove")) op = LayerOp.remove;
    else if (equal(action,"lock")) op = LayerOp.lock;
    else return false;
    if (!complete(r)) return false;
    if (op == LayerOp.showOnly && next.layers.variantStatus(id,next.content()) == Placement.locked)
    {
        locked = true;
        return false;
    }
    if (op == LayerOp.hideFolder || op == LayerOp.showFolder ||
        op == LayerOp.raiseFolder || op == LayerOp.lowerFolder)
    {
        if (rank < 0 || !next.layers.rows[rank].folder[0]) return false;
        foreach (i; next.layers.folderBottom(rank) .. next.layers.folderTop(rank)+1)
            if (next.layers.rows[i].locked) { locked = true; return false; }
    }
    if (!next.layers.edit(next.items[0..next.count],op,id,name,ids[0..n])) return false;
    // A locked mask also inherits its owner's folder eye. Check membership
    // edits as well as direct visibility requests, even for empty masks.
    foreach (i; 0 .. e.layers.count) if (e.layers.rows[i].locked)
    {
        const j = next.layers.find(e.layers.rows[i].id);
        if (j < 0 || next.layers.rows[next.layers.artwork(j)].folderHidden !=
                     e.layers.rows[e.layers.artwork(i)].folderHidden)
        { locked = true; return false; }
    }
    return true;
}

// Commands operate on a private candidate. Only valid, saved changes reach
// the canvas. No client command takes a filename or invokes an external tool.
private bool modify(ref Reader r, ref Document next, ref const Editor e, ref Session session,
                    out string error, out Members copySources, out int penciled, out EraseResult erased, out int insertion,
                    out LayerCopy copied)
{
    bool locked;
    scope(exit) if (locked) error = "locked";
    auto op = r.token();
    if (equal(op,"variants"))
    {
        uint[maxVariantFolders] ids;
        const count = r.number(maxVariantFolders);
        if (!count || r.failed) return false;
        foreach (ref id; ids[0..count]) id = r.number(uint.max-1);
        if (!complete(r)) return false;
        const status = next.layers.setVariants(next.items[0..next.count],ids[0..count]);
        if (status == Placement.locked) locked = true;
        return status == Placement.ready || status == Placement.unchanged;
    }
    if (equal(op,"resize"))
    {
        Page target;
        target.width = r.number(maxPageEdge);
        target.height = r.number(maxPageEdge);
        const name = r.token();
        const fit = !complete(r);
        if (fit && (!r.take("fit") || !complete(r))) return false;
        foreach (i,key; resizeNames) if (equal(name,key))
        {
            const status = e.prepareResize(target,cast(ResizeAnchor)i,next.items[0..next.count],fit);
            final switch (status)
            {
                case ResizeResult.resized: next.layers.page = target; return true;
                case ResizeResult.unchanged: return true;
                case ResizeResult.locked: locked = true; return false;
                case ResizeResult.wouldCrop: error = "would-crop"; return false;
                case ResizeResult.range: error = "out-of-range"; return false;
                case ResizeResult.tooWide: error = "stroke-too-wide"; return false;
                case ResizeResult.invalid: return false;
            }
        }
        return false;
    }
    if (equal(op,"canvas"))
    {
        // Never clear or move the artist's work to satisfy a size request.
        if (next.count) return false;
        Page canvas;
        canvas.width = r.number(maxPageEdge);
        canvas.height = r.number(maxPageEdge);
        if (!complete(r) || !canvas.valid()) return false;
        foreach (ref row; next.layers.rows[0..next.layers.count])
            if (row.locked) { locked = true; return false; }
        next.layers.page = canvas;
        return true;
    }
    if (equal(op,"layer")) return editLayer(r,next,e,locked,copied);
    const explicitLayer = equal(op,"on");
    uint layer = next.layers.preferred();
    if (explicitLayer)
    {
        layer = r.number(uint.max-1);
        op = r.token();
        if (r.failed || !(equal(op,"put") || equal(op,"pencil") || equal(op,"brush-stroke"))) return false;
    }
    if (explicitLayer || equal(op,"pencil") || equal(op,"brush-stroke"))
    {
        const rank = next.layers.find(layer);
        if (rank < 0) return false;
        if (next.layers.rows[rank].locked) { locked = true; return false; }
        if (!next.layers.writable(layer)) return false;
    }
    if (equal(op,"erase")) return eraseStroke(r,next,e,erased,locked);
    if (equal(op,"brush-stroke") || equal(op,"pencil"))
    {
        const preset = equal(op,"brush-stroke");
        const slot = preset ? r.number(brushCount) : 0;
        if ((preset && !slot) || r.failed) return false;
        if (!drawPencil(r,next,e.copySeed(),penciled,preset ? &e.brushes.slots[slot-1] : null)) return false;
        insertion = next.layers.place(next.items[0..next.count],e.count,layer);
        return insertion >= 0;
    }
    if (equal(op,"copy-view"))
    {
        if (!session.guides.valid() || !readSet(r,e,copySources,locked)) return false;
        const columns = r.number(4);
        const from = readView(r);
        const to = readView(r);
        if (!complete(r) || columns < 2 || from < 0 || to < 0 || from == to ||
            from >= columns || to >= columns) return false;
        const g = session.guides.figures;
        if (g.columns != columns) { error = "guide-changed"; return false; }
        const items = e.strokes[0..e.count];
        if (sourceColumn(copySources.bounds(items),next.layers.page,g) != from)
        {
            error = "wrong-view";
            return false;
        }
        Selection copies;
        uint seed;
        if (!columnCopies(items,next.items,copySources,next.layers.page,g,to,e.copySeed(),copies,seed)) return false;
        next.count += copySources.count;
        return true;
    }
    if (equal(op,"position-set"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const mode = r.token();
        const target = r.point();
        if (!complete(r) || !(equal(mode,"center") || equal(mode,"upper-left"))) return false;
        auto items = next.items[0..next.count];
        foreach (i, ref s; items)
            if (parts.has(cast(int)i) && (!s.editable() || s.maskFor)) return false;
        const b = parts.bounds(items);
        Mapping m;
        m.page = next.layers.page;
        m.offset = minus(target,equal(mode,"center") ? b.center() : Point(b.left,b.top));
        if (m.offset == Point.init) return true;
        if (!parts.apply(items,items,m)) { error = "out-of-range"; return false; }
        return true;
    }
    if (equal(op,"repeat-grid") || equal(op,"repeat-ring"))
    {
        if (!readSet(r,e,copySources,locked)) return false;
        RepeatPlan plan;
        if (equal(op,"repeat-grid"))
        {
            plan.columns = r.number(maxCurves);
            const rows = r.number(maxCurves);
            plan.total = plan.columns*rows;
            plan.step = r.point();
            if (!plan.columns || !rows || !plan.validGrid()) return false;
        }
        else
        {
            plan.radial = true;
            plan.total = r.number(maxCurves);
            plan.pivot = r.point();
            if (!inPage(plan.pivot,next.layers.page)) return false;
        }
        if (!complete(r) || plan.total < 2) return false;
        if (plan.total-1 > (maxCurves-e.count)/copySources.count)
        {
            error = "repeat-full";
            return false;
        }
        Selection copies;
        uint seed;
        if (!repeatCopies(e.strokes[0..e.count],next.items,copySources,next.layers.page,
                          plan,e.copySeed(),copies,seed))
        {
            error = "repeat-outside";
            return false;
        }
        insertion = e.count;
        next.count += copies.parts.count;
        return true;
    }
    if (equal(op,"mirror-copy"))
    {
        if (!readSet(r,e,copySources,locked)) return false;
        const direction = r.token();
        MirrorAxis axis;
        axis.page = next.layers.page;
        axis.center(equal(direction,"horizontal"));
        if (!axis.horizontal && !equal(direction,"vertical")) return false;
        r.skip();
        if (r.pos < r.text.length) axis.position = r.number(axis.extent());
        Selection copies;
        uint seed;
        if (!complete(r) || !reflectCopies(e.strokes[0..e.count],next.items,copySources,axis,
                                           e.copySeed(),copies,seed)) return false;
        next.count += copySources.count;
        return true;
    }
    if (equal(op,"align-guide")) return alignGuide(r,next,e,session.guides,locked,error);
    if (equal(op,"transform-set")) return transformSet(r,next,e,locked);
    if (equal(op,"parts"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const key = r.token();
        int mode = -1;
        foreach (i,k; partKeys) if (equal(key,k)) mode = cast(int)i;
        if (mode<0) return false;
        Component spec;
        if (mode==PartAction.create)
        {
            const kind = r.token();
            foreach (i,k; attachmentKeys) if (equal(kind,k)) spec.kind = cast(Attachment)i;
            spec.width = r.number(320);
            spec.spacing = r.number(160);
            spec.density = r.number(12);
            spec.gravity = r.number(100);
            const offset = r.point();
            if (!(offset.x>=-8192 && offset.x<=8192 && offset.y>=-8192 && offset.y<=8192) ||
                offset.x!=cast(int)offset.x || offset.y!=cast(int)offset.y) return false;
            spec.dx = cast(int)offset.x;
            spec.dy = cast(int)offset.y;
        }
        auto seed = e.copySeed();
        const old = next.count;
        if (!complete(r) || !changeParts(next.items,next.count,parts,cast(PartAction)mode,spec,next.layers,seed,insertion))
            return false;
        penciled = next.count-old;
        return true;
    }
    if (equal(op,"lighting"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        LightChange change;
        const action = r.token();
        int mode = -1;
        foreach (j,k; lightActions) if (equal(action,k)) mode = cast(int)j;
        if (mode < 0) return false;
        change.operation = cast(LightOp)mode;
        if (mode == LightOp.shade || mode == LightOp.linked)
        {
            const material = r.token();
            foreach (j,k; finishKeys) if (equal(material,k)) change.recipe.material = cast(Finish)j;
            if (change.recipe.material == Finish.none) return false;
            static foreach (i,f; lightFields)
                __traits(getMember,change.recipe,f) = r.number(lightMax[i]);
            r.skip();
            if (r.pos < r.text.length)
            {
                if (!r.rgb(change.recipe.base)) return false;
                change.useColor = true;
            }
        }
        return complete(r) && change.apply(next.items[0..next.count],parts);
    }
    if (equal(op,"replace-color"))
    {
        Members parts;
        ColorReplacement change;
        if (!readSet(r,e,parts,locked) || !readPaintColor(r,change.channel,change.source) ||
            !r.rgb(change.target) || !complete(r) || !change.valid()) return false;
        auto items = next.items[0..next.count];
        foreach (i, ref s; items)
            if (parts.has(cast(int)i) && !usesColor(s,change.channel,change.source))
            {
                error = "color-mismatch";
                return false;
            }
        foreach (i, ref s; items)
            if (parts.has(cast(int)i) && !change.apply(s)) return false;
        return true;
    }
    if (equal(op,"resize-objects"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const axis = r.token();
        const both = equal(axis,"both");
        const w = both || equal(axis,"width");
        const h = both || equal(axis,"height");
        SelectionSize size;
        if (w) size.width = r.number(maxPageEdge);
        if (h) size.height = r.number(maxPageEdge);
        if (!complete(r) || (!w && !h) || (w && !size.width) || (h && !size.height)) return false;
        const items = e.scene();
        const result = size.apply(items,next.items[0..next.count],parts,parts.bounds(items),e.layers.page);
        if (result == AlignResult.degenerate) error = "zero-size";
        if (result == AlignResult.outside) error = "size-limit";
        return result == AlignResult.moved || result == AlignResult.unchanged;
    }
    if (equal(op,"distribute"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const key = r.token();
        const gaps = !complete(r);
        if (gaps && (!r.take("gaps") || !complete(r))) return false;
        const axis = equal(key,"horizontal") ? (gaps ? ObjectSpacing.horizontalGaps : ObjectSpacing.horizontal) :
                     equal(key,"vertical") ? (gaps ? ObjectSpacing.verticalGaps : ObjectSpacing.vertical) : ObjectSpacing.none;
        const result = distributeObjects(e.scene(),next.items[0..next.count],parts,axis,e.layers.page);
        if (result == AlignResult.crowded) error = "crowded";
        if (result == AlignResult.outside) error = "out-of-range";
        return result == AlignResult.moved || result == AlignResult.unchanged;
    }
    if (equal(op,"align-objects") || equal(op,"match-size"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const reference = e.find(r.number(uint.max-1));
        const key = r.token();
        if (!complete(r)) return false;
        if (equal(op,"match-size"))
        {
            const dimensions = equal(key,"width") ? SizeMatch.width : equal(key,"height") ? SizeMatch.height :
                               equal(key,"both") ? SizeMatch.both : SizeMatch.none;
            const size = matchObjectSizes(e.scene(),next.items[0..next.count],parts,reference,dimensions,e.layers.page);
            if (size == AlignResult.degenerate) error = "zero-size";
            if (size == AlignResult.outside) error = "size-limit";
            return size == AlignResult.moved || size == AlignResult.unchanged;
        }
        static immutable string[7] keys = ["left","center-x","right","top","center-y","bottom","center"];
        static assert(keys.length == ObjectAlignment.max);
        ObjectAlignment target;
        foreach (i, label; keys)
            if (equal(key,label)) target = cast(ObjectAlignment)(i+1);
        const status = alignObjects(e.scene(),next.items[0..next.count],parts,reference,target,e.layers.page);
        if (status == AlignResult.outside) error = "out-of-range";
        return status == AlignResult.moved || status == AlignResult.unchanged;
    }
    if (equal(op,"adjust-tone") || equal(op,"shift-hue") || equal(op,"adjust-saturation"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const mode = r.token();
        const hue = equal(op,"shift-hue");
        const saturation = equal(op,"adjust-saturation");
        const amount = cast(int)r.number(hue ? 180 : 100);
        const channel = r.token();
        const both = equal(channel,"both");
        const positive = hue ? equal(mode,"positive") : saturation ? equal(mode,"increase") : equal(mode,"lighten");
        const negative = hue ? equal(mode,"negative") : saturation ? equal(mode,"decrease") : equal(mode,"darken");
        const line = both || equal(channel,"stroke"), fill = both || equal(channel,"fill");
        if (!complete(r) || (!positive && !negative) || !amount || (!line && !fill)) return false;
        const change = positive ? amount : -amount;
        auto items = next.items[0..next.count];
        const available = toneChannels(items,parts);
        if (!(line && available.stroke) && !(fill && available.fill))
        {
            error = "needs-paint";
            return false;
        }
        foreach (i, ref s; items) if (parts.has(cast(int)i))
        {
            if (hue) HueShift(change,line,fill).apply(s);
            else if (saturation) Saturation(change,line,fill).apply(s);
            else Tone(change,line,fill).apply(s);
        }
        return true;
    }
    if (equal(op,"gradient-axis"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const start = r.point();
        const end = r.point();
        if (!complete(r)) return false;
        auto items = next.items[0..next.count];
        if (!editableGradients(items,parts)) { error = "needs-gradients"; return false; }
        return setGradientAxis(items,parts,start,end);
    }
    if (equal(op,"match-appearance"))
    {
        const source = e.find(r.number(uint.max-1));
        if (r.failed || source < 0) return false;
        if (e.strokes[source].frozen()) { locked = true; return false; }
        Members parts;
        if (!readSet(r,e,parts,locked) || !complete(r) || parts.has(source)) return false;
        final switch (applyAppearance(next.items[0..next.count],parts,e.strokes[source]))
        {
            case AppearanceResult.invalid: return false;
            case AppearanceResult.kind: error = "appearance-kind"; return false;
            case AppearanceResult.range: error = "out-of-range"; return false;
            case AppearanceResult.same:
            case AppearanceResult.changed: return true;
        }
    }
    if (equal(op,"reverse-gradients") || equal(op,"match-stops"))
    {
        const match = equal(op,"match-stops");
        int source = -1;
        if (match)
        {
            source = e.find(r.number(uint.max-1));
            if (r.failed || source < 0) return false;
            if (e.strokes[source].frozen()) { locked = true; return false; }
        }
        Members parts;
        if (!readSet(r,e,parts,locked) || !complete(r) || (match && !parts.add(source))) return false;
        auto items = next.items[0..next.count];
        if (match ? !matchStops(items,parts,source) : !reverseFills(items,parts))
        {
            error = "needs-gradients";
            return false;
        }
        return true;
    }
    if (equal(op,"coat"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        const mode = r.token();
        const share = equal(mode,"shared");
        return (share || equal(mode,"separate")) && complete(r) &&
            assignCoat(next.items[0..next.count],parts,share);
    }
    if (equal(op,"group"))
    {
        Members parts;
        if (!readSet(r,e,parts,locked)) return false;
        ObjectName value = 0;
        r.skip();
        if (r.pos < r.text.length && r.text[r.pos] == '-')
        {
            if (!r.take("-")) return false;
        }
        else if (!r.name(value)) return false;
        if (!complete(r)) return false;
        foreach (i; 0 .. next.count) if (parts.has(i)) next.items[i].group = value;
        return true;
    }
    if (equal(op,"put"))
    {
        Stroke item;
        if (!r.item(item,RecordForm.either,next.layers.page,true) || !complete(r)) return false;
        int target = e.find(item.id);
        // Only the person in the app can remove a lock. A replacement
        // changes content in place without accidentally revealing a part.
        if (item.locked || (target >= 0 && e.strokes[target].frozen()))
        {
            locked = true;
            return false;
        }
        if (target >= 0)
        {
            if (explicitLayer || e.strokes[target].layerHidden) return false;
            item.layer = e.strokes[target].layer;
            item.hidden = e.strokes[target].hidden;
            item.group = e.strokes[target].group;
            if (!item.closed()) item.coat = e.strokes[target].coat;
        }
        if (target < 0)
        {
            if (next.count == maxCurves || item.coat) return false;
            target = next.layers.insertion(next.content(),layer);
            if (target < 0) return false;
            for (int i = next.count; i > target; --i) next.items[i] = next.items[i-1];
            ++next.count;
            item.layer = layer;
        }
        next.layers.bind(next.layers.find(item.layer),item);
        next.items[target] = item;
        return true;
    }
    const id = r.number(uint.max-1);
    const index = e.find(id);
    if (!id || index < 0) return false;
    auto s = &next.items[index];
    if (s.frozen()) { locked = true; return false; }
    if (s.layerHidden) return false;
    if (equal(op,"visible"))
    {
        const value = r.token();
        if (equal(value,"on")) s.hidden = false;
        else if (equal(value,"off")) s.hidden = true;
        else return false;
    }
    else if (equal(op,"remove"))
    {
        foreach (j; index+1 .. next.count) next.items[j-1] = next.items[j];
        --next.count;
    }
    else if (equal(op,"order"))
    {
        const to = r.number(next.count-1);
        if (r.failed || next.items[to].layer != s.layer) return false;
        moveTo(next.items[0..next.count],index,to);
    }
    else if (equal(op,"rename"))
    {
        s.name[] = 0;
        if (!r.name(s.name)) return false;
    }
    else if (equal(op,"pick"))
    {
        const target = r.token();
        const isStop = equal(target,"stop");
        const stroke = equal(target,"stroke");
        if (!isStop && !stroke && !equal(target,"fill")) return false;
        const stop = isStop ? r.number(maxStops) : 0;
        SampleRequest sample;
        if ((isStop && !stop) || !sample.parse(r,e.layers.page)) return false;
        Pixel pixel;
        if (!session.sampleAt(sample,e,pixel)) { error = "render-failed"; return false; }
        if (!pixel.alpha) { error = "empty"; return false; }
        if (!Editor.pickColor(*s,stroke ? Channel.stroke : Channel.fill,stop,pixel.rgb)) return false;
    }
    else if (equal(op,"preset"))
    {
        const page = readPage(r,e);
        const target = r.token();
        const slot = r.number(16);
        if (!page || r.failed || !slot) return false;
        if (equal(target,"gradient"))
        {
            if (slot > presetCount || !page.ramps[slot-1].apply(*s)) return false;
        }
        else if (equal(target,"stroke")) s.style.paint.set(Channel.stroke,page.colors[slot-1]);
        else if (equal(target,"fill") && s.closed()) s.style.paint.set(Channel.fill,page.colors[slot-1]);
        else return false;
    }
    else if (equal(op,"stops"))
    {
        if (!s.closed() || !r.readStops(s.gradient,s.style.paint.fill,false)) return false;
    }
    else if (equal(op,"gradient"))
    {
        const previous = s.gradient;
        if (!s.closed() || !r.readGradient(s.gradient)) return false;
        if (s.gradient.active())
        {
            r.skip();
            if (r.pos < r.text.length && r.text[r.pos] == '#' && !r.rgb(s.style.paint.fill)) return false;
            r.skip();
            if (r.pos < r.text.length)
            {
                if (!r.take("stops") || !r.readStops(s.gradient,s.style.paint.fill,true)) return false;
            }
            else if (previous.active())
            {
                s.gradient.startOpacity = previous.startOpacity;
                s.gradient.endOpacity = previous.endOpacity;
                s.gradient.interior = previous.interior;
                s.gradient.middle = previous.middle;
            }
            s.style.paint.solid = true;
        }
    }
    else if (equal(op,"opacity"))
    {
        const channel = r.token();
        const percent = r.number(100);
        if (r.failed) return false;
        if (equal(channel,"stroke")) s.style.paint.setOpacity(Channel.stroke,percent);
        else if (equal(channel,"fill") && s.closed()) s.style.paint.setOpacity(Channel.fill,percent);
        else return false;
    }
    else if (equal(op,"apply-brush"))
    {
        const slot = r.number(brushCount);
        if (!slot || r.failed || !e.brushes.slots[slot-1].apply(*s)) return false;
    }
    else if (equal(op,"dynamics"))
    {
        if (s.hidden || s.closed()) return false;
        auto d = s.dynamics;
        uint seen;
        for (;;)
        {
            r.skip();
            if (r.pos == r.text.length) break;
            const key = r.token();
            if (equal(key,"reset"))
            {
                if (seen || !complete(r)) return false;
                d = Dynamics.init;
                seen = 1;
                break;
            }
            int field = -1;
            foreach (j,k; ["levels","stops","response","floor","entry","exit","variation","seed"])
                if (equal(key,k)) field = cast(int)j;
            if (field < 0 || (seen & (1u<<field))) return false;
            seen |= 1u<<field;
            if (field == 0) foreach (ref v; d.levels) v = cast(ubyte)r.number(100);
            else if (field == 1) foreach (ref v; d.stops) v = cast(ubyte)r.number(100);
            else
            {
                ubyte*[6] p = [&d.response,&d.floor,&d.entry,&d.exit,&d.variation,&d.seed];
                *p[field-2] = cast(ubyte)r.number(100);
            }
            if (r.failed) return false;
        }
        if (!seen || !d.valid()) return false;
        s.dynamics = d;
    }
    else if (equal(op,"pressure"))
    {
        if (s.hidden || s.closed()) return false;
        Pressure p;
        foreach (ref level; p.levels) level = cast(ubyte)r.number(100);
        if (r.failed || !p.valid(false)) return false;
        s.pressure = p;
    }
    else if (equal(op,"width"))
    {
        s.style.width = r.lineWidth();
        if (s.style.width < minWidth) return false;
    }
    else if (equal(op,"taper"))
    {
        const profile = r.token();
        bool found;
        foreach (j,p; profiles) if (equal(profile,p))
        {
            s.style.profile = cast(Profile)j;
            s.resetTaper();
            found = true;
        }
        if (!found || s.closed()) return false;
    }
    else if (equal(op,"stroke") || equal(op,"fill"))
    {
        auto paint = &s.style.paint;
        if (equal(op,"stroke"))
        {
            if (!r.paint(paint.stroke,paint.outline)) return false;
        }
        else if (!r.paint(paint.fill,paint.solid)) return false;
        if (!paint.outline && (!paint.solid || !s.closed())) return false;
    }
    else if (equal(op,"bend"))
    {
        if (!s.editable()) return false;
        const edge = r.number(s.closed() ? s.loop.count-1 : 0);
        const t = r.decimal();
        const delta = r.point();
        if (!complete(r) || !bendEdge(*s,edge,t,delta)) return false;
    }
    else if (equal(op,"node"))
    {
        if (!s.closed()) return false;
        const i = r.number(s.loop.count-1);
        auto action = r.token();
        NodeOp choice;
        if (equal(action,"split")) choice = NodeOp.split;
        else if (equal(action,"smooth")) choice = NodeOp.smooth;
        else if (equal(action,"corner")) choice = NodeOp.corner;
        else if (equal(action,"straighten")) choice = NodeOp.straighten;
        else if (equal(action,"remove")) choice = NodeOp.remove;
        else return false;
        const t = choice == NodeOp.split ? r.decimal() : 0.0;
        if (r.failed || !refine(s.loop,choice,i,t,next.layers.page)) return false;
    }
    else if (equal(op,"transform"))
    {
        Mapping m;
        m.page = next.layers.page;
        m.sx = r.decimal();
        m.sy = r.decimal();
        const degrees = r.decimal();
        if (r.failed || degrees < -3600 || degrees > 3600) return false;
        m.angle(degrees);
        r.skip();
        m.pivot = r.pos == r.text.length ? boundsOf(*s).center() : r.point();
        if (r.failed || !m.apply(*s,*s)) return false;
    }
    else if (equal(op,"move"))
    {
        auto d = r.point();
        if (r.failed || !s.gradient.shift(d)) return false;
        if (s.closed())
        {
            foreach (i; 0 .. s.loop.count)
            {
                auto p = &s.loop.nodes[i];
                p.shift(d);
                if (!inPage(p.anchor,next.layers.page)) return false;
            }
        }
        else
        {
            s.a=plus(s.a,d); s.b=plus(s.b,d); s.h1=plus(s.h1,d); s.h2=plus(s.h2,d);
            if (!inPage(s.a,next.layers.page) || !inPage(s.b,next.layers.page)) return false;
        }
    }
    else
    {
        const i = r.number(s.closed() ? s.loop.count-1 : 1);
        const point = r.point();
        if (r.failed) return false;
        if (equal(op,"anchor"))
        {
            if (!positionAnchor(*s,i,point,next.layers.page)) return false;
        }
        else
        {
            const kind = equal(op,"in") ? PointKind.incoming : equal(op,"out") ? PointKind.outgoing : PointKind.anchor;
            if (kind == PointKind.anchor) return false;
            HandleLink link;
            r.skip();
            if (r.pos < r.text.length)
            {
                const mode = r.token();
                if (equal(mode,"link")) link = HandleLink.aligned;
                else if (equal(mode,"mirror")) link = HandleLink.mirrored;
                else return false;
            }
            if (!positionHandle(*s,i,kind,point,link)) return false;
        }
    }
    return complete(r);
}

// Capture the workspace options once on the window thread. Derive every
// document coordinate from the same page that supplies the drawing revision.
struct GuideState
{
    FigureGuides figures;
    Landmarks landmarks;
    bool visible, marksVisible;
    FaceGuides face;
    bool faceVisible;

    bool valid() const
    {
        return figures.valid() && landmarks.valid() && face.valid() && (visible || (!marksVisible && !faceVisible));
    }

    void write(ref Writer w, Page page, bool includeFace, bool eyeCenters) const
    {
        w.add(" guides canvas "); w.number(page.width); w.put(' '); w.number(page.height);
        w.add(" visible "); w.number(visible);
        w.add(" columns "); w.number(figures.columns);
        w.add(" halves "); w.number(figures.halves);
        w.add(" margin "); w.number(figures.margin);
        w.add(" divisions "); w.number(figures.subdivisions);
        w.add(" landmarks "); w.number(marksVisible);
        w.add(" axes");
        foreach (i; 0 .. figures.columns) { w.put(' '); w.decimal(figures.axis(page,i)); }
        w.add(" levels");
        foreach (i; 0 .. figures.halves+1) { w.put(' '); w.decimal(figures.level(page,i)); }
        static immutable string[Landmarks.count] names = [" shoulders "," waist "," hips "," knees "];
        foreach (i,p; landmarks.percent)
        {
            w.add(names[i]); w.number(p); w.put(' ');
            w.decimal(landmarks.level(page,figures,cast(int)i));
        }
        // Keep the original reply exact for clients with a fixed grammar.
        if (!includeFace) return;
        w.add(" face "); w.number(faceVisible);
        foreach (i,key; [" eyes "," nose "," mouth "])
        {
            w.add(key); w.number(face.percent[i]); w.put(' ');
            w.decimal(face.level(page,figures,cast(int)i));
        }
        if (eyeCenters)
        {
            w.add(" spacing "); w.number(face.spacing);
            w.add(" left-eye "); w.decimal(face.eyeX(page,figures,false));
            w.add(" right-eye "); w.decimal(face.eyeX(page,figures,true));
        }
    }
}

// A snapshot of the last accepted edit. Keep only page coordinates so
// inspecting a change never replaces the artist's selection or Undo state.
struct LiveArea
{
    Page page;
    Bounds paths;
    double width = 0;

    bool available(Page current) const { return page == current && paths.left <= paths.right; }

    bool frame(ref View view) const
    {
        return available(view.page) && paths.frame(view,width);
    }

    // Inspect the first change with some context. Then move only if the
    // edited shape reaches the edge, preserving the artist's zoom when it fits.
    bool follow(ref View view, bool first) const
    {
        auto framed = view;
        if (!frame(framed)) return false;
        if (!first)
        {
            const corner = view.screen(Point(paths.left,paths.top));
            const end = view.screen(Point(paths.right,paths.bottom));
            const inset = 24 + width*view.scale()/2;
            if (corner.x >= inset && corner.y >= view.top+inset &&
                end.x <= view.width-inset && end.y <= view.top+view.height-inset) return true;
        }
        const limit = first && view.scale() < 4 ? 4*view.pixelRatio : view.zoom;
        if (framed.zoom > limit) framed.zoom = limit;
        view = framed;
        return true;
    }

    private void includeStroke(ref const Stroke s)
    {
        if (s.invisible()) return;
        const b = boundsOf(s);
        paths.includePoint(Point(clamp(b.left,0,page.width),clamp(b.top,0,page.height)));
        paths.includePoint(Point(clamp(b.right,0,page.width),clamp(b.bottom,0,page.height)));
        if (s.style.paint.outline && s.style.width > width) width = s.style.width;
    }

    void capture(ref const Editor e, const(Stroke)[] items, Page current)
    {
        this = LiveArea.init;
        page = current;
        bool[maxCurves] retained;
        int[maxCurves] prior = void;
        ObjectIndex previous;
        previous.build(e.strokes[0..e.count]);
        int high = -1;
        foreach (i, ref s; items)
        {
            const k = previous.find(s.id);
            prior[i] = k;
            if (k < 0) { includeStroke(s); continue; }
            retained[k] = true;
            const old = &e.strokes[k];
            if (s.invisible()) includeStroke(*old);
            else if (s != *old || k < high) includeStroke(s);
            if (k > high) high = k;
        }
        // A rank shift due only to insertion or removal is not a reorder.
        // Include both ends of a crossing between existing objects.
        int low = e.count;
        foreach_reverse (i, ref s; items)
        {
            const k = prior[i];
            if (k < 0) continue;
            if (k > low) includeStroke(s);
            if (k < low) low = k;
        }
        foreach (i; 0 .. e.count) if (!retained[i]) includeStroke(e.strokes[i]);
    }
}

// Synchronous host hook. It may show a comparison, never edit the drawing.
alias ShowExpression = bool delegate(const(uint)[]);

// Work on copies only. A raw component shows its own paint, including
// mask ink, without inheriting the surrounding composite or row effects.
private void detachRow(ref Stroke s)
{
    s.layerMask = Mask.none;
    s.maskFor = 0;
    s.clipBase = 0;
    s.layerBlend = Blend.normal;
    s.layerOpacity = 100;
}

private struct Isolation
{
    enum Kind { path, group, layer, mask }
    Kind kind;
    uint id;

    bool read(ref Reader r)
    {
        const word = r.token();
        if (equal(word,"path")) kind = Kind.path;
        else if (equal(word,"group")) kind = Kind.group;
        else if (equal(word,"layer")) kind = Kind.layer;
        else if (equal(word,"mask")) kind = Kind.mask;
        else return false;
        id = r.number(uint.max-1);
        return id != 0 && !r.failed;
    }

    bool extract(ref Editor e, ref Document scratch) const
    {
        const member = kind == Kind.group ? e.find(id) : -1;
        if (kind == Kind.group && (member < 0 || !e.strokes[member].groupName.length ||
            e.strokes[member].invisible() || e.strokes[member].maskFor)) return false;
        scratch.count = 0;
        foreach (ref s; e.scene())
        {
            if (s.invisible()) continue;
            final switch (kind)
            {
                case Kind.path: if (s.id != id) continue; break;
                case Kind.group: if (s.maskFor || s.group != e.strokes[member].group) continue; break;
                case Kind.layer: if (s.layer != id || s.maskFor) continue; break;
                case Kind.mask: if (s.layer != id || !s.maskFor) continue; break;
            }
            auto copy = &scratch.items[scratch.count++];
            *copy = s;
            detachRow(*copy);
        }
        return scratch.count != 0;
    }
}

struct Session
{
    LiveArea lastEdit;
    GuideState guides;
    PoseEditor* pose;
    uint revision;
    uint updates;
    Disk disk;
    Page incomingPage; // Reported only while the parsed replacement has a different canvas.
    // Only the active request owns scratch space. A pending correction
    // stays separate because the native comparison can outlive a request.
    private Block scratch;
    version (HistoryFaultTests) bool denyScratch;
    private bool reserveScratch()
    {
        version (HistoryFaultTests) if (denyScratch) return false;
        return scratch.allocate(Document.sizeof);
    }
    private @property ref Document next() { return *cast(Document*)scratch.bytes.ptr; }
    size_t scratchBytes() const { return scratch.bytes.length; }
    // Never use the pending drawing as the ordinary Live scratch buffer.
    // The comparison pane can hold its address across unrelated inspections.
    Document proposed;
    uint proposalId;
    bool proposalShown;
    StripRenderer tile;
    private uint proposalSerial, approvedRevision;
    private ulong approvedHistory;
    private CorrectionImages proof;
    private Members changedPaths;

    void discardProposal()
    {
        proposalId = approvedRevision = 0;
        proposalShown = false;
        proof.clear();
    }

    PageRegion proposalRegion() const { return proof.region; }

    bool currentProposal(ref const Editor e) const
    {
        return proposalId && approvedRevision == revision && e.revision() == approvedHistory;
    }

    private string propose(ref Reader r, const(wchar)* path, ref Block baseline, ref Editor e, bool limb)
    {
        if (proposalId) return "proposal-busy";
        const area = PageRegion(r.number(maxPageEdge-1),r.number(maxPageEdge-1),
                                r.number(maxPageEdge),r.number(maxPageEdge));
        const percent = r.number(400);
        Members allowed;
        bool locked;
        if (!area.valid(e.layers.page) || !readSet(r,e,allowed,locked))
            return locked ? "locked" : "invalid";
        foreach (i; 0 .. e.count)
            if (allowed.has(i) && (e.strokes[i].invisible() || (!limb && e.strokes[i].maskFor))) return "invalid";
        if (limb && !limbScope(e.scene(),allowed)) return "invalid";
        const total = limb ? 1u : r.number(64);
        if (!total || r.failed) return "invalid";
        if (!unchanged(path,baseline)) return "conflict";
        proposed.count = e.count;
        proposed.layers = e.layers;
        proposed.items[0..e.count] = e.strokes[0..e.count];
        if (limb)
        {
            const key = r.token();
            auto mode = cast(LimbMode)(-1);
            foreach (i, name; limbModeKeys)
                if (equal(key,name)) mode = cast(LimbMode)i;
            const band = r.number(100);
            const origin = r.point();
            const tip = r.point();
            const dest = r.point();
            const end = r.point();
            LimbWarp warp;
            if (!complete(r) || !warp.configure(e.layers.page,origin,tip,dest,end,mode,band)) return "invalid";
            foreach (i; 0 .. e.count)
                if (allowed.has(i) && !warp.apply(e.strokes[i],proposed.items[i])) return "invalid";
        }
        else foreach (j; 0 .. total)
        {
            r.skip();
            const start = r.pos;
            while (r.pos < r.text.length && r.text[r.pos] != '|') ++r.pos;
            if ((j+1 < total) != (r.pos < r.text.length)) return "invalid";
            auto row = Reader(r.text[start..r.pos]);
            if (r.pos < r.text.length) ++r.pos;
            auto check = row;
            const op = check.token();
            if (!equal(op,"move") && !equal(op,"bend") && !equal(op,"anchor") &&
                !equal(op,"in") && !equal(op,"out")) return "invalid";
            const id = check.number(uint.max-1);
            if (check.failed || !id) return "invalid";
            if (!allowed.has(e.find(id))) return "outside-ids";
            string error;
            Members sources;
            int pencil, insertion;
            EraseResult erased;
            LayerCopy copied;
            if (!modify(row,proposed,e,this,error,sources,pencil,erased,insertion,copied))
                return error.length ? error : "invalid";
        }
        // Check the final candidate independently of the command parser.
        if (proposed.count != e.count || proposed.layers != e.layers) return "outside-ids";
        changedPaths = Members.init;
        foreach (i; 0 .. e.count)
        {
            if (proposed.items[i] == e.strokes[i]) continue;
            if (!allowed.has(i) || proposed.items[i].id != e.strokes[i].id ||
                !changedPaths.add(i)) return "outside-ids";
        }
        if (!changedPaths.count) return "no-visible-change";
        const failure = proof.prepare(tile,preview.render,e.layers.page,e.scene(),proposed.content(),area,percent);
        if (failure.length) return failure;
        if (!unchanged(path,baseline)) { proof.clear(); return "conflict"; }
        approvedHistory = e.revision();
        approvedRevision = revision;
        if (!++proposalSerial) ++proposalSerial;
        proposalId = proposalSerial;
        return null;
    }

    private void describeProposal(ref Writer w)
    {
        answer(w,"ok");
        w.add(" proposed "); w.number(proposalId);
        w.put(' '); w.number(proof.scale);
        w.put(' '); w.number(proof.pixels);
        foreach (rect; [proof.region,proof.changed])
        {
            w.put(' '); w.number(rect.x); w.put(' '); w.number(rect.y);
            w.put(' '); w.number(rect.width); w.put(' '); w.number(rect.height);
        }
        w.put(' '); w.number(changedPaths.count);
        foreach (i; 0 .. proposed.count)
            if (changedPaths.has(i)) { w.put(' '); w.number(proposed.items[i].id); }
    }

    // Shared by the native Apply button and the writable assistant. Only
    // a successful guarded disk replacement may advance the Live revision.
    string acceptProposal(uint ticket, const(wchar)* path, ref Block baseline, ref Editor e)
    {
        if (!ticket || ticket != proposalId || !currentProposal(e)) return "stale-proposal";
        if (e.dirty() || e.busy() || e.protectRedo()) return "paused";
        if (e.count != proposed.count || e.layers != proposed.layers) return "stale-proposal";
        foreach (i; 0 .. e.count)
        {
            const s = &e.strokes[i];
            if (s.id != proposed.items[i].id || (!changedPaths.has(i) && *s != proposed.items[i]))
                return "stale-proposal";
            if (changedPaths.has(i) && !s.editable()) return "locked";
        }
        if (!unchanged(path,baseline)) return "conflict";
        const error = saveEdit(path,baseline,e,proposed,true);
        if (error.length) return error;
        advance();
        ++updates;
        disk = Disk.current;
        return null;
    }

    private string saveEdit(const(wchar)* path, ref Block baseline, ref Editor e,
                            ref Document drawing, bool group)
    {
        bool attempted;
        bool persist()
        {
            attempted = true;
            return saveProject(path,drawing.content(),&baseline,true,drawing.layers);
        }
        LiveArea area;
        area.capture(e,drawing.content(),drawing.layers.page);
        if (!e.accept(drawing.content(),group,&drawing.layers,&persist))
            return attempted ? "write-failed" : "history-memory";
        lastEdit = area;
        return null;
    }

    private bool proposalCommand(const(char)[] word, ref Reader r, ref Writer w, const(wchar)* path,
                                 ref Block baseline, ref Editor e)
    {
        const expected = r.number(uint.max);
        if (r.failed || !expected) { answer(w,"invalid"); return false; }
        if (expected != revision) { answer(w,"stale"); return false; }
        if (equal(word,"propose-edit") || equal(word,"propose-limb"))
        {
            const error = propose(r,path,baseline,e,equal(word,"propose-limb"));
            if (error.length) answer(w,error);
            else describeProposal(w);
            return false;
        }
        if (!currentProposal(e)) { answer(w,"stale-proposal"); return false; }
        if (equal(word,"review-edit"))
        {
            if (!complete(r)) answer(w,"invalid");
            else describeProposal(w);
            return false;
        }
        const ticket = r.number(uint.max);
        const action = r.token();
        if (r.failed || !ticket) { answer(w,"invalid"); return false; }
        if (ticket != proposalId) { answer(w,"stale-proposal"); return false; }
        if (equal(word,"edit-image"))
        {
            const offset = r.number(8*1024*1024);
            const after = equal(action,"after");
            if (!complete(r) || (!after && !equal(action,"before"))) { answer(w,"invalid"); return false; }
            const start = w.used;
            answer(w,"ok");
            if (!proof.chunk(w,after,offset)) { w.used = start; answer(w,"invalid"); }
            return false;
        }
        if (!complete(r)) { answer(w,"invalid"); return false; }
        if (equal(action,"discard"))
        {
            discardProposal();
            answer(w,"ok"); w.add(" discarded");
            return false;
        }
        if (!equal(action,"accept")) { answer(w,"invalid"); return false; }
        const error = acceptProposal(ticket,path,baseline,e);
        if (error.length) { answer(w,error); return false; }
        answer(w,"ok"); w.add(" saved");
        return true;
    }

    Preview preview;
    PixelRenderer renderPixels;
    PixelMap samples;
    PreviewMap mapping, isolated;
    private Isolation component;
    StripRenderer strip;
    TracePixel trace;
    private uint[maxVariantFolders] mappedVariants;
    private uint mappedCount;

    // Two mappings per kind let clients revisit a full view and one detail.
    // No PNG bytes are retained. The normal cache includes expression choices.
    private PreviewMap priorMap, priorSolo;
    private Isolation priorComponent;
    private uint[maxVariantFolders] priorVariants;
    private uint priorCount;
    private Block snapshot, thumbnail;
    PixelRenderer overview;

    void clearScene()
    {
        priorMap.revision = priorSolo.revision = 0;
        snapshot.free();
        thumbnail.free();
    }

    private void remember(PreviewMap previous)
    {
        priorMap = previous;
        priorCount = mappedCount;
        priorVariants[0..priorCount] = mappedVariants[0..priorCount];
    }

    // Only the current drawing can be read. The wire encoding never depends
    // on line breaks or UTF-8 boundaries. The revision invalidates both caches.
    private void scenePage(ref Reader r, ref Writer w, ref Editor e, bool raster)
    {
        const expected = r.number(uint.max);
        const offset = r.number(maxInput);
        if (!expected || !complete(r)) { answer(w,"invalid"); return; }
        if (expected != revision) { answer(w,"stale"); return; }
        auto data = raster ? &thumbnail : &snapshot;
        if (!data.bytes.length)
        {
            if (offset) { answer(w,"invalid"); return; }
            if (raster)
            {
                if (!overview || !overview(*data,e.scene(),false,e.layers.page) || data.bytes.length != 128*128*4)
                { data.free(); answer(w,"render-failed"); return; }
            }
            else
            {
                if (!data.allocate(maxInput)) { answer(w,"scratch-memory"); return; }
                auto document = Writer(data.bytes);
                if (!serialize(document,e.scene(),e.layers) || document.failed)
                { data.free(); answer(w,"invalid"); return; }
                data.bytes = data.bytes[0..document.used];
            }
        }
        const total = cast(uint)data.bytes.length;
        if (offset >= total) { answer(w,"invalid"); return; }
        const end = total-offset > 21000 ? offset+21000 : total;
        answer(w,"ok");
        w.add(raster ? " overview " : " scene ");
        w.number(total); w.put(' '); w.number(offset); w.put(' ');
        base64(w,data.bytes[offset..end]);
    }


    // Each run is a contiguous interval of nonzero isolated alpha. The
    // endpoints are document pixel edges, with an exclusive upper bound.
    private void checkSeam(ref Reader r, ref Writer w, ref Editor e)
    {
        const expected = r.number(uint.max);
        const first = r.number(uint.max-1), second = r.number(uint.max-1);
        const x = r.number(maxPageEdge-1), y = r.number(maxPageEdge-1);
        const axis = r.token();
        const vertical = equal(axis,"vertical");
        const n = r.number(maxPageEdge);
        const area = PageRegion(x,y,vertical ? 1 : n,vertical ? n : 1);
        if (!expected || !first || !second || first == second || n < 2 || !complete(r) ||
            (!vertical && !equal(axis,"horizontal")) || !area.valid(e.layers.page))
        { answer(w,"invalid"); return; }
        if (expected != revision) { answer(w,"stale"); return; }
        const start = vertical ? y : x;
        struct Span
        {
            uint runs, begin, end;
            bool partial;
            Bounds bounds;
        }
        Span[2] spans = void;
        foreach (j, ref span; spans)
        {
            span = Span.init;
            const index = e.find(j ? second : first);
            if (index < 0 || e.strokes[index].invisible() || e.strokes[index].maskFor)
            { answer(w,"no-component"); return; }
            Stroke[1] single = void;
            single[0] = e.strokes[index];
            span.bounds = boundsOf(single[0]);
            detachRow(single[0]);
            Block raw;
            scope(exit) raw.free();
            if (!strip || !strip(raw,single[],e.layers.page,area) || raw.bytes.length != 4*n)
            { answer(w,"render-failed"); return; }
            bool painted;
            foreach (i; 0 .. n)
            {
                const a = cast(ubyte)raw.bytes[i*4+3];
                if (a)
                {
                    if (!span.runs) span.begin = start+i;
                    if (!painted) ++span.runs;
                    span.end = start+i+1;
                    if (a < 255) span.partial = true;
                }
                painted = a != 0;
            }
        }

        string relation = "unresolved";
        uint lo = start, hi = start+n;
        if (spans[0].runs == 1 && spans[1].runs == 1)
        {
            const from = spans[0].begin > spans[1].begin ? spans[0].begin : spans[1].begin;
            const to = spans[0].end < spans[1].end ? spans[0].end : spans[1].end;
            relation = from < to ? "overlap" : from == to ? "touch" : "gap";
            lo = from < to ? from : to;
            hi = from < to ? to : from;
        }
        Block composite;
        scope(exit) composite.free();
        if (!strip(composite,e.scene(),e.layers.page,area) || composite.bytes.length != 4*n)
        { answer(w,"render-failed"); return; }
        uint empty, covered;
        foreach (p; lo .. hi)
        {
            const a = cast(ubyte)composite.bytes[(p-start)*4+3];
            if (!a) ++empty;
            if (a == 255) ++covered;
        }
        answer(w,"ok");
        w.add(" seam "); w.add(relation);
        w.put(' '); w.number(lo); w.put(' '); w.number(hi);
        w.put(' '); w.number(empty); w.put(' '); w.number(covered);
        foreach (j, ref span; spans)
        {
            w.put(' '); w.number(j ? second : first);
            w.put(' '); w.number(span.runs);
            w.put(' '); w.number(span.begin); w.put(' '); w.number(span.end);
            w.put(' '); w.number(span.partial);
            w.point(Point(span.bounds.left,span.bounds.top));
            w.point(Point(span.bounds.right,span.bounds.bottom));
        }
    }

    private void inspectPixel(ref Reader r, ref Writer w, ref Editor e)
    {
        const expected = r.number(uint.max), ticket = r.number(uint.max);
        const x = r.number(maxPageEdge-1), y = r.number(maxPageEdge-1);
        const offset = r.number(maxCurves);
        if (!expected || !ticket || !complete(r)) { answer(w,"invalid"); return; }
        const solo = ticket == isolated.id || ticket == priorSolo.id;
        const older = ticket == priorMap.id || ticket == priorSolo.id;
        const frame = solo ? (older ? &priorSolo : &isolated) : (older ? &priorMap : &mapping);
        const choices = older ? priorVariants[0..priorCount] : mappedVariants[0..mappedCount];
        if (expected != revision || frame.revision != revision || ticket != frame.id)
        {
            answer(w,"stale-preview");
            return;
        }
        if (x >= frame.image.width || y >= frame.image.height) { answer(w,"invalid"); return; }
        const(Stroke)[] items = e.scene();
        if ((solo || choices.length) && !reserveScratch()) { answer(w,"scratch-memory"); return; }
        if (solo)
        {
            if (!(older ? priorComponent : component).extract(e,next)) { answer(w,"stale-preview"); return; }
            items = next.content();
        }
        else if (choices.length)
        {
            const status = next.previewVariants(items,e.layers,choices);
            if (status != Placement.ready && status != Placement.unchanged) { answer(w,"stale-preview"); return; }
            items = next.content();
        }
        const padding = frame.outside(x,y);
        PixelTrace point;
        if (!padding && (!trace || !trace(items,*frame,x,y,point))) { answer(w,"render-failed"); return; }
        uint total;
        foreach (i; 0 .. items.length) if (point.included[i]) ++total;
        if (offset && offset >= total) { answer(w,"invalid"); return; }
        const p = frame.document(x,y);
        answer(w,"ok");
        w.add(" pixel "); w.number(ticket); w.put(' '); w.decimal(p.x); w.put(' '); w.decimal(p.y);
        w.put(' '); w.number(point.alpha); w.put(' ');
        w.add(padding ? "padding" : !point.alpha ? "transparent" :
              total != 1 || point.uncertain ? "ambiguous" : "single");
        w.put(' '); w.number(total); w.put(' '); w.number(offset);
        // Up to 96 records, including quoted UTF-8 group names, fit a Live line.
        uint seen;
        foreach_reverse (i; 0 .. items.length)
        {
            if (!point.included[i] || seen++ < offset) continue;
            const s = &items[i];
            w.put(' '); w.number(s.id); w.put(' '); w.number(s.layer);
            w.put(' '); w.number(s.maskFor); w.put(' '); w.add(maskNames[s.layerMask]);
            w.put(' '); w.number(s.clipBase); w.put(' '); w.add(blendNames[s.layerBlend]);
            w.put(' '); w.number(s.layerOpacity); w.put(' '); w.number(point.coverage[i]);
            w.add(" \"");
            if (s.groupName.length) w.name(s.groupName);
            w.put('"');
            if (seen == offset+96) break;
        }
    }


    private bool sampleAt(ref const SampleRequest request, ref const Editor e, out Pixel pixel)
    {
        return samples.prepare(renderPixels,e.strokes[0..e.count],request.paper,e.layers.page) &&
               samples.read(request.position,pixel);
    }

    void advance()
    {
        discardProposal();
        preview.clear();
        mapping.revision = isolated.revision = 0;
        clearScene();
        samples.clear();
        if (!++revision) ++revision;
    }

    bool checkFile(const(wchar)* path, ref Block baseline, ref Editor e, bool held)
    {
        Block bytes;
        if (!readProject(path,bytes)) { disk = Disk.missing; return false; }
        if (sameBytes(bytes,baseline)) { bytes.free(); disk = Disk.current; return false; }
        if (held || e.dirty() || e.busy() || e.protectRedo())
        {
            bytes.free();
            disk = Disk.waiting;
            return false;
        }
        if (!reserveScratch()) { bytes.free(); disk = Disk.memory; return false; }
        scope(exit) scratch.free();
        if (!parse(bytes.bytes,next))
        {
            bytes.free();
            disk = Disk.invalid;
            return false;
        }
        if (next.layers.page != e.layers.page)
        {
            // A file replacement must not resize a drawing in progress.
            bool blocked = e.count != 0;
            foreach (ref row; e.layers.rows[0..e.layers.count]) if (row.locked) blocked = true;
            if (blocked)
            {
                incomingPage = next.layers.page;
                bytes.free();
                disk = Disk.pageMismatch;
                return false;
            }
        }
        // A filesystem writer can already change the file outside the
        // editor. Hold the in-memory drawing if it touched a locked object.
        foreach (ref row; e.layers.rows[0..e.layers.count]) if (row.locked)
        {
            const j = next.layers.find(row.id);
            int size;
            foreach (ref s; next.content()) if (s.layer == row.id) ++size;
            // Folding only changes the list. Keep the membership and every
            // painting property of locked rows protected on external reload.
            auto expected = row;
            if (j >= 0) expected.collapsed = next.layers.rows[j].collapsed;
            if (j < 0 || next.layers.rows[j] != expected || size != e.layerSize(row.id) ||
                next.layers.rows[next.layers.artwork(j)].folderHidden != e.layers.rows[e.layers.artwork(e.layers.find(row.id))].folderHidden ||
                next.layers.clipBase(j) != e.layers.clipBase(e.layers.find(row.id)) ||
                next.layers.maskFor(j) != e.layers.maskFor(e.layers.find(row.id)))
            {
                bytes.free();
                disk = Disk.locked;
                return false;
            }
        }
        int lastLocked = -1;
        foreach (i; 0 .. e.count)
        {
            const s = &e.strokes[i];
            if (!s.frozen()) continue;
            int k = lastLocked+1;
            while (k < next.count && s.id != next.items[k].id) ++k;
            if (k == next.count || !s.equivalent(next.items[k]))
            {
                bytes.free();
                disk = Disk.locked;
                return false;
            }
            lastLocked = k;
        }
        // Keep construction-only fields for unchanged objects so an
        // unrelated disk edit still fits a single undo entry.
        ObjectIndex previous;
        previous.build(e.strokes[0..e.count]);
        foreach (i; 0 .. next.count)
        {
            const k = previous.find(next.items[i].id);
            if (k >= 0 && e.strokes[k].equivalent(next.items[i])) next.items[i] = e.strokes[k];
        }
        LiveArea area;
        area.capture(e,next.content(),next.layers.page);
        if (!e.accept(next.content(),false,&next.layers))
        {
            bytes.free();
            disk = Disk.memory;
            return false;
        }
        lastEdit = area;
        baseline.free();
        baseline = bytes;
        advance();
        ++updates;
        disk = Disk.refreshed;
        return true;
    }

    private void answer(ref Writer w, string result)
    {
        w.add(result);
        w.put(' ');
        w.number(revision);
    }

    // Pose replies carry their own revision. A successful move asks the
    // window to paint before acknowledgement, without touching .genart.
    private void poseReply(ref Writer w, Page page)
    {
        answer(w,"ok");
        w.add(" pose "); w.number(pose.revision);
        w.add(pose.editing ? " editing" : pose.visible ? " tracing" : " hidden");
        w.add(" canvas "); w.number(page.width); w.put(' '); w.number(page.height);
        w.add(" undo "); w.number(pose.undoCount());
        w.add(" redo "); w.number(pose.redoCount());
        w.add(" joints "); w.number(pose.pose.present ? jointCount : 0);
        if (pose.pose.present)
            foreach (i, ref mark; pose.pose.joints)
            {
                w.put(' '); w.add(jointKeys[i]);
                w.point(mark.pixels(page));
            }
        // Keep the 0.160 reply unchanged in free mode.
        const extended = pose.hasBends || pose.pose.ground.present || pose.pose.forms.present ||
                         pose.pose.headGuide.present || pose.pose.palms.present;
        if (pose.pivots || pose.pins || extended)
        {
            w.add(" locks "); w.number(pose.pivots ? 1 : 0);
            w.put(' '); w.number(pose.pins);
            if (extended)
            {
                w.add(" bends");
                foreach (limb; 0 .. limbCount)
                {
                    const rule = pose.bend(limb);
                    w.add(rule.side > 0 ? " left " : rule.side < 0 ? " right " : " auto ");
                    w.number(rule.maximum);
                }
            }
        }
        if (pose.pose.ground.present)
        {
            w.add(" feet floor "); w.decimal(pose.pose.handle(floorHandle).pixels(page).y);
            foreach (i, ref mark; pose.pose.ground.marks)
            {
                w.put(' '); w.add(footKeys[FootAction.leftHeel+i]);
                w.point(mark.pixels(page));
            }
            if (pose.pose.ground.shoes.present) pose.pose.ground.shoes.writeTo(w,' ');
        }
        if (pose.pose.forms.present)
        {
            w.add(" forms");
            pose.pose.forms.writeTo(w,' ');
            if (pose.pose.forms.view.custom) pose.pose.forms.view.writeTo(w,' ');
        }
        if (pose.pose.palms.present) pose.pose.palms.writeTo(w,' ');
        if (pose.pose.palms.bases.present) pose.pose.palms.bases.writeTo(w,' ');
        if (pose.pose.palms.bases.fingers.present) pose.pose.palms.bases.fingers.writeTo(w,' ');
        if (pose.pose.palms.bases.fingers.bends.present) pose.pose.palms.bases.fingers.bends.writeTo(w,' ');
        if (pose.pose.palms.bases.fingers.thumbs.present) pose.pose.palms.bases.fingers.thumbs.writeTo(w,' ');
        if (pose.pose.palms.bases.fingers.thumbs.shape.present) pose.pose.palms.bases.fingers.thumbs.shape.writeTo(w,' ');
        const grip = &pose.pose.palms.bases.fingers.thumbs.shape.grip;
        if (grip.present) grip.writeTo(w,' ');
        // Keep the head-pitch record next to its head, independent of the torso view.
        if (pose.pose.headGuide.present) pose.pose.headGuide.writeTo(w,' ');
    }

    private bool poseHead(bool face)(const(char)[] expected, ref Reader r, ref Writer w, Page page,
                          const(wchar)* path, ref Block baseline)
    {
        auto check = Reader(expected);
        const drawing = check.number(uint.max);
        const token = r.number(uint.max);
        const action = r.token();
        const setting = equal(action,"set");
        static if (face)
        {
            alias keys = featureKeys;
            alias low = featureMin;
            alias high = featureMax;
        }
        else
        {
            alias keys = headKeys;
            alias low = headMin;
            alias high = headMax;
        }
        bool[keys.length] seen;
        int[keys.length] values;
        if (setting)
        {
            do
            {
                const field = r.token();
                int j = -1;
                foreach (i,label; keys) if (equal(field,label)) j = cast(int)i;
                if (j < 0 || seen[j]) { answer(w,"invalid"); return false; }
                seen[j] = true;
                const n = r.decimal();
                if (r.failed || !(n >= low[j] && n <= high[j]) || cast(int)n != n)
                { answer(w,"invalid"); return false; }
                values[j] = cast(int)n;
                r.skip();
            } while (r.pos < r.text.length);
        }
        else if (!equal(action,"add") && !equal(action,"remove")) { answer(w,"invalid"); return false; }
        if (!complete(check) || !drawing || !token || !complete(r)) { answer(w,"invalid"); return false; }
        if (drawing != revision) { answer(w,"stale"); return false; }
        if (!pose || !pose.editing) { answer(w,"pose-closed"); return false; }
        if (token != pose.revision) { answer(w,"pose-changed"); return false; }
        if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
        auto next = pose.pose.headGuide;
        static if (face)
        {
            if (!next.present) { answer(w,"head-off"); return false; }
            auto target = &next.features;
        }
        else auto target = &next;
        if (setting)
        {
            if (!target.present) { answer(w,face ? "face-off" : "head-off"); return false; }
            foreach (i,provided; seen) if (provided) target.settings[i] = values[i];
        }
        else if (equal(action,"remove")) *target = typeof(*target).init;
        else target.present = true;
        if (!next.valid()) { answer(w,"face-order"); return false; }
        if (!pose.setHead(next)) { answer(w,"invalid"); return false; }
        poseReply(w,page);
        return token != pose.revision;
    }

    private bool poseForms(string section = "forms")(const(char)[] expected, ref Reader r, ref Writer w, Page page,
                           const(wchar)* path, ref Block baseline, bool camera = false)
    {
        auto check = Reader(expected);
        const drawing = check.number(uint.max);
        const token = r.number(uint.max);
        enum shape = section == "hand-shape";
        enum thumbs = section == "thumbs";
        enum bends = section == "finger-bends";
        enum fingers = section == "fingers";
        enum bases = section == "bases";
        enum palms = section != "forms";
        static if (shape)
        {
            alias parts = palmKeys;
            alias fields = shapeFields;
            alias minima = shapeMin;
            alias maxima = shapeMax;
        }
        else static if (thumbs)
        {
            alias parts = palmKeys;
            alias fields = thumbFields;
            alias minima = thumbMin;
            alias maxima = thumbMax;
        }
        else static if (bends)
        {
            alias parts = palmKeys;
            alias fields = fingerBendFields;
            alias minima = fingerBendMin;
            alias maxima = fingerBendMax;
        }
        else static if (fingers)
        {
            alias parts = palmKeys;
            alias fields = fingerFields;
            alias minima = fingerMin;
            alias maxima = fingerMax;
        }
        else static if (bases)
        {
            alias parts = palmKeys;
            alias fields = baseFields;
            alias minima = baseMin;
            alias maxima = baseMax;
        }
        else static if (palms)
        {
            alias parts = palmKeys;
            alias fields = palmFields;
            alias minima = palmMin;
            alias maxima = palmMax;
        }
        else
        {
            alias parts = formKeys;
            alias fields = fieldKeys;
            alias minima = formMin;
            alias maxima = formMax;
        }
        const key = camera ? null : r.token();
        int part = -1;
        foreach (i, label; parts) if (equal(key,label)) part = cast(int)i;
        if (!camera && part < 0 && !equal(key,"add") && !equal(key,"remove")) { answer(w,"invalid"); return false; }
        bool[fields.length] seen;
        int[fields.length] values;
        if (camera || part >= 0)
        {
            do
            {
                const field = r.token();
                int j = -1;
                if (camera) j = equal(field,"pitch") ? 0 : equal(field,"perspective") ? 1 : -1;
                else foreach (i, label; fields) if (equal(field,label)) j = cast(int)i;
                if (j < 0 || seen[j]) { answer(w,"invalid"); return false; }
                seen[j] = true;
                const n = r.decimal();
                const low = camera ? (j ? 0 : -60) : minima[j];
                const high = camera ? (j ? 100 : 60) : maxima[j];
                if (r.failed || !(n >= low && n <= high) || cast(int)n != n)
                { answer(w,"invalid"); return false; }
                values[j] = cast(int)n;
                r.skip();
            } while (r.pos < r.text.length);
        }
        if (!complete(check) || !drawing || !token || !complete(r)) { answer(w,"invalid"); return false; }
        if (drawing != revision) { answer(w,"stale"); return false; }
        if (!pose || !pose.editing) { answer(w,"pose-closed"); return false; }
        if (token != pose.revision) { answer(w,"pose-changed"); return false; }
        if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
        static if (fingers || bends || thumbs || shape)
        {
            if (!pose.pose.palms.present) { answer(w,"palms-off"); return false; }
            if (!pose.pose.palms.bases.present) { answer(w,"bases-off"); return false; }
            static if (bends || thumbs || shape)
            {
                if (!pose.pose.palms.bases.fingers.present) { answer(w,"fingers-off"); return false; }
                static if (shape)
                {
                    if (!pose.pose.palms.bases.fingers.thumbs.present) { answer(w,"thumbs-off"); return false; }
                    auto next = pose.pose.palms.bases.fingers.thumbs.shape;
                }
                else static if (thumbs) auto next = pose.pose.palms.bases.fingers.thumbs;
                else auto next = pose.pose.palms.bases.fingers.bends;
            }
            else auto next = pose.pose.palms.bases.fingers;
        }
        else static if (bases)
        {
            if (!pose.pose.palms.present) { answer(w,"palms-off"); return false; }
            auto next = pose.pose.palms.bases;
        }
        else static if (palms) auto next = pose.pose.palms;
        else auto next = pose.pose.forms;
        if (camera || part >= 0)
        {
            if (!next.present) { answer(w,shape ? "hand-shape-off" : thumbs ? "thumbs-off" : bends ? "finger-bends-off" : fingers ? "fingers-off" : bases ? "bases-off" : palms ? "palms-off" : "forms-off"); return false; }
            if (part >= 0)
            {
                foreach (i, set; seen) if (set) next.settings[part][i] = values[i];
            }
            else static if (!palms)
            {
                if (seen[0]) next.view.pitch = values[0];
                if (seen[1]) next.view.perspective = values[1];
            }
        }
        else if (equal(key,"remove")) next = typeof(next).init;
        else next.present = true;
        static if (palms)
        {
            auto hands = pose.pose.palms;
            static if (shape)
            {
                if (equal(key,"add")) hands.enableShape();
                else hands.bases.fingers.thumbs.shape = next;
            }
            else static if (thumbs) hands.bases.fingers.thumbs = next;
            else static if (bends) hands.bases.fingers.bends = next;
            else static if (fingers) hands.bases.fingers = next;
            else static if (bases)
            {
                if (!next.valid()) { answer(w,"base-order"); return false; }
                hands.bases = next;
            }
            else hands = next;
            if (!hands.valid()) { answer(w,"finger-order"); return false; }
            const accepted = pose.setPalms(hands);
        }
        else const accepted = pose.setForms(next);
        if (!accepted) { answer(w,"invalid"); return false; }
        poseReply(w,page);
        return token != pose.revision;
    }

    private bool poseContact(const(char)[] expected, ref Reader r, ref Writer w, Page page,
                             const(wchar)* path, ref Block baseline)
    {
        auto check = Reader(expected);
        const drawing = check.number(uint.max);
        const token = r.number(uint.max);
        const which = r.token();
        const side = equal(which,"left") ? 0 : equal(which,"right") ? 1 : -1;
        ContactEdit edit;
        do
        {
            const field = r.token();
            int slot = -1;
            foreach (i,name; contactFields) if (equal(field,name)) slot = cast(int)i;
            const n = r.decimal();
            if (r.failed || !(n >= -200 && n <= 200) || n != cast(int)n || !edit.put(slot,cast(int)n))
            { answer(w,"invalid"); return false; }
            r.skip();
        } while (r.pos < r.text.length);
        if (!complete(check) || !drawing || !token || !complete(r) || side < 0)
        { answer(w,"invalid"); return false; }
        if (drawing != revision) { answer(w,"stale"); return false; }
        if (!pose || !pose.editing) { answer(w,"pose-closed"); return false; }
        if (token != pose.revision) { answer(w,"pose-changed"); return false; }
        if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
        if ((edit.mask & 15) && !pose.pose.palms.bases.fingers.thumbs.shape.present)
        { answer(w,"hand-shape-off"); return false; }
        if ((edit.mask & ~15u) && !pose.pose.ground.present) { answer(w,"feet-off"); return false; }
        if (!pose.contacts(side,edit)) { answer(w,"contact-blocked"); return false; }
        poseReply(w,page);
        return token != pose.revision;
    }

    private bool poseProportions(const(char)[] expected, ref Reader r, ref Writer w, Page page,
                                 const(wchar)* path, ref Block baseline)
    {
        auto check = Reader(expected);
        const drawing = check.number(uint.max);
        const token = r.number(uint.max);
        double[measureCount] targets = 0;
        // At least one named distance, with no repeats or silent omissions.
        do
        {
            const key = r.token();
            int slot = -1;
            foreach (i, name; measureKeys) if (equal(key,name)) slot = cast(int)i;
            if (slot < 0 || targets[slot] != 0) { answer(w,"invalid"); return false; }
            const value = r.decimal();
            if (r.failed || !(value >= 1 && value <= 11586)) { answer(w,"invalid"); return false; }
            targets[slot] = value;
            r.skip();
        } while (r.pos < r.text.length);
        if (!complete(check) || !drawing || !token || !complete(r)) { answer(w,"invalid"); return false; }
        if (drawing != revision) { answer(w,"stale"); return false; }
        if (!pose || !pose.editing) { answer(w,"pose-closed"); return false; }
        if (token != pose.revision) { answer(w,"pose-changed"); return false; }
        if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
        if (!pose.proportions(page,targets)) { answer(w,"pose-size"); return false; }
        poseReply(w,page);
        return token != pose.revision;
    }

    private bool poseFeet(const(char)[] expected, ref Reader r, ref Writer w, Page page,
                          const(wchar)* path, ref Block baseline)
    {
        auto check = Reader(expected);
        const drawing = check.number(uint.max);
        const token = r.number(uint.max);
        const key = r.token();
        int slot = -1;
        foreach (i, name; footKeys) if (equal(key,name)) slot = cast(int)i;
        if (slot < 0) { answer(w,"invalid"); return false; }
        const action = cast(FootAction)slot;
        Point target = Point(0,0);
        bool pair;
        if (action == FootAction.floor) target.y = r.decimal();
        else if (action >= FootAction.leftHeel)
        {
            target = r.point();
            r.skip();
            if (r.pos < r.text.length)
            {
                if (!r.take("pair")) { answer(w,"invalid"); return false; }
                pair = true;
            }
        }
        if (!complete(check) || !drawing || !token || !complete(r)) { answer(w,"invalid"); return false; }
        if (drawing != revision) { answer(w,"stale"); return false; }
        if (!pose || !pose.editing) { answer(w,"pose-closed"); return false; }
        if (token != pose.revision) { answer(w,"pose-changed"); return false; }
        if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
        if (!pose.pose.ground.present && action > FootAction.remove)
        { answer(w,"feet-off"); return false; }
        if (!pose.feet(action,page,target,pair)) { answer(w,"pose-range"); return false; }
        poseReply(w,page);
        return token != pose.revision;
    }

    private bool poseMove(const(char)[] expected, ref Reader r, ref Writer w, Page page,
                          const(wchar)* path, ref Block baseline)
    {
        auto check = Reader(expected);
        const drawing = check.number(uint.max);
        const token = r.number(uint.max);
        const key = r.token();
        int slot = -1;
        foreach (i, name; jointKeys) if (equal(key,name)) slot = cast(int)i;
        const to = r.point();
        const kind = r.token();
        const only = equal(kind,"single");
        const pivot = equal(kind,"pivot");
        const pins = equal(kind,"plant-left") ? 1u : equal(kind,"plant-right") ? 2u :
                     equal(kind,"plant-both") ? 3u : 0u;
        BendRequest request;
        request.reach = equal(kind,"reach");
        r.skip();
        if (r.pos < r.text.length)
        {
            if (!r.take("bend")) { answer(w,"invalid"); return false; }
            const middle = r.token();
            foreach (limb; 0 .. limbCount)
                if (equal(middle,jointKeys[hinge(limb)])) request.limb = limb;
            const side = r.token();
            request.rule.side = equal(side,"auto") ? 0 : equal(side,"left") ? 1 : equal(side,"right") ? -1 : 2;
            request.rule.maximum = r.number(165);
            if (only || request.limb < 0 || !request.rule.valid || !request.rule.active)
            { answer(w,"invalid"); return false; }
        }
        if (!complete(check) || !drawing || !token || slot < 0 || !complete(r) ||
            (!only && !pivot && !pins && !request.reach && !equal(kind,"branch"))) { answer(w,"invalid"); return false; }
        if (drawing != revision) { answer(w,"stale"); return false; }
        if (!pose || !pose.editing) { answer(w,"pose-closed"); return false; }
        if (token != pose.revision) { answer(w,"pose-changed"); return false; }
        if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
        if (!pose.move(slot,page,to,only,pivot,pins,request))
        {
            answer(w,pivot || pins || request.reach || request.rule.active || pose.pivots ||
                     pose.pins || pose.hasBends ? "pose-constraint" : "pose-range");
            return false;
        }
        poseReply(w,page);
        return token != pose.revision;
    }

    bool request(const(char)[] msg, ref Writer w, const(wchar)* path, ref Block baseline,
                 ref Editor e, bool held, scope ShowExpression show = null)
    {
        scope(exit) scratch.free();
        Reader r = Reader(msg);
        const word = r.token();
        const blocked = held || e.dirty() || e.busy() || e.protectRedo();
        if (equal(word,"status") && complete(r))
        {
            answer(w,"ok");
            w.add(disk == Disk.pageMismatch ? " page-mismatch" :
                  disk == Disk.locked ? " locked" : disk == Disk.waiting ? " conflict" : disk == Disk.invalid ? " invalid" :
                  (disk == Disk.missing || disk == Disk.memory) ? " unavailable" : (blocked || (pose && pose.editing)) ? " paused" : " ready");
            w.add(" objects "); w.number(e.count);
            w.add(" selected "); w.number(e.selected >= 0 ? e.strokes[e.selected].id : 0);
            w.add(" updates "); w.number(updates);
            if (e.layers.page != Page.init || disk == Disk.pageMismatch)
            {
                w.add(" canvas "); w.number(e.layers.page.width);
                w.put(' '); w.number(e.layers.page.height);
            }
            if (disk == Disk.pageMismatch)
            {
                w.add(" incoming "); w.number(incomingPage.width);
                w.put(' '); w.number(incomingPage.height);
            }
            return false;
        }
        if (blocked || (pose && pose.dragging)) { answer(w,"paused"); return false; }
        if (equal(word,"scene") || equal(word,"overview"))
        {
            scenePage(r,w,e,equal(word,"overview"));
            return false;
        }
        if (equal(word,"pose") && complete(r))
        {
            if (pose) poseReply(w,e.layers.page);
            else answer(w,"pose-closed");
            return false;
        }
        auto probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-move"))
            return poseMove(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-feet"))
            return poseFeet(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-proportions"))
            return poseProportions(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-forms"))
            return poseForms(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-palms"))
            return poseForms!"palms"(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-bases"))
            return poseForms!"bases"(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-fingers"))
            return poseForms!"fingers"(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-finger-bends"))
            return poseForms!"finger-bends"(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-thumbs"))
            return poseForms!"thumbs"(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-contact"))
            return poseContact(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-hand-shape"))
            return poseForms!"hand-shape"(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-view"))
            return poseForms(word,probe,w,e.layers.page,path,baseline,true);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-head"))
            return poseHead!false(word,probe,w,e.layers.page,path,baseline);
        probe = r;
        if (word.length && word[0] >= '0' && word[0] <= '9' && probe.take("pose-face"))
            return poseHead!true(word,probe,w,e.layers.page,path,baseline);
        if (pose && pose.editing) { answer(w,"paused"); return false; }
        if (equal(word,"propose-edit") || equal(word,"propose-limb") || equal(word,"review-edit") ||
            equal(word,"edit-image") || equal(word,"resolve-edit"))
            return proposalCommand(word,r,w,path,baseline,e);
        if (equal(word,"check-seam"))
        {
            checkSeam(r,w,e);
            return false;
        }
        if (equal(word,"inspect-pixel"))
        {
            inspectPixel(r,w,e);
            return false;
        }
        if (equal(word,"capacity"))
        {
            bool memory, gradients;
            while (!complete(r))
            {
                const option = r.token();
                if (equal(option,"history") && !memory && !gradients) memory = true;
                else if (equal(option,"gradients") && !gradients) gradients = true;
                else { answer(w,"invalid"); return false; }
            }
            if (r.failed) { answer(w,"invalid"); return false; }
            import studio.contour : maxNodes;
            const c = e.capacity();
            answer(w,"ok");
            w.add(" capacity objects "); w.number(c.objects); w.put(' '); w.number(maxCurves);
            w.add(" layers "); w.number(c.layers); w.put(' '); w.number(maxLayers);
            w.add(" canvas "); w.number(c.page.width); w.put(' '); w.number(c.page.height);
            w.put(' '); w.number(maxPageEdge);
            w.add(" nodes "); w.number(c.peakNodes); w.put(' '); w.number(maxNodes);
            w.put(' '); w.number(c.fullPaths); w.put(' '); w.number(c.firstFullId);
            w.add(" undo "); w.number(c.undo); w.add(" redo "); w.number(c.redo);
            w.add(" steps "); w.number(Editor.historyLimit);
            if (memory)
            {
                w.add(" history-bytes "); w.number(c.historyBytes);
                w.put(' '); w.number(Editor.historyBudget);
            }
            if (gradients)
            {
                w.add(" gradients "); w.number(c.peakStops); w.put(' '); w.number(maxStops);
                w.put(' '); w.number(c.fullGradients); w.put(' '); w.number(c.firstGradientId);
            }
            return false;
        }
        if (equal(word,"guides"))
        {
            const includeFace = !complete(r);
            const option = includeFace ? r.token() : null;
            const eyeCenters = equal(option,"eyes");
            if ((includeFace && !eyeCenters && !equal(option,"face")) || !complete(r) || !guides.valid())
            {
                answer(w,"invalid");
                return false;
            }
            answer(w,"ok");
            guides.write(w,e.layers.page,includeFace,eyeCenters);
            return false;
        }
        if (equal(word,"sample"))
        {
            SampleRequest sample;
            if (!sample.parse(r,e.layers.page)) { answer(w,"invalid"); return false; }
            Pixel pixel;
            if (!sampleAt(sample,e,pixel)) { answer(w,"render-failed"); return false; }
            answer(w,"ok"); w.add(" pixel ");
            if (pixel.alpha) w.color(pixel.rgb);
            else w.add("none");
            w.put(' '); w.number(pixel.alpha);
            return false;
        }
        if (equal(word,"layers") && complete(r))
        {
            answer(w,"ok"); w.put(' ');
            writeLayers(w,e.layers);
            // The wire carries one line per reply.
            --w.used;
            foreach (ref c; w.buffer[0..w.used]) if (c == '\n') c = ' ';
            return false;
        }
        if (equal(word,"brushes") && complete(r))
        {
            answer(w,"ok"); w.put(' ');
            writeBrushes(w,e.brushes);
            return false;
        }
        if (equal(word,"palette"))
        {
            const page = readPage(r,e);
            if (!page || !complete(r)) { answer(w,"invalid"); return false; }
            answer(w,"ok"); w.put(' ');
            writePalette(w,*page);
            return false;
        }
        if (equal(word,"bounds"))
        {
            Members parts;
            bool locked;
            if (!readSet(r,e,parts,locked) || !complete(r))
            { answer(w,locked ? "locked" : "invalid"); return false; }
            foreach (i; 0 .. e.count)
                if (parts.has(i) && (!e.strokes[i].editable() || e.strokes[i].maskFor))
                { answer(w,"invalid"); return false; }
            const b = parts.bounds(e.strokes[0..e.count]);
            answer(w,"ok");
            w.add(" bounds");
            w.point(Point(b.left,b.top));
            w.point(Point(b.right,b.bottom));
            return false;
        }
        if (equal(word,"find-color"))
        {
            Channel channel;
            uint rgb;
            if (!readPaintColor(r,channel,rgb) || !complete(r)) { answer(w,"invalid"); return false; }
            const result = matchingPaint(e.scene(),channel,rgb);
            answer(w,"ok");
            w.add(" matches ");
            w.number(result.parts.count);
            foreach (i; 0 .. e.count)
                if (result.parts.has(i)) { w.put(' '); w.number(e.strokes[i].id); }
            return false;
        }
        if (equal(word,"ids") && complete(r))
        {
            answer(w,"ok");
            w.add(" ids ");
            w.number(e.count);
            foreach (ref s; e.scene()) { w.put(' '); w.number(s.id); }
            return false;
        }
        if (equal(word,"selection") && complete(r))
        {
            answer(w,"ok");
            w.add(" selection ");
            w.number(e.selected >= 0 ? e.strokes[e.selected].id : 0);
            w.put(' ');
            w.number(e.selectionCount());
            foreach (i; 0 .. e.count)
                if (e.selectedAt(i)) { w.put(' '); w.number(e.strokes[i].id); }
            return false;
        }
        const propose = equal(word,"show-variants");
        const variantMap = equal(word,"preview-map-variants");
        if (propose || variantMap || equal(word,"preview-variants"))
        {
            const expected = r.number(uint.max);
            const count = r.number(maxVariantFolders);
            if (!count || r.failed) { answer(w,"invalid"); return false; }
            if (expected != revision) { answer(w,"stale"); return false; }
            uint[maxVariantFolders] ids;
            foreach (ref id; ids[0..count]) id = r.number(uint.max-1);
            if (r.failed || (propose && !complete(r))) { answer(w,"invalid"); return false; }
            auto choices = ids[0..count];
            if (!propose && !reserveScratch()) { answer(w,"scratch-memory"); return false; }
            const status = propose ? e.layers.variantPlan(e.scene(),choices) :
                                     next.previewVariants(e.scene(),e.layers,choices);
            if (status != Placement.ready && status != Placement.unchanged)
            {
                answer(w,status == Placement.locked ? "locked" : "invalid");
                return false;
            }
            if (propose)
            {
                if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
                if (status == Placement.unchanged) { answer(w,"ok"); w.add(" unchanged"); }
                else if (show is null || !show(choices)) answer(w,"review-busy");
                else { answer(w,"ok"); w.add(" shown"); }
                return false;
            }
            const last = mapping;
            preview.request(r,w,next.content(),revision,false,next.layers.page,variantMap ? &mapping : null);
            if (last.id != mapping.id)
            {
                remember(last);
                mappedCount = count;
                mappedVariants[0..count] = choices[];
            }
            return false;
        }
        if (equal(word,"preview-isolate"))
        {
            const expected = r.number(uint.max);
            Isolation choice;
            if (!expected || !choice.read(r)) { answer(w,"invalid"); return false; }
            if (expected != revision) { answer(w,"stale"); return false; }
            if (!reserveScratch()) { answer(w,"scratch-memory"); return false; }
            if (!choice.extract(e,next)) { answer(w,"no-component"); return false; }
            const last = isolated;
            preview.request(r,w,next.content(),revision,false,e.layers.page,&isolated);
            if (last.id != isolated.id)
            {
                priorSolo = last;
                priorComponent = component;
                component = choice;
            }
            return false;
        }
        if (equal(word,"preview-map"))
        {
            const last = mapping;
            preview.request(r,w,e.scene(),revision,false,e.layers.page,&mapping);
            if (last.id != mapping.id) { remember(last); mappedCount = 0; }
            return false;
        }
        if (equal(word,"preview") || equal(word,"preview-next"))
        {
            preview.request(r,w,e.strokes[0..e.count],revision,equal(word,"preview-next"),e.layers.page);
            return false;
        }
        if (equal(word,"get") || equal(word,"at"))
        {
            const n = r.number(uint.max-1);
            const index = equal(word,"get") ? e.find(n) : (n < e.count ? cast(int)n : -1);
            if (index < 0 || !complete(r)) { answer(w,"invalid"); return false; }
            answer(w,"ok"); w.put(' ');
            auto start = w.used;
            serialize(w,e.strokes[index..index+1],e.layers);
            foreach (ref c; w.buffer[start..w.used]) if (c == '\n') c = ' ';
            return false;
        }
        r.pos = 0;
        const expected = r.number(uint.max);
        if (r.failed) { answer(w,"invalid"); return false; }
        if (expected != revision) { answer(w,"stale"); return false; }
        if (!reserveScratch()) { answer(w,"scratch-memory"); return false; }
        next.count = e.count;
        next.layers = e.layers;
        foreach (j; 0 .. e.count) next.items[j] = e.strokes[j];
        string error;
        Members copySources;
        int penciled;
        EraseResult erased;
        int insertion;
        LayerCopy copied;
        if (!modify(r,next,e,this,error,copySources,penciled,erased,insertion,copied))
        { answer(w,error.length ? error : "invalid"); return false; }
        const copyCount = copySources.count ? next.count-e.count : 0;
        uint[maxCurves] copyIds = void;
        if (copySources.count)
        {
            int pos = e.count;
            if (!insertion) while (pos && !copySources.has(pos-1)) --pos;
            if (copyCount <= 0 || copyCount%copySources.count || pos+copyCount > next.count)
            { answer(w,"invalid"); return false; }
            foreach (k; 0 .. copyCount) copyIds[k] = next.items[pos+k].id;
            if (!next.layers.regroup(next.items[0..next.count])) { answer(w,"invalid"); return false; }
        }
        if (!unchanged(path,baseline)) { answer(w,"conflict"); return false; }
        bool changed = next.count != e.count || next.layers != e.layers;
        if (!changed) foreach (i; 0 .. e.count)
            if (next.items[i] != e.strokes[i]) { changed = true; break; }
        if (!changed) { answer(w,"ok"); w.add(" unchanged"); return false; }
        uint[maxCurves] sourceIds = void;
        int sourceCount;
        if (copySources.count) foreach (i; 0 .. e.count)
            if (copySources.has(i)) sourceIds[sourceCount++] = e.strokes[i].id;
        const failed = saveEdit(path,baseline,e,next,copySources.count != 0 || penciled != 0 || erased.applied);
        if (failed.length) { answer(w,failed); return false; }
        advance();
        ++updates;
        disk = Disk.current;
        answer(w,"ok");
        if (copied.after)
        {
            const n = copied.after-copied.first;
            w.add(" layer-copies "); w.number(n);
            foreach (i; copied.first .. copied.after)
            {
                w.put(' '); w.number(next.layers.rows[i].id);
                w.put(' '); w.number(next.layers.rows[i+n].id);
            }
        }
        if (erased.applied)
        {
            w.add(" erased "); w.number(erased.survivors.count);
            foreach (i; 0 .. next.count) if (erased.survivors.has(i))
            {
                w.put(' '); w.number(next.items[i].id);
            }
        }
        if (penciled)
        {
            w.add(" pencil "); w.number(penciled);
            foreach (i; insertion .. insertion+penciled)
            {
                w.put(' '); w.number(next.items[i].id);
            }
        }
        if (copySources.count)
        {
            w.add(" copies "); w.number(copyCount);
            foreach (k; 0 .. copyCount)
            {
                w.put(' '); w.number(sourceIds[k%sourceCount]);
                w.put(' '); w.number(copyIds[k]);
            }
        }
        w.add(" saved");
        return true;
    }
}
