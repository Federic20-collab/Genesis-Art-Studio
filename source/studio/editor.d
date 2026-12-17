// SPDX-License-Identifier: 0BSD
module studio.editor;

import studio.curves;
import studio.contour;
import studio.palette;
import studio.presets;
import studio.brushes;
import studio.view;
import studio.transform;
import studio.nodes;
import studio.selection;
import studio.groups;
import studio.layers;
import studio.mirror;
import studio.pencil;
import studio.eraser;

enum DrawingAction { none, copy, cut, paste, place, appearance, next, previous, center, shortcuts,
                     gridVisible, gridSnap, gridAuto, grid1, grid5, grid10, grid25, grid50, grid100,
                     rectangle, oval, round10, round20, round40,
                     poly3, poly4, poly5, poly6, poly7, poly8, poly12, poly16,
                     star4, star5, star6, star7, star8,
                     row3, row5, column3, column5, tiles2, tiles3, tiles4, tilesFit,
                     ring4, ring6, ring8, ring12, customRepeat, position, savePaths, insertPaths, insertHere, exportPathsPng, exportPathsSvg }
immutable int[8] polygonCounts = [3,4,5,6,7,8,12,16];
immutable int[7] gridSteps = [0,1,5,10,25,50,100];

struct DrawingChoices
{
    Point target, documentPoint;
    DrawingAction shape;
    bool ready, grid, snapping;
    int fixedGrid;
    bool selection, paste, place, appearance, overlap, onPage;
}

enum Tool { curve, pencil, eraser, edit, pan, ellipse, box, path, transformBox }
enum Part { none, draw, pencil, eraser, pressure, start, end, first, second, body, width, vertex, incoming, outgoing, place, transformBox, marquee, opacity, layerOpacity, fillStart, fillEnd, fillAxis, stopStrip, stopCanvas, bend }

public import studio.history : moveTo;
import studio.history : History;

enum PathRestore { invalid, missing, protectedArt, kind, bounds, same, restored }
enum ResizeResult { invalid, unchanged, resized, locked, wouldCrop, range, tooWide }

// Counts refer to stored paths, including hidden and locked artwork.
struct DrawingCapacity
{
    Page page;
    int objects, layers, peakNodes, fullPaths, undo, redo;
    uint firstFullId, historyBytes;
    int peakStops, fullGradients;
    uint firstGradientId;
    int freeObjects() const { return maxCurves-objects; }
    int freeLayers() const { return maxLayers-layers; }
}

struct Editor
{
    enum historyLimit = History.limit;
    enum historyBudget = History.byteBudget;

    void releaseHistory() { history.reset(); }
    bool takeHistoryWarning()
    {
        const failed = history.refused;
        history.refused = false;
        return failed;
    }
    Stroke[maxCurves] strokes;
    int count;
    LayerStack layers;
    uint activeLayer = 1;

    // The editor and Live both validate into a private candidate first.
    ResizeResult prepareResize(Page target, ResizeAnchor anchor, Stroke[] dest, bool fit = false) const
    {
        if (busy() || plotting() || !target.valid() || dest.length != count ||
            cast(uint)anchor >= resizeNames.length) return ResizeResult.invalid;
        if (target == layers.page) return ResizeResult.unchanged;
        foreach (ref row; layers.rows[0..layers.count]) if (row.locked) return ResizeResult.locked;
        foreach (ref s; strokes[0..count]) if (s.frozen()) return ResizeResult.locked;
        if (fit)
        {
            const scale = CanvasFit(layers.page,target,anchor);
            foreach (i,ref s; strokes[0..count])
                if (!scale.apply(s,dest[i]))
                    return scale.width(s) > maxWidth ? ResizeResult.tooWide : ResizeResult.range;
            return ResizeResult.resized;
        }
        Mapping m;
        m.page = target;
        m.offset = resizeOffset(layers.page,target,anchor);
        foreach (i,ref s; strokes[0..count])
        {
            if (!fitsResize(s,layers.page,target,m.offset)) return ResizeResult.wouldCrop;
            if (m.offset == Point.init) dest[i] = s;
            else if (!m.apply(s,dest[i])) return ResizeResult.range;
        }
        return ResizeResult.resized;
    }

    ResizeResult resizeCanvas(Page target, ResizeAnchor anchor, bool fit = false)
    {
        const status = prepareResize(target,anchor,staged[0..count],fit);
        if (status != ResizeResult.resized) return status;
        auto next = layers;
        next.page = target;
        const styleBefore = pen;
        if (!commitAs(staged[0..count],chosen,&next)) return ResizeResult.invalid;
        pen = styleBefore;
        return ResizeResult.resized;
    }

    bool chooseLayer(uint id)
    {
        if (busy() || plotting() || layers.find(id) < 0) return false;
        activeLayer = id;
        return true;
    }

    int layerSize(uint id) const
    {
        int n;
        foreach (ref s; strokes[0..count]) if (s.layer == id) ++n;
        return n;
    }

    bool changeLayer(LayerOp op, uint id, const(wchar)[] name = null)
    {
        if (busy() || plotting()) return false;
        auto stack = layers;
        snapshot();
        uint[maxCurves] ids = void;
        int n;
        if (op == LayerOp.assign)
            foreach (i; 0 .. count) if (selectedAt(i)) ids[n++] = strokes[i].id;
        if (!stack.edit(staged[0..count],op,id,layerName(name),ids[0..n])) return false;
        const next = chosen.remap(strokes[0..count],staged[0..count]);
        if (!commitAs(staged[0..count],next,&stack)) return false;
        if (op == LayerOp.add || op == LayerOp.assign) activeLayer = id;
        if (op == LayerOp.mask) activeLayer = layers.rows[layers.find(id)+1].id;
        if (op == LayerOp.releaseMask && activeLayer == id) activeLayer = layers.preferred();
        return true;
    }

    Placement setVariants(const(uint)[] ids)
    {
        if (busy() || plotting()) return Placement.invalid;
        auto stack = layers;
        snapshot();
        const status = stack.setVariants(staged[0..count],ids);
        if (status != Placement.ready) return status;
        const next = chosen.remap(strokes[0..count],staged[0..count]);
        return commitAs(staged[0..count],next,&stack) ? Placement.ready : Placement.invalid;
    }

    CopyStatus copyStatus(bool folder) const
    {
        LayerCopy plan;
        if (busy() || plotting()) return CopyStatus.invalid;
        return layers.planCopy(layers.rows[folderOwner()].id,folder,strokes[0..count],plan);
    }

    // Manual and Live edits share one candidate builder. Keep object groups
    // and ink coats independent, including across layers in a copied folder.
    CopyStatus duplicateInto(uint id, bool folder, ref LayerStack stack, ref Stroke[maxCurves] dest,
                             out uint seed, out LayerCopy plan) const
    {
        const original = strokes[0..count];
        stack = layers;
        const status = stack.duplicateRows(id,folder,original,plan);
        if (status != CopyStatus.ready) return status;
        seed = nextId;
        const added = plan.end-plan.start;
        foreach (i; 0 .. plan.end) dest[i] = original[i];
        foreach (i; plan.end .. cast(int)original.length) dest[i+added] = original[i];
        auto copies = dest[plan.end..plan.end+added];
        const source = original[plan.start..plan.end];
        foreach (i, ref src; source)
        {
            copies[i] = src;
            stack.bind(layers.find(src.layer)+plan.after-plan.first,copies[i]);
        }
        assignCopyIds(original,source,copies,seed);
        return stack.ordered(dest[0..original.length+added]) ? CopyStatus.ready : CopyStatus.invalid;
    }

    // Object names can repeat. Group names and coat numbers must be
    // fresh so that editing a copy cannot change the original set.
    private static void assignCopyIds(const(Stroke)[] original, const(Stroke)[] source,
                                      Stroke[] copies, ref uint seed)
    {
        foreach (i, ref src; source)
        {
            auto copy = &copies[i];
            bool newGroup = src.group[0] != 0;
            if (newGroup) foreach (j; 0 .. i)
                if (source[j].group == src.group)
                {
                    copy.group = copies[j].group;
                    newGroup = false;
                    break;
                }
            for (;; ++seed)
            {
                if (!seed || seed == uint.max) seed = 1;
                if (newGroup) labelWithId(src.groupName(),copy.group,seed);
                bool taken;
                foreach (ref s; original)
                    if (s.id == seed || (newGroup && s.group == copy.group)) { taken = true; break; }
                if (!taken) foreach (ref s; copies[0..i])
                    if (s.id == seed || (newGroup && s.group == copy.group)) { taken = true; break; }
                if (!taken) break;
            }
            copy.id = seed++;
        }
        // Keep only links for which the source made the same trip.
        foreach (i, ref src; source) if (src.component.source)
        {
            int parent;
            while (parent<source.length && source[parent].id!=src.component.source) ++parent;
            if (parent==source.length) copies[i].component=Component.init;
            else copies[i].component.source=copies[parent].id;
        }
        copyCoats(original,copies);
    }

    bool placementOffset(const(Stroke)[] source, Point target, out Point offset, out bool limited) const
    {
        const page = layers.page;
        if (!source.length || !inPage(target,page)) return false;
        Bounds box;
        foreach (ref s; source)
        {
            const b = boundsOf(s);
            box.includePoint(Point(b.left,b.top));
            box.includePoint(Point(b.right,b.bottom));
        }
        if (box.width() > page.width || box.height() > page.height) return false;
        const requested = minus(target,box.center());
        offset = Point(clamp(requested.x,-box.left,page.width-box.right),
                       clamp(requested.y,-box.top,page.height-box.bottom));
        limited = requested != offset;
        return true;
    }

    bool pastePaths(const(Stroke)[] source, int primary, Point offset = Point.init)
    {
        if (busy() || plotting() || primary < 0 || primary >= source.length ||
            source.length > maxCurves-count || !layers.writable(activeLayer)) return false;
        snapshot();
        const n = count+cast(int)source.length;
        auto copies = staged[count..n];
        Mapping mapping;
        mapping.page = layers.page;
        mapping.offset = offset;
        foreach (i,ref src; source)
            if (!src.editable() || src.coat > maxCurves || !mapping.apply(src,copies[i])) return false;
        uint seed = nextId;
        assignCopyIds(strokes[0..count],source,copies,seed);
        const first = layers.place(staged[0..n],count,activeLayer);
        if (first < 0) return false;
        Selection result;
        foreach (i; first .. first+cast(int)source.length) result.add(i);
        result.primary = first+primary;
        if (!commitAs(staged[0..n],result)) return false;
        nextId = seed;
        use(Tool.edit);
        return true;
    }

    bool components(PartAction action, Component spec = Component.init)
    {
        if (busy() || plotting() || selected < 0) return false;
        snapshot();
        int n = count, inserted;
        auto seed = nextId;
        if (!changeParts(staged,n,chosen.parts,action,spec,layers,seed,inserted)) return false;
        auto next = chosen;
        if (inserted >= 0)
        {
            next = Selection.init;
            foreach (i; inserted .. inserted+n-count) next.add(i);
        }
        if (staged[0..n] == scene()) return true;
        if (!commitAs(staged[0..n],next)) return false;
        nextId = seed;
        use(Tool.edit);
        return true;
    }

    // Bring a complete layer stack onto the current page. Names and
    // document-local light IDs must never join unrelated destination groups.
    bool insertStack(const(Stroke)[] source, ref const LayerStack original)
    {
        if (busy() || plotting() || !source.length || count+source.length > maxCurves ||
            !original.valid() || !original.ordered(source) || original.page != layers.page ||
            original.count+layers.count > maxLayers) return false;
        auto stack = layers;
        bool collision(ref const ObjectName name, bool folder)
        {
            foreach (ref row; stack.rows[0..stack.count])
                if ((folder ? row.folder : row.name)==name) return true;
            return false;
        }
        ObjectName unique(ObjectName name, bool folder)
        {
            if (!collision(name,folder)) return name;
            const prefix = folder ? "Imported group"w : "Imported layer"w;
            uint n;
            do labelWithId(prefix,name,++n); while (collision(name,folder));
            return name;
        }
        foreach (i; 0 .. original.count)
        {
            Layer row = original.rows[i];
            row.id = 1;
            while (stack.find(row.id)>=0) ++row.id;
            row.name = unique(row.name,false);
            if (row.folder[0])
            {
                const first = original.folderIndex(row.folder);
                row.folder = first<i ? stack.rows[layers.count+first].folder : unique(row.folder,true);
            }
            stack.rows[stack.count++] = row;
        }
        if (!stack.valid()) return false;
        snapshot();
        auto copies = staged[count..count+source.length];
        copies[] = source[];
        auto seed = nextId;
        assignCopyIds(scene(),source,copies,seed);
        bool[100] used;
        int[100] links;
        foreach (ref s; scene()) used[s.lighting.link]=true;
        foreach (i, ref s; copies)
        {
            const rank = original.find(source[i].layer);
            if (rank<0) return false;
            stack.bind(layers.count+rank,s);
            const group = s.lighting.link;
            if (group)
            {
                if (!links[group])
                {
                    int id = 1;
                    while (id<100 && used[id]) ++id;
                    if (id==100) return false;
                    links[group]=id;
                    used[id]=true;
                }
                s.lighting.link=links[group];
            }
        }
        Selection next;
        foreach (i, ref s; copies) if (s.editable() && !s.maskFor) next.add(count+cast(int)i);
        if (!commitAs(staged[0..count+source.length],next,&stack)) return false;
        nextId = seed;
        use(Tool.edit);
        return true;
    }

    bool duplicateLayer(bool folder)
    {
        if (busy() || plotting()) return false;
        LayerStack stack;
        uint seed;
        LayerCopy plan;
        const id = layers.rows[folderOwner()].id;
        if (duplicateInto(id,folder,stack,staged,seed,plan) != CopyStatus.ready) return false;
        const active = layers.find(activeLayer)+plan.after-plan.first;
        Selection copies;
        const added = plan.end-plan.start;
        foreach (i; plan.start .. plan.end) if (selectedAt(i)) copies.add(i+added);
        if (selected >= plan.start && selected < plan.end) copies.primary = selected+added;
        if (!commitAs(staged[0..count+added],copies,&stack)) return false;
        activeLayer = stack.rows[active].id;
        nextId = seed;
        return true;
    }

    bool reorderLayers(LayerOrder move)
    {
        if (busy() || plotting()) return false;
        auto stack = layers;
        int boundary;
        if (stack.reorder(move,boundary) != Placement.ready) return false;
        snapshot();
        if (!stack.regroup(staged[0..count])) return false;
        const next = chosen.remap(strokes[0..count],staged[0..count]);
        return commitAs(staged[0..count],next,&stack);
    }

    // The Folders menu follows the active layer, even while editing its mask.
    int folderOwner() const { return layers.artwork(layers.find(activeLayer)); }

    bool moveActiveFolder(bool above)
    {
        const owner = layers.rows[folderOwner()].id;
        return changeLayer(above ? LayerOp.raiseFolder : LayerOp.lowerFolder,owner);
    }

    bool toggleFolderEye(int rank)
    {
        if (rank < 0 || rank >= layers.count) return false;
        const row = &layers.rows[layers.artwork(rank)];
        return changeLayer(row.folderHidden ? LayerOp.showFolder : LayerOp.hideFolder,row.id);
    }

    int folderNeighbor(bool above) const
    {
        const owner = folderOwner();
        if (!layers.rows[owner].folder[0]) return -1;
        const next = above ? layers.folderTop(owner)+1 : layers.folderBottom(owner)-1;
        if (next < 0 || next >= layers.count) return -1;
        const other = layers.artwork(next);
        return layers.rows[other].locked || layers.rows[other].folder[0] ? -1 : other;
    }

    bool includeNeighbor(bool above)
    {
        const other = folderNeighbor(above);
        return other >= 0 && changeLayer(LayerOp.folder,layers.rows[other].id,layers.rows[folderOwner()].folderLabel());
    }

    bool onMask() const { return layers.maskFor(layers.find(activeLayer)) != 0; }

    bool focusMask()
    {
        const i = layers.find(activeLayer);
        if (onMask()) return chooseLayer(layers.rows[i-1].id);
        if (layers.hasMask(i)) return chooseLayer(layers.rows[i+1].id);
        return changeLayer(LayerOp.mask,activeLayer);
    }

    LayerOp clipAction() const
    {
        return layers.rows[layers.find(activeLayer)].clipped ? LayerOp.unclip : LayerOp.clip;
    }

    // Test the same stack rules as a real edit without touching any strokes.
    bool canArrange(LayerOp op) const
    {
        if (busy() || plotting() || (op == LayerOp.remove && layerSize(activeLayer))) return false;
        LayerStack trial = layers;
        const id = op == LayerOp.raiseFolder || op == LayerOp.lowerFolder ? layers.rows[folderOwner()].id : activeLayer;
        return trial.edit(null,op,id,ObjectName.init);
    }

    Blend layerMode() const { return layers.rows[layers.find(activeLayer)].blend; }

    bool setLayerMode(Blend mode)
    {
        if (busy() || plotting() || mode == layerMode()) return false;
        auto next = layers;
        snapshot();
        return next.setBlend(staged[0..count],activeLayer,mode) &&
               commitAs(staged[0..count],chosen,&next);
    }

    // Insert at the front of the active layer, below any higher layers.
    private int newRow()
    {
        if (count == maxCurves) { full = true; return -1; }
        const at = layers.insertion(strokes[0..count],activeLayer);
        if (at < 0) return -1;
        prepareId();
        for (int j = count; j > at; --j) strokes[j] = strokes[j-1];
        ++count;
        strokes[at] = Stroke.init;
        layers.bind(layers.find(activeLayer),strokes[at]);
        return at;
    }

    private Selection chosen;
    private Stroke[maxCurves] staged;
    private bool paintOpen, paintReady;
    private bool sizing, sizeReady;
    private int pointIndex = -1;
    private PointKind pointKind;
    private bool pointReady;
    private Bounds originalBounds;
    private Eraser cuts;
    private Point lastErase;
    private uint eraseSeed;
    private int diameter = 32, oldDiameter;

    float shownWidth() const { return tool == Tool.eraser ? diameter : style().width; }

    wstring eraseFailure() const
    {
        if (part != Part.eraser) return null;
        final switch (cuts.error)
        {
            case EraseError.none: return null;
            case EraseError.capacity: return "Too many pieces for 2048 objects. Erase cancelled."w;
            case EraseError.boundary: return "Cut would leave an invalid endpoint. Erase cancelled."w;
        }
    }

    const(Stroke)[] scene() const
    {
        if (repeatCount) return staged[0..repeatCount];
        if ((sizeReady && sizing) || pointReady) return staged[0..count];
        if (paintOpen || part == Part.layerOpacity) return staged[0..count];
        if (part == Part.eraser && cuts.changed && cuts.error == EraseError.none)
            return staged[0..cuts.count()];
        return pencilPreview();
    }

    private void eraseTo(Point p)
    {
        const originalScene = strokes[0..count];
        // Mask editing never cuts the source. Normal erasing leaves mask
        // paths alone and respects both kinds of coverage.
        Members targets;
        const mask = onMask();
        foreach (i; 0 .. count)
            if (mask ? strokes[i].layer == activeLayer : !strokes[i].maskFor) targets.add(i);
        cuts.sweep(originalScene,lastErase,p,diameter,&targets);
        lastErase = p;
        if (cuts.changed) cuts.build(originalScene,staged,nextId,eraseSeed,layers.page);
    }

    private Pressure brush, oldBrush;
    private Dynamics curveInk, oldInk;
    uint inputMillis;

    Dynamics profileInk() const
    {
        return selected >= 0 ? strokes[selected].dynamics : curveInk;
    }

    bool adjustInk(Dynamics next)
    {
        if (part != Part.pressure || !next.valid()) return false;
        if (selected >= 0) strokes[selected].dynamics = next;
        else
        {
            if (next.start != 0 || next.end != 1) return false;
            curveInk = next;
        }
        return true;
    }

    void resetInk()
    {
        if (!beginPressure()) return;
        adjustInk(Dynamics.init);
        finish();
    }
    private int lastIndex;

    bool canPressure() const
    {
        return !multiple() && !plotting() && !protectedSelection() &&
               (tool == Tool.pencil || (tool == Tool.edit && selected >= 0 && !closedSelection()));
    }

    Pressure profilePoints() const
    {
        return selected >= 0 ? strokes[selected].pressure.local() : brush;
    }

    bool beginPressure()
    {
        if (busy() || !canPressure()) return false;
        oldBrush = brush;
        oldInk = curveInk;
        if (selected >= 0) original = strokes[selected];
        lastIndex = -1;
        part = Part.pressure;
        return true;
    }

    void adjustPressure(int index, int percent)
    {
        if (part != Part.pressure || index < 0 || index >= Pressure.size || percent < 1 || percent > 100) return;
        auto p = profilePoints();
        // Fill skipped columns during a quick drag across the graph.
        if (lastIndex >= 0 && lastIndex != index)
        {
            const dir = index > lastIndex ? 1 : -1;
            const initial = cast(int)p.levels[lastIndex];
            for (int i = lastIndex+dir; i != index; i += dir)
                p.levels[i] = cast(ubyte)(initial+(percent-initial)*(i-lastIndex)/(index-lastIndex));
        }
        p.levels[index] = cast(ubyte)percent;
        lastIndex = index;
        if (selected >= 0) strokes[selected].pressure = p;
        else brush = p;
    }

    void resetPressure()
    {
        if (!beginPressure()) return;
        if (selected >= 0) strokes[selected].pressure = Pressure.init;
        else brush = Pressure.init;
        finish();
    }

    private PencilTrace pencil;
    private PencilGuide pencilGuide;
    private bool symmetric;
    bool symmetryOn() const { return symmetric; }
    MirrorAxis symmetryAxis() const { return pencilGuide.axis; }
    PencilGuide symmetryGuide() const { return pencilGuide; }

    bool setSymmetry(bool on, MirrorAxis axis)
    {
        return setSymmetry(on,PencilGuide(axis));
    }

    bool setSymmetry(bool on, PencilGuide guide)
    {
        guide.axis.page = layers.page;
        if (tool != Tool.pencil || busy() || plotting() || !guide.valid()) return false;
        pencilGuide = guide;
        symmetric = on;
        return true;
    }

    wstring pencilFailure() const
    {
        if (!pencilRejected()) return null;
        if (symmetric && pencilGuide.sectors)
            return pieces == PencilTrace.outsideGuide ? "Copy off page. Draw closer to the center."w :
                   "Try fewer sectors or a shorter stroke."w;
        return pieces == PencilTrace.outsideGuide ? "Reflection outside page. Move the axis or draw closer."w :
               symmetric ? "Both sides must fit. Try a shorter stroke."w :
               "Line too complex. Try a shorter stroke."w;
    }

    private Stabilizer steady;
    Stabilizer stabilizer() const { return steady; }

    bool cycleStabilizer(bool adaptive = false)
    {
        if (tool != Tool.pencil || busy() || plotting()) return false;
        steady = adaptive ? Stabilizer.adaptive : steady == Stabilizer.off ? Stabilizer.low :
                 steady == Stabilizer.low ? Stabilizer.high : Stabilizer.off;
        return true;
    }

    private bool pendingSamples;
    private int pieces;
    private uint pencilSeed;
    private double tolerance;

    bool pencilRejected() const { return part == Part.pencil && pieces < 0; }

    const(Stroke)[] pencilPreview() const
    {
        if (part != Part.pencil || pieces <= 0) return strokes[0..count];
        return staged[0..count+pieces];
    }

    private bool beginPencil(ref const View view, Point p, bool fine, ubyte level)
    {
        if (!inPage(p,layers.page) || !layers.writable(activeLayer)) return false;
        if (count == maxCurves) { full = true; return false; }
        snapshot();
        pieces = 0;
        pendingSamples = false;
        // Keep the feel consistent at different zoom levels and display DPIs.
        tolerance = clamp((fine ? 0.65 : 2.25)/view.scale(),0.001,100);
        pencil.start(p,(fine ? 1.5 : 3.5)/view.scale(),steady,view.scale(),level,layers.page,inputMillis);
        part = Part.pencil;
        return true;
    }
    Marquee area;

    @property int selected() const { return chosen.primary; }
    @property void selected(int i) { chosen.single(i); }
    ref const(Members) selectedMask() const { return chosen.parts; }
    int selectionCount() const { return chosen.parts.count; }
    bool multiple() const { return chosen.multiple(); }
    bool selectedAt(int i) const { return chosen.parts.has(i); }
    Bounds selectionBounds(bool hull = false) const { return chosen.bounds(strokes[0..count],hull); }
    float selectionWidth() const { return chosen.width(strokes[0..count]); }

    private void focusSelection(ref const Selection next)
    {
        chosen = next;
        if (selected >= 0) pen = strokes[selected].style;
    }

    bool toggleMember(int i)
    {
        if (busy() || plotting() || i < 0 || i >= count || !strokes[i].editable()) return false;
        if (protectedSelection()) selected = -1;
        chosen.toggle(i);
        if (selected >= 0) pen = strokes[selected].style;
        tool = Tool.edit;
        return true;
    }

    bool selectRows(const(int)[] rows, int primary = -1)
    {
        if (busy() || plotting()) return false;
        Selection result;
        foreach (i; rows) if (i >= 0 && i < count && strokes[i].editable()) result.add(i);
        if (result.parts.has(primary)) result.primary = primary;
        focusSelection(result);
        tool = Tool.edit;
        return true;
    }

    // The comparison supplies geometry only. Keep the working paint, brush
    // profile, gradients, layer membership, names and drawing order.
    PathRestore restorePaths(const(Stroke)[] saved, Page savedPage)
    {
        if (busy() || plotting() || selected < 0 || !savedPage.valid() || saved.length > maxCurves)
            return PathRestore.invalid;
        ObjectIndex ids;
        ids.build(saved);
        snapshot();
        bool changed;
        foreach (i; 0 .. count) if (selectedAt(i))
        {
            auto dest = &staged[i];
            const row = ids.find(dest.id);
            if (row < 0) return PathRestore.missing;
            const source = &saved[row];
            if (!source.editable() || !dest.editable() || source.maskFor || dest.maskFor)
                return PathRestore.protectedArt;
            if (source.closed() != dest.closed()) return PathRestore.kind;
            if (source.closed())
            {
                foreach (ref node; source.loop.nodes[0..source.loop.count])
                    if (!inPage(node.anchor,layers.page)) return PathRestore.bounds;
                dest.loop = source.loop;
            }
            else
            {
                if (!inPage(source.a,layers.page) || !inPage(source.b,layers.page)) return PathRestore.bounds;
                dest.a = source.a;
                dest.h1 = source.h1;
                dest.h2 = source.h2;
                dest.b = source.b;
            }
            if (dest.equivalent(strokes[i]))
            {
                *dest = strokes[i];
                continue;
            }
            if (!fitsResize(*dest,savedPage,layers.page,Point.init)) return PathRestore.bounds;
            changed = true;
        }
        if (!changed) return PathRestore.same;
        return commitAs(staged[0..count],chosen) ? PathRestore.restored : PathRestore.invalid;
    }

    bool selectColor(Channel channel, uint rgb)
    {
        if (busy() || plotting()) return false;
        const result = matchingPaint(strokes[0..count],channel,rgb,selected);
        if (!result.parts.count) return false;
        focusSelection(result);
        tool = Tool.edit;
        syncGradient();
        return true;
    }

    bool selectAll()
    {
        if (busy() || plotting()) return false;
        Selection result;
        foreach (i; 0 .. count) if (strokes[i].editable()) result.add(i);
        focusSelection(result);
        tool = Tool.edit;
        return true;
    }

    private void snapshot()
    {
        foreach (i; 0 .. count) staged[i] = strokes[i];
    }

    private bool commitAs(const(Stroke)[] items, ref const Selection next, const(LayerStack)* stack = null,
                          scope bool delegate() persist = null)
    {
        const changed = stack && *stack != layers;
        if (!(changed ? stack : &layers).ordered(items)) return false;
        if (!history.group(strokes[0..count],items,chosen,next,changed ? &layers : null,
                           activeLayer,stack,persist)) return false;
        if (changed)
        {
            layers = *stack;
            if (pencilGuide.axis.page != layers.page) resetGuides();
            if (layers.find(activeLayer) < 0) activeLayer = layers.preferred();
        }
        pendingRedo = full = false;
        count = cast(int)items.length;
        foreach (i; 0 .. count) strokes[i] = items[i];
        focusSelection(next);
        return true;
    }

    bool stepPossible(int direction) const
    {
        if (protectedSelection()) return false;
        foreach (i; 0 .. count)
        {
            const j = i+direction;
            if (selectedAt(i) && j >= 0 && j < count && !selectedAt(j) &&
                strokes[i].layer == strokes[j].layer) return true;
        }
        return false;
    }

    bool stepOrder(int direction, bool all = false)
    {
        if (busy() || plotting() || (direction != 1 && direction != -1) || !stepPossible(direction))
            return false;
        if (!multiple())
        {
            int target = selected+direction;
            if (all) while (target+direction >= 0 && target+direction < count &&
                strokes[target+direction].layer == strokes[selected].layer) target += direction;
            return arrange(target);
        }
        chosen.reorder(strokes[0..count],staged[0..count],direction,all);
        if (all && !layers.regroup(staged[0..count])) return false;
        return commitMany(staged[0..count]);
    }

    bool toggleSelectedState(bool lock)
    {
        if (!multiple()) return toggleState(selected,lock);
        if (busy() || plotting()) return false;
        snapshot();
        foreach (i; 0 .. count) if (selectedAt(i))
        {
            if (lock) staged[i].locked = true;
            else staged[i].hidden = true;
        }
        return commitMany(staged[0..count]);
    }

    bool setGroup(const(wchar)[] value)
    {
        if (busy() || plotting() || selected < 0 || protectedSelection() ||
            (value.length && !validName(value))) return false;
        snapshot();
        foreach (i; 0 .. count) if (selectedAt(i))
        {
            if (!staged[i].editable() || !staged[i].setGroup(value)) return false;
        }
        return staged[0..count] == scene() || commitAs(staged[0..count],chosen);
    }

    CoatState selectedCoat() const { return coatState(strokes[0..count],chosen.parts); }

    bool setCoat(bool share)
    {
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        snapshot();
        if (!assignCoat(staged[0..count],chosen.parts,share)) return false;
        return staged[0..count] == scene() || commitAs(staged[0..count],chosen);
    }

    bool groupedSelection() const
    {
        foreach (i; 0 .. count) if (selectedAt(i) && strokes[i].group[0]) return true;
        return false;
    }

    bool groupByPrefix()
    {
        if (busy() || plotting()) return false;
        snapshot();
        foreach (i; 0 .. count)
        {
            const s = &strokes[i];
            if (s.frozen() || s.group[0]) continue;
            const key = namePrefix(*s);
            if (key.length) staged[i].setGroup(key);
        }
        return commitAs(staged[0..count],chosen);
    }

    bool toggleGroupState(int index, bool lock)
    {
        if (busy() || plotting() || index < 0 || index >= count) return false;
        const key = strokes[index].group;
        bool set;
        foreach (i; 0 .. count) if (strokes[i].group == key && !strokes[i].layerLocked)
        {
            if (lock ? !strokes[i].locked : !strokes[i].hidden) { set = true; break; }
        }
        snapshot();
        foreach (i; 0 .. count) if (staged[i].group == key && !staged[i].layerLocked)
        {
            if (lock) staged[i].locked = set;
            else staged[i].hidden = set;
        }
        return commitMany(staged[0..count]);
    }

    // Preview uses the existing scratch buffer, without reserving IDs or
    // touching the selection, document, recovery state or Undo history.
    bool mirrorCopy(MirrorAxis axis, bool previewOnly = false)
    {
        axis.page = layers.page;
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        Selection copies;
        uint seed;
        if (!reflectCopies(strokes[0..count],staged,chosen.parts,axis,nextId,copies,seed)) return false;
        return finishCopies(copies,seed,previewOnly);
    }

    private int repeatCount;

    bool previewRepeat(RepeatPlan plan)
    {
        repeatCount = 0;
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        Selection copies;
        uint seed;
        if (!repeatCopies(strokes[0..count],staged,chosen.parts,layers.page,plan,nextId,copies,seed) ||
            !finishCopies(copies,seed,true)) return false;
        repeatCount = count+copies.parts.count;
        return true;
    }

    bool finishRepeat(RepeatPlan plan, bool accept)
    {
        const ready = repeatCount != 0;
        repeatCount = 0;
        return ready && accept && repeatSelection(plan);
    }

    bool repeatSelection(RepeatPlan plan)
    {
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        Selection copies;
        uint seed;
        if (!repeatCopies(strokes[0..count],staged,chosen.parts,layers.page,plan,nextId,copies,seed)) return false;
        return finishCopies(copies,seed,false);
    }

    bool copyToColumn(ref const FigureGuides g, int to)
    {
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        Selection copies;
        uint seed;
        if (!columnCopies(strokes[0..count],staged,chosen.parts,layers.page,g,to,nextId,copies,seed)) return false;
        return finishCopies(copies,seed,false);
    }

    private bool finishCopies(ref Selection copies, uint seed, bool previewOnly)
    {
        copies.primary = copies.primary - copies.parts.count + 1;
        foreach (i; 0 .. selected) if (selectedAt(i)) ++copies.primary;
        if (!orderCopies(copies)) return false;
        if (previewOnly) return true;
        if (!commitAs(staged[0..count+copies.parts.count],copies)) return false;
        nextId = seed;
        tool = Tool.edit;
        return true;
    }

    const(Stroke)[] mirrorPreview() const
    {
        return staged[0..count+selectionCount()];
    }

    uint copySeed() const { return nextId; }

    private bool orderCopies(ref Selection copies)
    {
        auto items = staged[0..count+copies.parts.count];
        if (layers.ordered(items)) return true;
        const main = items[copies.primary].id;
        if (!layers.regroup(items)) return false;
        Selection sorted;
        ObjectIndex existing;
        existing.build(strokes[0..count]);
        foreach (i, ref s; items) if (existing.find(s.id) < 0) sorted.add(cast(int)i);
        foreach (i, ref s; items) if (s.id == main) sorted.primary = cast(int)i;
        if (sorted.parts.count != copies.parts.count) return false;
        copies = sorted;
        return true;
    }

    private bool duplicateSet()
    {
        if (selectionCount() > maxCurves-count) { full = true; return false; }
        Mapping m;
        m.page = layers.page;
        m.offset = chosen.translation(strokes[0..count],Point(16,16),layers.page);
        int pos = count;
        while (pos && !selectedAt(pos-1)) --pos;
        foreach (i; 0 .. pos) staged[i] = strokes[i];
        Selection copies;
        int n = pos;
        foreach (i; 0 .. pos) if (selectedAt(i))
        {
            if (!m.apply(strokes[i],staged[n])) return false;
            prepareId();
            labelCopy(strokes[i],staged[n],nextId++);
            copies.add(n++);
        }
        copyCoats(strokes[0..count],staged[pos..n]);
        foreach (i; pos .. count) staged[n++] = strokes[i];
        tool = Tool.edit;
        return orderCopies(copies) && commitAs(staged[0..n],copies);
    }

    Tool tool;
    Part part;
    Style pen;
    bool full;
    Contour draft;
    private int nodeIndex;
    private NodeHit bentEdge;
    private bool bendLimit;

    bool bendRejected() const { return part == Part.bend && bendLimit; }

    Point bendPosition() const
    {
        if (part != Part.bend || selected < 0) return Point.init;
        const s = &strokes[selected];
        return s.closed() ? s.loop.at(bentEdge.index,bentEdge.t) : s.at(bentEdge.t);
    }
    private TransformDrag dragBox;

    bool transforming() const
    {
        return tool == Tool.transformBox && selected >= 0 && !protectedSelection();
    }

    bool transformRejected() const { return part == Part.transformBox && dragBox.rejected; }

    TransformFrame frame(ref const View view) const
    {
        const width = selectionWidth();
        if (part == Part.transformBox) return makeFrame(view,width,dragBox.bounds,dragBox.mapping);
        return makeFrame(view,width,selectionBounds());
    }

    AlignResult distribute(ObjectSpacing axis)
    {
        if (busy() || plotting() || selectionCount() < 3) return AlignResult.invalid;
        const result = distributeObjects(strokes[0..count],staged[0..count],chosen.parts,axis,layers.page);
        if (result == AlignResult.moved && !commitAs(staged[0..count],chosen)) return AlignResult.invalid;
        return result;
    }

    bool previewingGeometry() const { return repeatCount || sizing || pointIndex >= 0; }

    bool beginSizePreview()
    {
        if (busy() || plotting() || selected < 0) return false;
        foreach (i; 0 .. count)
            if (chosen.parts.has(i) && (!strokes[i].editable() || strokes[i].maskFor)) return false;
        originalBounds = selectionBounds();
        if (originalBounds.width() <= 1e-9 && originalBounds.height() <= 1e-9) return false;
        sizing = true;
        sizeReady = false;
        return true;
    }

    AlignResult previewPosition(Point offset) nothrow
    {
        if (!sizing) return AlignResult.invalid;
        sizeReady = false;
        if (offset == Point.init) return AlignResult.unchanged;
        Mapping m;
        m.page = layers.page;
        m.offset = offset;
        sizeReady = chosen.parts.apply(strokes[0..count],staged[0..count],m);
        return sizeReady ? AlignResult.moved : AlignResult.outside;
    }

    AlignResult previewSize(SelectionSize request) nothrow
    {
        if (!sizing) return AlignResult.invalid;
        const result = request.apply(strokes[0..count],staged[0..count],chosen.parts,originalBounds,layers.page);
        sizeReady = result == AlignResult.moved;
        return result;
    }

    bool finishSizePreview(bool accept)
    {
        if (!sizing) return false;
        const save = accept && sizeReady;
        sizing = sizeReady = false;
        return save && commitAs(staged[0..count],chosen);
    }

    AlignResult matchSize(SizeMatch dimensions)
    {
        if (busy() || plotting() || !multiple()) return AlignResult.invalid;
        const result = matchObjectSizes(strokes[0..count],staged[0..count],chosen.parts,selected,dimensions,layers.page);
        if (result == AlignResult.moved && !commitAs(staged[0..count],chosen)) return AlignResult.invalid;
        return result;
    }

    AlignResult alignToPrimary(ObjectAlignment target)
    {
        if (busy() || plotting() || !multiple()) return AlignResult.invalid;
        const result = alignObjects(strokes[0..count],staged[0..count],chosen.parts,selected,target,layers.page);
        if (result == AlignResult.moved && !commitAs(staged[0..count],chosen)) return AlignResult.invalid;
        return result;
    }

    // Revalidate all rows at the final drawing boundary. A failed
    // mapping or history allocation cannot publish a partial selection.
    bool changeLimb(ref const LimbWarp warp)
    {
        if (busy() || plotting() || selected < 0 || warp.rigid.page != layers.page ||
            !limbScope(scene(),chosen.parts)) return false;
        foreach (i; 0 .. count)
        {
            if (!chosen.parts.has(i)) staged[i] = strokes[i];
            else if (!warp.apply(strokes[i],staged[i])) return false;
        }
        if (scene() == staged[0..count]) return false;
        return commitAs(staged[0..count],chosen);
    }

    bool changeGeometry(Mapping m)
    {
        m.page = layers.page;
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        const before = strokes[selected];
        if (multiple())
        {
            if (!chosen.parts.apply(strokes[0..count],staged[0..count],m)) return false;
            return staged[0..count] == scene() || commitAs(staged[0..count],chosen);
        }
        if (!m.apply(before,strokes[selected])) return false;
        record(selected,before,strokes[selected]);
        return true;
    }

    bool transformObject(double x, double y, double angle)
    {
        if (selected < 0) return false;
        Mapping m;
        m.pivot = selectionBounds().center();
        m.sx = x;
        m.sy = y;
        m.angle(angle);
        return changeGeometry(m);
    }

    bool nudge(Point offset)
    {
        Mapping m;
        m.offset = offset;
        return changeGeometry(m);
    }

    private uint nextId = 1;
    private ulong saved;
    private History history;

    bool dirty() const { return plotting() || history.current != saved; }
    ulong revision() const { return history.current; }

    DrawingCapacity capacity() const
    {
        auto result = DrawingCapacity(layers.page,count,layers.count);
        result.undo = history.undoCount();
        result.redo = history.redoCount();
        result.historyBytes = history.bytes();
        foreach (ref path; strokes[0..count])
        {
            if (!path.closed()) continue;
            if (path.gradient.active())
            {
                const stops = path.gradient.count();
                if (stops > result.peakStops) result.peakStops = stops;
                if (stops == maxStops)
                {
                    if (!result.fullGradients) result.firstGradientId = path.id;
                    ++result.fullGradients;
                }
            }
            const n = path.loop.count;
            if (n > result.peakNodes) result.peakNodes = n;
            if (n == maxNodes)
            {
                if (!result.fullPaths) result.firstFullId = path.id;
                ++result.fullPaths;
            }
        }
        return result;
    }

    void recover(const(Stroke)[] items, ref const Contour unfinished, Style style, LayerStack stack = LayerStack.init)
    {
        load(items,stack);
        // Recovered work has no on-disk project baseline, even after Undo.
        saved = ulong.max;
        draft = unfinished;
        if (plotting())
        {
            pen = style;
            tool = Tool.path;
        }
    }
    private bool pendingRedo;
    bool protectRedo() const { return pendingRedo && canRedo(); }
    void markSaved() { saved = history.current; pendingRedo = false; }

    private void resetGuides()
    {
        symmetric = false;
        pencilGuide = PencilGuide.init;
        pencilGuide.axis.page = layers.page;
        pencilGuide.axis.center(false);
        pencilGuide.pivot = layers.page.middle();
    }

    void load(const(Stroke)[] items, LayerStack stack = LayerStack.init)
    {
        layers = stack;
        activeLayer = layers.preferred();
        fromCenter = false;
        gradientId = 0;
        count = cast(int)items.length;
        selected = -1;
        draft.count = 0;
        history.reset();
        saved = 0;
        pendingRedo = false;
        nextId = 1;
        pen = Style.init;
        resetGuides();
        tool = count ? Tool.edit : Tool.curve;
        part = Part.none;
        full = false;
        foreach (i, ref s; items)
        {
            strokes[i] = s;
            if (s.id >= nextId) nextId = s.id+1;
        }
    }

    // Even a hand-edited file with very large IDs must leave room for new objects.
    private void prepareId()
    {
        if (nextId == uint.max || !nextId) nextId = 1;
        for (;;)
        {
            bool taken;
            foreach (i; 0 .. count)
                if (strokes[i].id == nextId) { taken = true; break; }
            if (!taken) return;
            if (++nextId == uint.max) nextId = 1;
        }
    }

    int find(uint id) const
    {
        foreach (i; 0 .. count) if (strokes[i].id == id) return i;
        return -1;
    }

    bool selectId(uint id)
    {
        selected = find(id);
        if (selected < 0) return false;
        pen = strokes[selected].style;
        return true;
    }

    // Callers supply a validated, complete candidate. The same change
    // history backs local commands and full-file Live replacements.
    bool commitMany(const(Stroke)[] items)
    {
        if (busy() || plotting() || items.length > maxCurves) return false;
        const next = chosen.remap(strokes[0..count],items);
        return commitAs(items,next);
    }

    // A Live writer can replace its file after all fallible history work
    // and before any edit, selection or history state becomes visible.
    bool accept(const(Stroke)[] items, bool groupUndo = false, const(LayerStack)* stack = null,
                scope bool delegate() persist = null)
    {
        if (items.length > maxCurves) return false;
        const previous = chosen.remap(strokes[0..count],items);
        if (stack && layers != *stack)
        {
            const styleBefore = pen;
            if (!commitAs(items,previous,stack,persist)) return false;
            markSaved();
            pen = styleBefore;
            return true;
        }
        const oldTool = tool;
        const oldPen = pen;
        int n = cast(int)items.length;
        int i;
        while (i < n && i < count && strokes[i] == items[i]) ++i;
        if (i == n && i == count) return !persist || persist();
        const add = n > count, remove = n < count;
        // A mirrored insertion always restores the entire original selection
        // on Undo, even if the request creates only one new object.
        bool one = !groupUndo && n >= count-1 && n <= count+1;
        if (one && !add && !remove && strokes[i].id != items[i].id) one = false;
        for (int j = i+(add ? 0 : 1), k = i+(remove ? 0 : 1); one && j < count; ++j,++k)
            if (strokes[j] != items[k]) one = false;
        int from, to;
        if (one)
        {
            if (persist && !persist()) return false;
            const before = add ? Stroke.init : strokes[i];
            const after = remove ? Stroke.init : items[i];
            record(i,before,after);
            apply(i,before,after);
        }
        else if (count == n && detectReorder(items,i,from,to))
        {
            if (persist && !persist()) return false;
            record(from,strokes[from],strokes[from],to);
            reorder(from,to);
        }
        else if (!commitAs(items,previous,null,persist)) return false;
        tool = oldTool;
        pen = oldPen;
        focusSelection(previous);
        markSaved();
        return true;
    }

    private bool detectReorder(const(Stroke)[] items, int first, out int from, out int to) const
    {
        int last = count-1;
        while (last > first && strokes[last] == items[last]) --last;
        if (last == first) return false;
        // A single move rotates the changed subrange by exactly one step.
        bool up = strokes[first] == items[last];
        bool down = strokes[last] == items[first];
        foreach (j; first .. last)
        {
            if (up && strokes[j+1] != items[j]) up = false;
            if (down && strokes[j] != items[j+1]) down = false;
        }
        if (!up && !down) return false;
        from = up ? first : last;
        to = up ? last : first;
        return true;
    }

    private void reorder(int from, int to)
    {
        moveTo(strokes[0..count],from,to);
        selected = to;
        pen = strokes[to].style;
    }

    bool protectedSelection() const
    {
        return selected >= 0 && !strokes[selected].editable();
    }

    bool toggleState(int index, bool lock)
    {
        if (busy() || plotting() || index < 0 || index >= count) return false;
        if (strokes[index].layerLocked) return false;
        if (multiple() && selectedAt(index)) chosen.toggle(index);
        if (selected >= 0) pen = strokes[selected].style;
        const before = strokes[index];
        auto s = &strokes[index];
        if (lock) s.locked = !s.locked;
        else s.hidden = !s.hidden;
        record(index,before,*s);
        return true;
    }

    bool arrange(int to)
    {
        if (multiple() || busy() || plotting() || selected < 0 || protectedSelection() || to < 0 || to >= count || to == selected)
            return false;
        if (strokes[selected].layer != strokes[to].layer) return false;
        record(selected,strokes[selected],strokes[selected],to);
        reorder(selected,to);
        return true;
    }

    bool duplicate()
    {
        if (busy() || plotting() || selected < 0 || protectedSelection()) return false;
        if (multiple()) return duplicateSet();
        if (count == maxCurves) { full = true; return false; }
        prepareId();
        auto s = strokes[selected];
        labelCopy(strokes[selected],s,nextId++);
        s.coat = 0;
        auto d = Point(16,16);
        if (s.closed())
        {
            d = s.loop.translation(d,layers.page);
            if (!s.gradient.shift(d)) return false;
            foreach (i; 0 .. s.loop.count) s.loop.nodes[i].shift(d);
        }
        else
        {
            d.x = clamp(d.x,0,layers.page.width-(s.a.x > s.b.x ? s.a.x : s.b.x));
            d.y = clamp(d.y,0,layers.page.height-(s.a.y > s.b.y ? s.a.y : s.b.y));
            s.a = plus(s.a,d);
            s.h1 = plus(s.h1,d);
            s.h2 = plus(s.h2,d);
            s.b = plus(s.b,d);
        }
        record(selected+1,Stroke.init,s);
        apply(selected+1,Stroke.init,s);
        tool = Tool.edit;
        return true;
    }

    bool rename(const(wchar)[] value)
    {
        if (multiple() || busy() || selected < 0 || protectedSelection() || !validName(value)) return false;
        auto s = &strokes[selected];
        const old = *s;
        s.name[] = 0;
        foreach (i,c; value) s.name[i] = c;
        record(selected,old,*s);
        return true;
    }
    private Point origin, snapReference;
    private Stroke original;
    private Style oldPen;
    private int prior;
    private Samples scratch;

    bool plotting() const { return draft.count > 0; }
    bool closedSelection() const { return selected >= 0 && strokes[selected].closed(); }
    bool fromCenter, snapGrid;
    int cornerPercent, polygonSides, starDepth;
    private int savedCorner, savedSides, savedDepth;

    bool adjustShape(ref const View view, Point cursor, int direction, bool depth, bool square)
    {
        if (part != Part.draw || tool != Tool.box || (direction != 1 && direction != -1)) return false;
        if (depth && starDepth) starDepth = cast(int)clamp(starDepth+direction*5,35,90);
        else if (depth) return false;
        else if (cornerPercent) cornerPercent = cast(int)clamp(cornerPercent+direction*5,5,45);
        else if (starDepth) polygonSides = cast(int)clamp(polygonSides+2*direction,8,16);
        else if (polygonSides) polygonSides = cast(int)clamp(polygonSides+direction,3,16);
        else return false;
        move(view,cursor,square);
        return true;
    }
    bool regularShape() const { return tool == Tool.ellipse || tool == Tool.box; }
    bool shapeTool() const { return regularShape() || tool == Tool.path; }

    bool toggleOrigin(ref const View view, Point cursor, bool square)
    {
        if (!regularShape() || (busy() && part != Part.draw)) return false;
        fromCenter = !fromCenter;
        if (part == Part.draw) move(view,cursor,square);
        return true;
    }
    bool shapeStyle() const { return selected >= 0 ? closedSelection() : shapeTool(); }
    bool canHide(Channel ch) const
    {
        if (multiple()) return false;
        if (ch == Channel.stroke && !shapeStyle()) return false;
        return style().paint.canHide(ch);
    }

    void paint(Channel ch, uint rgb, bool hide = false)
    {
        if (multiple() || busy() || protectedSelection() || (hide && !canHide(ch))) return;
        if (hide) pen.paint.hide(ch);
        else pen.paint.set(ch,rgb);
        if (selected < 0) return;
        const old = strokes[selected];
        strokes[selected].style.paint = pen.paint;
        record(selected,old,strokes[selected]);
    }

    void appearance(bool outline, bool solid)
    {
        if (multiple() || busy() || protectedSelection() || !shapeStyle() || (!outline && !solid)) return;
        pen.paint.outline = outline;
        pen.paint.solid = solid;
        if (selected < 0) return;
        const old = strokes[selected];
        strokes[selected].style.paint = pen.paint;
        record(selected,old,strokes[selected]);
    }

    void use(Tool next)
    {
        if (busy() || plotting()) return;
        gradientId = 0;
        tool = next;
        cornerPercent = polygonSides = starDepth = 0;
        if (shapeTool() || tool == Tool.curve || tool == Tool.pencil || tool == Tool.eraser) selected = -1;
        if (tool == Tool.curve || tool == Tool.pencil) pen.paint.outline = true;
    }

    void popPoint()
    {
        if (!busy() && plotting()) --draft.count;
    }

    bool canClose() const
    {
        return plotting() ? draft.count >= 3 : (!multiple() && selected >= 0 && !protectedSelection() && !closedSelection());
    }

    void closePath()
    {
        if (busy() || !canClose()) return;
        if (plotting())
        {
            const index = newRow();
            if (index < 0) return;
            draft.finishCorners();
            selected = index;
            auto s = &strokes[selected];
            s.id = nextId++;
            s.style = pen;
            s.loop = draft;
            s.defaultName();
            draft.count = 0;
            record(selected,Stroke.init,*s);
            tool = Tool.edit;
        }
        else
        {
            auto s = &strokes[selected];
            const old = *s;
            s.coat = 0;
            s.resetTaper();
            s.pressure = Pressure.init;
            s.dynamics = Dynamics.init;
            s.loop.closeCurve(s.a,s.h1,s.h2,s.b);
            record(selected,old,*s);
        }
    }

    private bool place(ref const View view, Point p, bool snap)
    {
        if (!layers.writable(activeLayer)) return false;
        if (count == maxCurves) { full = true; return false; }
        if (draft.count >= 3 && length(minus(view.screen(draft.nodes[0].anchor),p)) <= 10)
        {
            closePath();
            return false;
        }
        const press = view.document(p);
        if (!inPage(press,layers.page)) return false;
        const pos = snap && plotting() ? angleEndpoint(draft.nodes[draft.count-1].anchor,press,layers.page) :
                    snapGrid ? view.gridPoint(press) : press;
        if (snapGrid && draft.count >= 3 && pos == draft.nodes[0].anchor)
        {
            closePath();
            return false;
        }
        if (plotting() &&
            length(minus(draft.nodes[draft.count-1].anchor,pos)) < 0.01) return false;
        if (!draft.add(pos)) return false;
        origin = press;
        selected = -1;
        part = Part.place;
        return true;
    }

    private Part nodeGrip(ref const View view, Point p, bool handlesFirst, out int index) const
    {
        const loop = &strokes[selected].loop;
        Part result;
        double best = 81;
        foreach (i; 0 .. loop.count)
        {
            const n = &loop.nodes[i];
            foreach (kind; [Part.vertex,Part.incoming,Part.outgoing])
            {
                const loc = kind == Part.vertex ? n.anchor :
                             (kind == Part.incoming ? n.incoming : n.outgoing);
                const delta = minus(view.screen(loc),p);
                const d = dot(delta,delta);
                if (d >= 81) continue;
                if (handlesFirst && result > Part.vertex && kind == Part.vertex) continue;
                if (d < best || (handlesFirst && result == Part.vertex && kind > Part.vertex))
                {
                    result = kind;
                    index = i;
                    best = d;
                }
            }
        }
        return result;
    }

    bool canPositionPoint() const
    {
        return selected >= 0 && !editingGradient() && !multiple() && tool == Tool.edit &&
            !protectedSelection() && !busy() && !plotting();
    }

    bool refining() const { return canPositionPoint() && closedSelection(); }

    NodeHit targetPoint(ref const View view, Point p) const
    {
        if (!canPositionPoint() || !view.contains(p)) return NodeHit.init;
        if (closedSelection())
        {
            int index;
            const part = nodeGrip(view,p,false,index);
            if (part == Part.incoming || part == Part.outgoing)
                return NodeHit(index,0,false,part == Part.incoming ? PointKind.incoming : PointKind.outgoing);
            return targetNode(view,p);
        }
        const hit = grip(view,p);
        if (hit == Part.first) return NodeHit(0,0,false,PointKind.outgoing);
        if (hit == Part.second) return NodeHit(1,0,false,PointKind.incoming);
        if (hit == Part.start || hit == Part.end) return NodeHit(hit == Part.end ? 1 : 0,0,true);
        return NodeHit.init;
    }

    bool beginPointPreview(int index, out Point originalPoint, PointKind kind = PointKind.anchor)
    {
        if (!canPositionPoint()) return false;
        const s = &strokes[selected];
        if (index < 0 || index >= (s.closed() ? s.loop.count : 2)) return false;
        if (kind == PointKind.anchor) originalPoint = s.closed() ? s.loop.nodes[index].anchor : index ? s.b : s.a;
        else
        {
            if (kind != PointKind.incoming && kind != PointKind.outgoing) return false;
            const outgoing = kind == PointKind.outgoing;
            if (s.closed()) originalPoint = outgoing ? s.loop.nodes[index].outgoing : s.loop.nodes[index].incoming;
            else if (outgoing == (index == 0)) originalPoint = outgoing ? s.h1 : s.h2;
            else return false;
        }
        pointKind = kind;
        snapshot();
        pointIndex = index;
        pointReady = false;
        return true;
    }

    AlignResult previewPoint(Point target, HandleLink link = HandleLink.independent) nothrow
    {
        if (pointIndex < 0) return AlignResult.invalid;
        pointReady = false;
        const i = chosen.primary;
        staged[i] = strokes[i];
        if (pointKind == PointKind.anchor)
        {
            if (link != HandleLink.independent || !positionAnchor(staged[i],pointIndex,target,layers.page))
                return AlignResult.outside;
        }
        else if (!positionHandle(staged[i],pointIndex,pointKind,target,link)) return AlignResult.outside;
        if (staged[i] == strokes[i]) return AlignResult.unchanged;
        pointReady = true;
        return AlignResult.moved;
    }

    bool finishPointPreview(bool accept)
    {
        if (pointIndex < 0) return false;
        const changed = accept && pointReady;
        pointIndex = -1;
        pointReady = false;
        if (!changed) return false;
        const before = strokes[selected];
        strokes[selected] = staged[selected];
        record(selected,before,strokes[selected]);
        return true;
    }

    NodeHit targetNode(ref const View view, Point p) const
    {
        if (!refining() || !view.contains(p)) return NodeHit.init;
        return locate(strokes[selected].loop,view.document(p),9/view.scale());
    }

    bool editNode(NodeHit target, NodeOp op)
    {
        if (!refining() || target.index < 0) return false;
        const old = strokes[selected];
        if (!refine(strokes[selected].loop,op,target.index,target.vertex ? 0.5 : target.t,layers.page)) return false;
        record(selected,old,strokes[selected]);
        return true;
    }

    private void moveShape(Point pos, Point d, bool square, bool linked)
    {
        auto s = &strokes[selected];
        if (part == Part.draw)
        {
            auto corner = onPage(pos,layers.page);
            if (fromCenter)
            {
                // Both the pointed corner and its reflection must fit.
                const rx = origin.x < layers.page.width-origin.x ? origin.x : layers.page.width-origin.x;
                const ry = origin.y < layers.page.height-origin.y ? origin.y : layers.page.height-origin.y;
                corner = plus(origin,Point(clamp(d.x,-rx,rx),clamp(d.y,-ry,ry)));
            }
            if (square)
            {
                const dx = corner.x-origin.x, dy = corner.y-origin.y;
                const ax = dx < 0 ? -dx : dx, ay = dy < 0 ? -dy : dy;
                const side = ax < ay ? ax : ay;
                corner = plus(origin,Point(dx < 0 ? -side : side,dy < 0 ? -side : side));
            }
            s.a = fromCenter ? onPage(minus(origin,minus(corner,origin)),layers.page) : origin;
            s.b = onPage(corner,layers.page);
            if (tool == Tool.box && polygonSides) s.loop.polygon(s.a,s.b,polygonSides,100-starDepth);
            else if (tool == Tool.box && cornerPercent) s.loop.roundedBox(s.a,s.b,cornerPercent);
            else s.loop.box(s.a,s.b,tool == Tool.ellipse);
            return;
        }
        if (part == Part.body)
        {
            d = original.loop.translation(d,layers.page);
            auto g = original.gradient;
            if (!g.shift(d)) return;
            s.gradient = g;
            foreach (i; 0 .. original.loop.count)
            {
                s.loop.nodes[i] = original.loop.nodes[i];
                s.loop.nodes[i].shift(d);
            }
            return;
        }
        auto n = &s.loop.nodes[nodeIndex];
        *n = original.loop.nodes[nodeIndex];
        if (part == Part.vertex) n.shift(minus(onPage(plus(n.anchor,d),layers.page),n.anchor));
        else if (part == Part.incoming) n.incoming = plus(n.incoming,d);
        else if (part == Part.outgoing) n.outgoing = plus(n.outgoing,d);
        if (linked && (part == Part.incoming || part == Part.outgoing))
            couple(*n,part == Part.outgoing,square);
    }

    bool canUndo() const { return plotting() || history.canUndo(); }
    bool canRedo() const { return !plotting() && history.canRedo(); }
    bool busy() const { return previewingGeometry() || paintOpen || part != Part.none; }
    Style style() const { return selected >= 0 ? strokes[selected].style : pen; }

    private void record(int index, Stroke before, Stroke after, int destination = -1)
    {
        if (history.single(index,before,after,destination)) pendingRedo = false;
    }

    private void apply(int index, Stroke from, Stroke to)
    {
        full = false;
        if (!to.id)
        {
            foreach (i; index+1 .. count) strokes[i-1] = strokes[i];
            --count;
            selected = -1;
            return;
        }
        if (!from.id)
        {
            for (int i = count; i > index; --i) strokes[i] = strokes[i-1];
            ++count;
        }
        strokes[index] = to;
        selected = index;
        pen = to.style;
    }

    void undo()
    {
        if (busy() || !canUndo()) return;
        if (plotting()) { popPoint(); return; }
        travel(false);
    }

    void redo()
    {
        if (!busy() && canRedo()) travel(true);
    }

    private void travel(bool forward)
    {
        if (!history.travel(strokes,count,chosen,forward,&layers,&activeLayer)) return;
        if (pencilGuide.axis.page != layers.page) resetGuides();
        if ((tool == Tool.eraser || tool == Tool.pencil) && selected >= 0) tool = Tool.edit;
        if (selected >= 0) pen = strokes[selected].style;
        full = false;
        pendingRedo = canRedo();
    }

    void erase()
    {
        if (plotting()) { popPoint(); return; }
        if (busy() || selected < 0 || protectedSelection()) return;
        if (multiple())
        {
            int n;
            foreach (i; 0 .. count) if (!selectedAt(i)) staged[n++] = strokes[i];
            commitMany(staged[0..n]);
            return;
        }
        record(selected,strokes[selected],Stroke.init);
        apply(selected,strokes[selected],Stroke.init);
    }

    void setProfile(Profile profile)
    {
        if (multiple() || busy() || protectedSelection() || shapeStyle()) return;
        pen.profile = profile;
        if (selected < 0) return;
        const old = strokes[selected];
        strokes[selected].style.profile = profile;
        strokes[selected].resetTaper();
        record(selected,old,strokes[selected]);
    }

    // The library belongs to this editor window and survives document changes.
    PalettePage personal = initialPalette;
    BrushBook brushes = starterBrushes;

    bool captureBrush(out Brush item) const
    {
        if (!canPressure() || busy()) return false;
        const s = style();
        item = Brush(s.width,s.profile,s.paint.stroke,s.paint.strokeOpacity,steady,profilePoints());
        item.dynamics = profileInk();
        item.dynamics.start = 0;
        item.dynamics.end = 1;
        return item.valid();
    }

    bool chooseBrush(int slot)
    {
        if (slot < 0 || slot >= brushCount || busy() || plotting() || multiple()) return false;
        const item = brushes.slots[slot];
        if (!item.valid()) return false;
        use(Tool.pencil);
        item.configure(pen);
        brush = item.pressure;
        curveInk = item.dynamics;
        steady = item.steady;
        return true;
    }

    bool applyBrush(int slot)
    {
        if (slot < 0 || slot >= brushCount || busy() || selected < 0 || !canPressure()) return false;
        auto s = &strokes[selected];
        const old = *s;
        if (!brushes.slots[slot].apply(*s)) return false;
        pen = s.style;
        record(selected,old,*s);
        return true;
    }

    const(PalettePage)* palette(int page) const
    {
        if (page == personalIndex) return &personal;
        return page >= 0 && page < builtins.length ? &builtins[page] : null;
    }

    bool applyPreset(ref const Preset item)
    {
        if (busy() || !canGradient()) return false;
        auto s = &strokes[selected];
        const old = *s;
        if (!item.apply(*s)) return false;
        pen.paint.fill = s.style.paint.fill;
        if (editingGradient()) stopChoice = 0;
        record(selected,old,*s);
        return true;
    }

    // Selection and drag state are transient. The shape owns the axis and stops.
    private uint gradientId;
    private int stopChoice, oldChoice;
    private double stopOffset = 0;

    int stopIndex() const
    {
        if (!editingGradient()) return 0;
        const last = strokes[selected].gradient.count()-1;
        return stopChoice > last ? last : stopChoice;
    }

    ColorStop currentStop() const
    {
        if (!editingGradient()) return ColorStop.init;
        const s = &strokes[selected];
        return s.gradient.at(stopIndex(),s.style.paint.fill);
    }

    void selectStop(int i)
    {
        if (busy() || !editingGradient()) return;
        const n = strokes[selected].gradient.count();
        stopChoice = i < 0 ? 0 : (i >= n ? n-1 : i);
    }

    void nextStop()
    {
        if (editingGradient()) selectStop((stopIndex()+1)%strokes[selected].gradient.count());
    }

    bool innerStop() const
    {
        const i = stopIndex();
        return i > 0 && i < strokes[selected].gradient.count()-1;
    }

    bool addStop()
    {
        if (busy() || !editingGradient()) return false;
        auto s = &strokes[selected];
        const old = *s;
        int widest, pos, a;
        foreach (i; 1 .. s.gradient.count())
        {
            const b = s.gradient.at(i,0).position;
            if (b-a > widest) { widest = b-a; pos = (a+b)/2; }
            a = b;
        }
        const index = s.gradient.insert(pos,s.style.paint.fill);
        if (index < 0) return false;
        stopChoice = index;
        record(selected,old,*s);
        return true;
    }

    void deleteStop()
    {
        if (busy() || !innerStop()) return;
        auto s = &strokes[selected];
        const old = *s;
        const index = stopIndex();
        if (!s.gradient.remove(index)) return;
        stopChoice = index;
        record(selected,old,*s);
    }

    void nudgeStop(int delta)
    {
        if (busy() || !innerStop()) return;
        const old = strokes[selected];
        strokes[selected].gradient.moveStop(stopIndex(),currentStop().position+delta);
        record(selected,old,strokes[selected]);
    }

    // One insertion, including the subsequent drag, makes one Undo step.
    bool beginStrip(double percent, double tolerance)
    {
        if (busy() || !editingGradient()) return false;
        auto s = &strokes[selected];
        original = *s;
        oldChoice = stopIndex();
        int hit = -1;
        double best = tolerance;
        foreach (i; 0 .. s.gradient.count())
        {
            const d = s.gradient.at(i,0).position-percent;
            const distance = d < 0 ? -d : d;
            if (distance <= best) { best = distance; hit = i; }
        }
        if (hit < 0) hit = s.gradient.insert(cast(int)(percent+0.5),s.style.paint.fill);
        if (hit < 0) return false;
        stopChoice = hit;
        stopOffset = currentStop().position-percent;
        part = Part.stopStrip;
        return true;
    }

    void moveStrip(double percent)
    {
        if (part != Part.stopStrip || !innerStop()) return;
        strokes[selected].gradient.moveStop(stopIndex(),cast(int)(percent+stopOffset+0.5));
    }

    bool canGradient() const
    {
        return !multiple() && !plotting() && closedSelection() && !protectedSelection() &&
               strokes[selected].style.paint.solid;
    }

    bool editingGradient() const
    {
        return gradientId && tool == Tool.edit && canGradient() &&
            strokes[selected].id == gradientId && strokes[selected].gradient.active();
    }

    void syncGradient()
    {
        if (!editingGradient()) gradientId = 0;
        else stopChoice = stopIndex();
    }

    void toggleGradient()
    {
        if (busy()) return;
        if (editingGradient()) { gradientId = 0; return; }
        if (!canGradient()) return;
        use(Tool.edit);
        gradientId = strokes[selected].id;
        if (!strokes[selected].gradient.active()) setGradient(FillKind.linear);
        stopChoice = strokes[selected].gradient.count()-1;
    }

    void setGradient(FillKind kind, bool reset = false)
    {
        if (busy() || !canGradient()) return;
        auto s = &strokes[selected];
        const old = *s;
        auto g = &s.gradient;
        if (kind == FillKind.solid)
        {
            *g = Gradient.init;
            gradientId = 0;
        }
        else
        {
            if (!g.active())
            {
                // Pick a second color that contrasts even with black or white.
                const c = s.style.paint.fill;
                const bright = ((c>>16)*3 + ((c>>8)&255)*6 + (c&255)) >= 1280;
                g.endColor = ((c & 0xfefefe) >> 1) + (bright ? 0 : 0x808080);
            }
            if (reset || g.kind != kind) fitAxis(*g,*s,kind);
            if (!g.valid()) { *s = old; return; }
        }
        record(selected,old,*s);
    }

    // A pick only changes the target RGB and enables that paint, just like
    // choosing a swatch. Stop numbers in this helper are one-based, or zero for paint.
    static bool pickColor(ref Stroke s, Channel channel, int stop, uint rgb)
    {
        if (s.frozen() || rgb > 0xffffff || (channel == Channel.fill && !s.closed())) return false;
        if (!stop) s.style.paint.set(channel,rgb);
        else
        {
            if (channel != Channel.fill || !s.style.paint.solid || !s.gradient.active() ||
                stop < 1 || stop > s.gradient.count()) return false;
            if (stop == 1) s.style.paint.fill = rgb;
            else if (stop == s.gradient.count()) s.gradient.endColor = rgb;
            else s.gradient.middle[stop-2].rgb = rgb;
        }
        return true;
    }

    bool canPick(Channel channel) const
    {
        return !multiple() && !busy() && !plotting() && !protectedSelection() &&
               (selected < 0 || channel == Channel.stroke || closedSelection());
    }

    bool applySample(Channel channel, uint rgb)
    {
        if (!canPick(channel) || rgb > 0xffffff) return false;
        if (selected < 0) { pen.paint.set(channel,rgb); return true; }
        auto s = &strokes[selected];
        const old = *s;
        const stop = editingGradient() ? stopIndex()+1 : 0;
        if (!pickColor(*s,stop ? Channel.fill : channel,stop,rgb)) return false;
        pen.paint = s.style.paint;
        record(selected,old,*s);
        return true;
    }

    void colorStop(uint rgb)
    {
        if (editingGradient()) applySample(Channel.fill,rgb & 0xffffff);
    }

    bool previewingPaint() const { return paintOpen; }

    Tone availableTone() const
    {
        if (busy() || plotting() || selected < 0) return Tone.init;
        return toneChannels(strokes[0..count],chosen.parts);
    }

    bool beginPaintPreview()
    {
        const options = availableTone();
        if (!options.stroke && !options.fill) return false;
        snapshot();
        paintOpen = true;
        paintReady = false;
        return true;
    }

    // Each dialog change starts from the committed scene, including invalid
    // input and no matches. A preview never accumulates previous changes.
    private int stagePaint(T)(T settings) nothrow
    {
        if (!paintOpen) return 0;
        int changed;
        foreach (i; 0 .. count) if (chosen.parts.has(i))
        {
            staged[i] = strokes[i];
            if (settings.apply(staged[i])) ++changed;
        }
        paintReady = changed != 0;
        return changed;
    }

    bool previewLight(LightChange settings) nothrow
    {
        if (!paintOpen) return false;
        staged[0..count] = strokes[0..count];
        paintReady = settings.apply(staged[0..count],chosen.parts);
        if (!paintReady) staged[0..count] = strokes[0..count];
        return paintReady;
    }

    bool previewTone(Tone settings) nothrow { return stagePaint(settings) != 0; }
    bool previewHue(HueShift settings) nothrow { return stagePaint(settings) != 0; }
    bool previewSaturation(Saturation settings) nothrow { return stagePaint(settings) != 0; }

    int previewReplacement(ColorReplacement change) nothrow { return stagePaint(change); }

    bool finishPaintPreview(bool apply)
    {
        if (!paintOpen) return false;
        paintOpen = false;
        if (!apply || !paintReady) return false;
        auto items = staged[0..count];
        if (items == strokes[0..count]) return true;
        return commitAs(items,chosen);
    }

    AppearanceResult pasteAppearance(ref const Stroke source)
    {
        if (busy() || plotting() || selected < 0) return AppearanceResult.invalid;
        snapshot();
        const result = applyAppearance(staged[0..count],chosen.parts,source);
        if (result != AppearanceResult.changed) return result;
        if (!commitAs(staged[0..count],chosen)) return AppearanceResult.invalid;
        use(Tool.edit);
        return result;
    }

    bool canReverseSelection() const
    {
        return !busy() && !plotting() && editableGradients(strokes[0..count],chosen.parts);
    }

    private bool shadeSet(bool match)
    {
        if (busy() || plotting() || !multiple()) return false;
        snapshot();
        auto items = staged[0..count];
        if (match ? !matchStops(items,chosen.parts,selected) :
                    !reverseFills(items,chosen.parts)) return false;
        if (items == strokes[0..count]) return true;
        return commitAs(items,chosen);
    }

    bool matchSelectionStops() { return shadeSet(true); }

    bool reverseSelection()
    {
        if (multiple()) return shadeSet(false);
        if (!canReverseSelection()) return false;
        auto s = &strokes[selected];
        const old = *s;
        s.gradient.reverse(s.style.paint.fill);
        if (*s == old) return true;
        pen.paint.fill = s.style.paint.fill;
        if (innerStop()) stopChoice = s.gradient.count()-1-stopIndex();
        record(selected,old,*s);
        return true;
    }

    void swapStops()
    {
        if (editingGradient()) reverseSelection();
    }

    private int hitStop(ref const View view, Point p) const
    {
        const g = &strokes[selected].gradient;
        int hit = -1;
        double best = 121;
        foreach (i; 0 .. g.count())
        {
            const point = plus(g.start,times(minus(g.end,g.start),g.at(i,0).position*0.01));
            const delta = minus(view.screen(point),p);
            const d = dot(delta,delta);
            if (d < best || (d == best && i == stopIndex())) { hit = i; best = d; }
        }
        return hit;
    }

    private Part gradientGrip(ref const View view, Point p) const
    {
        const i = hitStop(view,p);
        if (i < 0) return Part.none;
        return i == 0 ? Part.fillStart :
            (i == strokes[selected].gradient.count()-1 ? Part.fillEnd : Part.stopCanvas);
    }

    // A drag previews a private scene. Commit the layer and its inherited
    // values together, including when there are no objects on this layer.
    private int pendingLayerOpacity;

    int shownLayerOpacity() const
    {
        if (part == Part.layerOpacity) return pendingLayerOpacity;
        return layers.rows[layers.find(activeLayer)].opacity;
    }

    bool beginLayerOpacity()
    {
        if (busy() || plotting() || layers.rows[layers.find(activeLayer)].locked) return false;
        pendingLayerOpacity = shownLayerOpacity();
        snapshot();
        part = Part.layerOpacity;
        return true;
    }

    void previewLayerOpacity(int value)
    {
        if (part != Part.layerOpacity) return;
        pendingLayerOpacity = value < 0 ? 0 : value > 100 ? 100 : value;
        foreach (ref s; staged[0..count])
            if (s.layer == activeLayer) s.layerOpacity = pendingLayerOpacity;
    }

    void stepLayerOpacity(int delta)
    {
        if (!beginLayerOpacity()) return;
        previewLayerOpacity(pendingLayerOpacity+delta);
        finish();
    }

    int shownOpacity(Channel which) const
    {
        return editingGradient() && which == Channel.fill ? currentStop().opacity : style().paint.opacity(which);
    }

    bool canAdjust(Channel which) const
    {
        if (multiple() || protectedSelection()) return false;
        if (which == Channel.fill && !shapeStyle()) return false;
        return style().paint.visible(which);
    }

    private Channel coverage;

    void beginOpacity(Channel which)
    {
        if (busy() || !canAdjust(which)) return;
        part = Part.opacity;
        coverage = which;
        oldPen = pen;
        if (selected >= 0) original = strokes[selected];
    }

    void previewOpacity(int value)
    {
        if (part != Part.opacity) return;
        const percent = value < 0 ? 0 : value > 100 ? 100 : value;
        if (editingGradient() && coverage == Channel.fill)
        {
            strokes[selected].gradient.setAlpha(stopIndex(),percent);
            return;
        }
        pen.paint.setOpacity(coverage,percent);
        if (selected >= 0) strokes[selected].style.paint.setOpacity(coverage,percent);
    }

    void stepOpacity(Channel which, int delta)
    {
        if (busy()) return;
        beginOpacity(which);
        previewOpacity(shownOpacity(which)+delta);
        finish();
    }

    void beginWidth()
    {
        if (multiple() || busy() || protectedSelection()) return;
        part = Part.width;
        oldDiameter = diameter;
        oldPen = pen;
        if (selected >= 0) original = strokes[selected];
    }

    void previewWidth(float width)
    {
        if (part != Part.width) return;
        const size = width < minWidth ? minWidth : (width > maxWidth ? maxWidth : width);
        if (!validWidth(size)) return;
        if (tool == Tool.eraser) { diameter = size < 1 ? 1 : cast(int)size; return; }
        pen.width = size;
        if (selected >= 0) strokes[selected].style.width = pen.width;
    }

    void stepWidth(float delta)
    {
        if (busy()) return;
        beginWidth();
        previewWidth(shownWidth() + delta);
        finish();
    }

    // Test in screen units so that the grip remains usable at either zoom limit.
    Part grip(ref const View view, Point p, bool handlesFirst = false) const
    {
        if (selected < 0 || tool == Tool.pan || protectedSelection() || (multiple() && !transforming())) return Part.none;
        if (editingGradient()) return gradientGrip(view,p);
        if (transforming())
        {
            const g = frame(view).hit(p);
            if (g == Grip.body) return Part.body;
            return g == Grip.none ? Part.none : Part.transformBox;
        }
        int index;
        if (closedSelection()) return nodeGrip(view,p,handlesFirst,index);
        const s = &strokes[selected];
        double best = 9*9;
        Part hit;
        foreach (kind; [Part.start, Part.end, Part.first, Part.second])
        {
            const handle = kind == Part.first || kind == Part.second;
            const location = kind == Part.start ? s.a : (kind == Part.end ? s.b :
                             (kind == Part.first ? s.h1 : s.h2));
            const delta = minus(p,view.screen(location));
            const d = dot(delta,delta);
            if (d < best || (handlesFirst && handle && d < 81 && hit < Part.first))
            {
                hit = kind;
                best = d;
            }
        }
        return hit;
    }

    // Ordinary clicks stop at the first editable hit. Overlap navigation
    // collects the same hits front to back without changing stacking order.
    int pick(ref const View view, Point p)
    {
        int[1] hit = void;
        return hitsAt(view,p,hit[]) ? hit[0] : -1;
    }

    bool stepPick(ref const View view, Point p, bool backwards, out int rank, out int total)
    {
        if (busy() || plotting() || tool != Tool.edit || !view.contains(p)) return false;
        int[maxCurves] hits = void;
        total = hitsAt(view,p,hits[]);
        if (!total) return false;
        int at = backwards ? total-1 : 0;
        foreach (j; 0 .. total) if (hits[j] == selected)
        {
            at = (j+(backwards ? total-1 : 1))%total;
            break;
        }
        rank = at+1;
        use(Tool.edit);
        selected = hits[at];
        pen = strokes[selected].style;
        return true;
    }

    private int hitsAt(ref const View view, Point p, int[] hits)
    {
        const point = view.document(p);
        if (!inPage(point,layers.page) || !hits.length) return 0;
        int found;
        const mask = onMask();
        uint testedBase;
        bool covered;
        foreach_reverse (i; 0 .. count)
        {
            const s = &strokes[i];
            if (mask ? s.layer != activeLayer : s.maskFor != 0) continue;
            if (!s.editable() || !scratch.hit(*s,point,5/view.scale(),view.zoom) ||
                !scratch.maskAllows(strokes[0..count],*s,point,view.zoom)) continue;
            // Do not grab an invisible extension of a clipped stroke. Locked
            // bases still supply coverage. Test each base only once per pick.
            if (s.clipBase && testedBase != s.clipBase)
            {
                testedBase = s.clipBase;
                covered = scratch.coveredBy(strokes[0..i],testedBase,point,0,view.zoom);
            }
            if (s.clipBase && !covered) continue;
            hits[found++] = i;
            if (found == hits.length) break;
        }
        return found;
    }

    // Desktop selection adds a drag rectangle on empty space. A control
    // or an active transform grip still wins over Shift selection.
    bool press(ref const View view, Point p, bool shift, bool control, ubyte level = 100)
    {
        if (tool == Tool.edit && multiple() && shift && control)
        {
            if (!canReverseSelection()) return false;
            snapshot();
            origin = view.document(p);
            part = Part.fillAxis;
            return true;
        }
        if (editingGradient() && !busy())
        {
            original = strokes[selected];
            origin = view.document(p);
            oldChoice = stopIndex();
            part = gradientGrip(view,p);
            if (part == Part.none) part = Part.fillAxis;
            else stopChoice = hitStop(view,p);
            return true;
        }
        if (busy() || plotting() || tool != Tool.edit) return begin(view,p,shift,control,level);
        if (grip(view,p,shift) != Part.none) return begin(view,p,shift,false);
        if (control && !shift && canPositionPoint() && view.contains(p))
        {
            const point = view.document(p);
            const edge = locateEdge(strokes[selected],point,9/view.scale());
            if (!edge.vertex && edge.index >= 0 && edge.t > 0 && edge.t < 1)
            {
                original = strokes[selected];
                origin = point;
                bentEdge = edge;
                bendLimit = full = false;
                part = Part.bend;
                return true;
            }
        }
        const hit = pick(view,p);
        if (hit >= 0)
        {
            if (!shift) return begin(view,p,shift,control);
            toggleMember(hit);
            return false;
        }
        area = Marquee(view.document(p),view.document(p),chosen,shift && !protectedSelection());
        if (!area.additive) selected = -1;
        part = Part.marquee;
        return true;
    }

    bool begin(ref const View view, Point p, bool shift = false, bool forceNew = false, ubyte level = 100)
    {
        if (busy() || tool == Tool.pan) return false;
        full = false;
        if (tool == Tool.path) return place(view,p,shift);
        if (tool == Tool.eraser)
        {
            lastErase = view.document(p);
            if (!inPage(lastErase,layers.page)) return false;
            cuts.start(count);
            part = Part.eraser;
            eraseTo(lastErase);
            return true;
        }
        if (tool == Tool.pencil) return beginPencil(view,view.document(p),shift,level);
        origin = view.document(p);
        prior = selected;
        if (transforming())
        {
            const g = frame(view).hit(p);
            if (g == Grip.body) part = Part.body;
            else if (g != Grip.none)
            {
                dragBox.begin(g,origin,selectionBounds(),layers.page);
                part = Part.transformBox;
            }
        }
        else if (!multiple() && (!forceNew || (tool == Tool.edit && closedSelection())) && !protectedSelection())
            part = closedSelection() ? nodeGrip(view,p,shift,nodeIndex) : grip(view,p,shift);
        if (part == Part.none)
        {
            const hit = forceNew && tool != Tool.edit && tool != Tool.transformBox ? -1 : pick(view,p);
            if (hit < 0 || !selectedAt(hit)) selected = hit;
            if (selected >= 0) part = Part.body;
            else
            {
                if (tool == Tool.transformBox) tool = Tool.edit;
                if (tool == Tool.edit || !inPage(origin,layers.page)) return false;
                const index = newRow();
                if (index < 0) return false;
                selected = index;
                part = Part.draw;
                original = Stroke.init;
                auto s = &strokes[selected];
                s.id = nextId;
                oldPen = pen;
                s.style = pen;
                savedCorner = cornerPercent;
                savedSides = polygonSides;
                savedDepth = starDepth;
                if (snapGrid) origin = view.gridPoint(origin);
                s.span(origin,origin);
                if (shapeTool()) s.loop.box(origin,origin,tool == Tool.ellipse);
                else { pen.paint.outline = true; s.style.paint = pen.paint; }
                s.defaultName();
                return true;
            }
        }
        if (multiple() || part == Part.transformBox) snapshot();
        original = strokes[selected];
        if (snapGrid && movingOnAxis())
        {
            if (part == Part.body)
            {
                const b = selectionBounds();
                snapReference = Point(b.left,b.top);
            }
            else snapReference = part == Part.vertex ? original.loop.nodes[nodeIndex].anchor :
                                 part == Part.start ? original.a : original.b;
        }
        pen = original.style;
        return true;
    }

    void queuePen(ref const View view, Point p, ubyte level)
    {
        if (part == Part.pencil && pencil.append(onPage(view.document(p),layers.page),level,inputMillis)) pendingSamples = true;
    }

    bool movingOnAxis() const
    {
        return part == Part.body || part == Part.vertex || part == Part.start || part == Part.end;
    }

    // Rebuild the preview from the original drag when Shift changes even
    // if the mouse or pen stays still. No extra input samples or edits.
    bool shiftPreview(ref const View view, Point p, bool pressed)
    {
        if (part != Part.draw && part != Part.transformBox && !movingOnAxis()) return false;
        move(view,p,pressed);
        return true;
    }

    void move(ref const View view, Point p, bool square = false, bool linked = false, ubyte level = 100)
    {
        if (part == Part.none || part == Part.width || part == Part.opacity || part == Part.layerOpacity || part == Part.pressure) return;
        auto pos = view.document(p);
        if (snapGrid && part == Part.draw && !(tool == Tool.curve && square))
            pos = view.gridPoint(pos);
        if (part == Part.eraser)
        {
            if (pos != lastErase) eraseTo(pos);
            return;
        }
        if (part == Part.pencil)
        {
            if (pencil.append(onPage(pos,layers.page),level,inputMillis) || pendingSamples)
            {
                if (layers.count > 1) snapshot();
                pieces = pencil.fit(staged,count,pen,tolerance,nextId,pencilSeed,brush,
                                    symmetric ? &pencilGuide : null,curveInk);
                if (pieces > 0 && layers.place(staged[0..count+pieces],count,activeLayer) < 0) pieces = -1;
            }
            pendingSamples = false;
            return;
        }
        if (part == Part.place)
        {
            // Moving the anchor off the click must not make a corner smooth.
            const anchor = draft.nodes[draft.count-1].anchor;
            draft.tangent(anchor == origin ? pos : plus(anchor,minus(pos,origin)));
            return;
        }
        if (part == Part.transformBox)
        {
            dragBox.update(staged[0..count],strokes[0..count],chosen.parts,pos,square);
            return;
        }
        if (part == Part.marquee)
        {
            area.end = pos;
            const result = area.inside(strokes[0..count]);
            focusSelection(result);
            return;
        }
        auto d = minus(pos,origin);
        if (movingOnAxis() && (square || snapGrid))
        {
            // Pick the axis before rounding. Derive every preview from
            // the actual anchor or bounds, independent of the grip offset.
            const horizontal = d.x*d.x >= d.y*d.y;
            if (snapGrid && d != Point.init)
                d = minus(view.gridPoint(plus(snapReference,d)),snapReference);
            if (square)
            {
                if (horizontal) d.y = 0;
                else d.x = 0;
            }
        }
        if (part == Part.bend)
        {
            auto next = original;
            bendLimit = !bendEdge(next,bentEdge.index,bentEdge.t,d);
            if (!bendLimit) strokes[selected] = next;
            return;
        }
        if (part == Part.stopStrip) return;
        if (part == Part.stopCanvas)
        {
            const g = original.gradient;
            const axis = minus(g.end,g.start);
            const change = 100*dot(axis,d)/dot(axis,axis);
            const offset = clamp(g.at(stopIndex(),0).position+change,0,100);
            strokes[selected].gradient.moveStop(stopIndex(),cast(int)(offset+0.5));
            return;
        }
        if (part == Part.fillAxis && multiple())
        {
            // Moving back to the press point clears the preview instead of
            // committing the last long axis when the artist releases.
            if (length(d)*view.scale() < 3 || !setGradientAxis(strokes[0..count],chosen.parts,origin,pos))
                foreach (i; 0 .. count) if (selectedAt(i)) strokes[i].gradient = staged[i].gradient;
            return;
        }
        if (part == Part.fillStart || part == Part.fillEnd || part == Part.fillAxis)
        {
            auto g = original.gradient;
            if (part == Part.fillAxis)
            {
                if (length(d)*view.scale() < 3) { strokes[selected].gradient = g; return; }
                g.start = origin;
                g.end = pos;
            }
            else if (part == Part.fillStart) g.start = plus(g.start,d);
            else g.end = plus(g.end,d);
            if (g.valid()) strokes[selected].gradient = g;
            return;
        }
        if (multiple())
        {
            Mapping m;
            m.page = layers.page;
            m.offset = chosen.translation(staged[0..count],d,layers.page);
            chosen.parts.apply(staged[0..count],strokes[0..count],m);
            return;
        }
        if (closedSelection()) { moveShape(pos,d,square,linked); return; }
        auto s = &strokes[selected];
        final switch (part)
        {
            case Part.bend: case Part.pressure: case Part.eraser: case Part.pencil: break; // Handled before selection drags.
            case Part.draw:
                s.span(origin,square ? angleEndpoint(origin,pos,layers.page) : onPage(pos,layers.page));
                break;
            case Part.first: s.h1 = plus(original.h1,d); break;
            case Part.second: s.h2 = plus(original.h2,d); break;
            case Part.start:
                s.a = onPage(plus(original.a,d),layers.page);
                s.h1 = plus(original.h1,minus(s.a,original.a));
                break;
            case Part.end:
                s.b = onPage(plus(original.b,d),layers.page);
                s.h2 = plus(original.h2,minus(s.b,original.b));
                break;
            case Part.body:
                const a = original.a, b = original.b;
                d.x = clamp(d.x, -(a.x < b.x ? a.x : b.x), layers.page.width-(a.x > b.x ? a.x : b.x));
                d.y = clamp(d.y, -(a.y < b.y ? a.y : b.y), layers.page.height-(a.y > b.y ? a.y : b.y));
                s.a = plus(a,d);
                s.b = plus(b,d);
                s.h1 = plus(original.h1,d);
                s.h2 = plus(original.h2,d);
                break;
            case Part.stopStrip: case Part.stopCanvas:
            case Part.fillStart: case Part.fillEnd: case Part.fillAxis:
            case Part.width: case Part.none: case Part.vertex:
            case Part.incoming: case Part.outgoing: case Part.place: case Part.transformBox: case Part.marquee: case Part.opacity: case Part.layerOpacity: break;
        }
    }

    void cancel()
    {
        // Modal previews own their staged data and finish through their dialogs.
        if (part == Part.none) return;
        if (part == Part.eraser || part == Part.pencil || part == Part.layerOpacity) { part = Part.none; return; }
        if (part == Part.pressure) { brush = oldBrush; curveInk = oldInk; }
        if (part == Part.width && tool == Tool.eraser) diameter = oldDiameter;
        if (part == Part.marquee) { focusSelection(area.before); part = Part.none; return; }
        if (multiple())
        {
            foreach (i; 0 .. count) strokes[i] = staged[i];
            part = Part.none;
            return;
        }
        if (part == Part.place) { --draft.count; part = Part.none; return; }
        if (part == Part.width || part == Part.opacity || part == Part.draw) pen = oldPen;
        if (part == Part.stopStrip || part == Part.stopCanvas || part == Part.fillStart ||
            part == Part.fillEnd || part == Part.fillAxis) stopChoice = oldChoice;
        if (part == Part.draw)
        {
            cornerPercent = savedCorner;
            polygonSides = savedSides;
            starDepth = savedDepth;
            foreach (i; selected+1 .. count) strokes[i-1] = strokes[i];
            --count;
            selected = prior;
        }
        else if (selected >= 0) strokes[selected] = original;
        part = Part.none;
    }

    void finish()
    {
        if (part == Part.none) return;
        if (part == Part.layerOpacity)
        {
            part = Part.none;
            if (pendingLayerOpacity == shownLayerOpacity()) return;
            auto next = layers;
            if (next.setOpacity(staged[0..count],activeLayer,pendingLayerOpacity))
                commitAs(staged[0..count],chosen,&next);
            return;
        }
        if (part == Part.eraser)
        {
            part = Part.none;
            Selection empty;
            if (cuts.changed && cuts.error == EraseError.none &&
                commitAs(staged[0..cuts.count()],empty)) nextId = eraseSeed;
            return;
        }
        if (part == Part.pencil)
        {
            part = Part.none;
            Selection empty;
            if (pieces > 0 && commitAs(staged[0..count+pieces],empty)) nextId = pencilSeed;
            return;
        }
        if (part == Part.place || part == Part.marquee) { part = Part.none; return; }
        if (multiple())
        {
            if (history.group(staged[0..count],strokes[0..count],chosen,chosen)) pendingRedo = false;
            else strokes[0..count] = staged[0..count];
            part = Part.none;
            return;
        }
        if (part == Part.draw)
        {
            const s = &strokes[selected];
            if (length(minus(s.a,s.b)) < 0.01 || (s.closed() && (s.a.x == s.b.x || s.a.y == s.b.y)))
            {
                cancel();
                selected = -1;
                return;
            }
            ++nextId;
        }
        if (selected >= 0) record(selected,original,strokes[selected]);
        part = Part.none;
    }
}
