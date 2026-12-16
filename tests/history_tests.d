// SPDX-License-Identifier: 0BSD
module history_tests;

import studio.editor;
import studio.curves;
import studio.transform;
import studio.history : History;
import studio.view;
import core.sys.windows.winbase : ExitProcess;

private __gshared Editor e;
private __gshared Stroke[maxCurves] source, candidate;

private Stroke item(int i, int generation)
{
    Stroke s;
    s.id = i+1;
    s.defaultName();
    s.span(Point(i,50),Point(i+50,70));
    s.style.paint.stroke = (generation*1397 + i) & 0xffffff;
    return s;
}

private void fill(ref Stroke[maxCurves] list, int generation)
{
    foreach (i; 0 .. maxCurves) list[i] = item(i,generation);
}

private bool matches(int generation, int n = maxCurves)
{
    if (e.count != n) return false;
    foreach (i; 0 .. n) if (e.strokes[i] != item(i,generation)) return false;
    return true;
}

private int wholeDrawing()
{
    fill(source,0);
    e.load(source[]);
    e.selectId(12);
    foreach (k; 1 .. 13)
    {
        fill(candidate,k);
        e.accept(candidate[]);
        if (!matches(k) || e.dirty() || !e.canUndo() || e.canRedo() || e.selected != 11) return 1;
    }
    const last = e.revision();
    const retained = e.capacity().undo;
    if (retained < 4 || retained >= 12 || e.capacity().historyBytes > History.byteBudget) return 59;
    foreach (k; 1 .. retained+1)
    {
        e.undo();
        if (!matches(12-k) || !e.dirty() || !e.protectRedo() || e.selected != 11) return 2;
    }
    if (e.canUndo()) return 3;
    while (e.canRedo()) e.redo();
    if (e.dirty() || !matches(12) || last != e.revision() || e.protectRedo()) return 4;
    e.undo();
    fill(candidate,13);
    if (!e.commitMany(candidate[]) || !matches(13) || e.canRedo() || !e.dirty() || e.revision() <= last) return 5;
    e.undo();
    if (!matches(11) || !e.protectRedo()) return 6;
    e.markSaved();
    if (e.protectRedo() || e.dirty()) return 7;
    e.redo();
    if (!matches(13) || !e.dirty()) return 8;
    e.accept(null);
    if (e.count || e.selected != -1 || e.dirty()) return 9;
    e.undo();
    if (!matches(13) || e.selected != 11) return 10;
    e.redo();
    e.accept(source[]);
    if (!matches(0)) return 11;
    e.undo();
    if (e.count != 0) return 12;
    e.undo();
    if (!matches(13)) return 13;
    return 0;
}

private int sparse()
{
    e.load(source[]);
    e.selectId(3);
    foreach (k; 1 .. 4098)
    {
        foreach (i; 0 .. maxCurves) candidate[i] = e.strokes[i];
        foreach (i; [0,2,maxCurves-1]) candidate[i] = item(i,k);
        e.accept(candidate[]);
        if (!matchesSparse(k)) return 14;
    }
    foreach (k; 1 .. History.limit+1)
    {
        e.undo();
        if (!matchesSparse(4097-k) || !e.dirty() || e.selected != 2) return 15;
    }
    if (e.canUndo()) return 16;
    foreach (k; 1 .. History.limit+1)
    {
        e.redo();
        if (!matchesSparse(4097-History.limit+k)) return 17;
    }
    if (e.dirty() || e.canRedo()) return 18;
    return 0;
}

private bool matchesSparse(int generation)
{
    if (e.count != maxCurves) return false;
    foreach (i; 0 .. maxCurves)
        if (e.strokes[i] != item(i,i == 0 || i == 2 || i == maxCurves-1 ? generation : 0)) return false;
    return true;
}

private int mixed()
{
    e.load(source[0..9]);
    e.selectId(3);
    e.nudge(Point(3,10));
    const moved = e.strokes[2];
    e.markSaved();
    fill(candidate,41);
    moveTo(candidate[0..17],2,10);
    e.accept(candidate[0..17]);
    if (e.count != 17 || e.selected != 10 || e.dirty()) return 19;
    e.undo();
    if (e.count != 9 || e.strokes[2] != moved || e.selected != 2 || !e.dirty()) return 20;
    e.undo();
    if (!matches(0,9)) return 21;
    e.redo();
    e.redo();
    if (!e.duplicate() || e.count != 18 || e.selected != 11) return 22;
    const id = e.strokes[11].id;
    if (id <= 17 || !e.arrange(0)) return 23;
    e.erase();
    if (e.count != 17) return 24;
    e.undo();
    if (e.strokes[0].id != id) return 25;
    e.undo();
    e.undo();
    if (e.count != 17 || e.dirty()) return 26;
    e.undo();
    if (e.count != 9 || e.strokes[2] != moved) return 27;
    foreach (i; 0 .. 4) e.redo();
    if (e.count != 17 || e.find(id) != -1 || e.canRedo()) return 28;
    foreach (i; 0 .. 17) if (e.strokes[i] != candidate[i]) return 29;
    return 0;
}

private int partial()
{
    // Variable lengths and non-aligned wraps exercise the shared budget.
    foreach (k; 0 .. 240)
    {
        const n = (k*73+19)%(maxCurves+1);
        fill(candidate,k);
        e.accept(candidate[0..n]);
        if (!matches(k,n)) return 30;
        if (!k) continue;
        e.undo();
        if (!matches(k-1,((k-1)*73+19)%(maxCurves+1))) return 31;
        e.redo();
        if (!matches(k,n)) return 32;
    }
    int k = 239;
    while (e.canUndo())
    {
        e.undo();
        --k;
        if (!matches(k,(k*73+19)%(maxCurves+1))) return 33;
    }
    if (239-k < 4 || e.capacity().historyBytes > History.byteBudget) return 34;
    while (e.canRedo())
    {
        e.redo();
        ++k;
        if (!matches(k,(k*73+19)%(maxCurves+1))) return 35;
    }
    if (k != 239 || e.dirty()) return 36;
    return 0;
}

private int combined()
{
    Members group;
    if (!group.add(0) || group.add(0) || group.add(-1) || group.add(maxCurves) || !group.add(5)) return 37;
    source[0].span(Point(50,150),Point(250,150));
    source[5].loop.box(Point(450,100),Point(550,200),true);
    foreach (i; 0 .. 6) candidate[i] = source[i];
    const b = group.bounds(source[0..6]);
    if (b.center() != Point(300,150) || b.width() != 500 || b.height() != 100) return 38;
    Mapping m;
    m.pivot = b.center();
    m.sx = -1;
    m.offset = Point(10,30);
    if (!group.apply(source[0..6],candidate[0..6],m) ||
        candidate[0].a != Point(560,180) || candidate[5].loop.nodes[0].anchor != Point(110,130)) return 39;
    foreach (i; 1 .. 5) if (source[i] != candidate[i]) return 40;
    const first = candidate[0];
    m.sx = 1;
    m.offset = Point(-200,0);
    if (group.apply(candidate[0..6],candidate[0..6],m) || candidate[0] != first) return 41;
    m.offset = Point(1,1);
    candidate[5].locked = true;
    if (group.apply(candidate[0..6],candidate[0..6],m) || candidate[0] != first) return 42;
    if (group.apply(candidate[0..5],candidate[0..5],m) || !group.remove(5) || group.remove(5)) return 43;
    if (!group.apply(candidate[0..6],candidate[0..6],m) || candidate[0].a != Point(561,181)) return 44;
    return 0;
}

private int objectIds()
{
    ObjectIndex index;
    foreach (i; 0 .. maxCurves)
    {
        const id = uint.max-1-i*65536;
        if (!index.add(id,i) || index.add(id,i)) return 45;
    }
    foreach (i; 0 .. maxCurves)
        if (index.find(uint.max-1-i*65536) != i) return 46;
    if (index.find(1) != -1 || index.add(1,maxCurves) || index.add(1,-1)) return 47;
    index.build(null);
    if (index.find(uint.max-1) != -1 || !index.add(1,0) || index.find(1) != 0) return 48;
    return 0;
}

// Zero-slot changes still consume steps. Branch in a wrapped ring and
// reuse a layer edit's descriptor for a path-only change.
private int wrapLayers()
{
    import studio.layers : LayerOp;
    fill(source,0);
    e.load(source[0..2]);
    if (!e.selectId(1)) return 49;
    foreach (i; 0 .. History.limit+7)
        if (!e.changeLayer(LayerOp.rename,1,i%2 ? "Odd"w : "Even"w)) return 50;
    const latest = e.revision();
    if (e.capacity().undo != History.limit || e.layers.rows[0].label() != "Even"w) return 51;
    e.undo();
    if (e.layers.rows[0].label() != "Odd"w) return 52;
    e.undo();
    if (e.capacity().undo != History.limit-2 || e.capacity().redo != 2) return 53;
    const stack = e.layers;
    candidate[0..2] = source[0..2];
    candidate[0].style.paint.stroke ^= 1;
    candidate[1].style.paint.stroke ^= 2;
    if (!e.commitMany(candidate[0..2]) || e.revision() <= latest || e.canRedo()) return 54;
    e.undo();
    if (e.layers != stack || e.scene() != source[0..2] || e.capacity().redo != 1) return 55;
    e.redo();
    if (e.layers != stack || e.scene() != candidate[0..2] || e.canRedo()) return 56;
    foreach (i; 0 .. History.limit-1) e.undo();
    if (e.canUndo() || e.layers.rows[0].label() != "Even"w || e.scene() != source[0..2]) return 57;
    e.load(source[0..2]);
    if (e.capacity().undo || e.capacity().redo || e.revision()) return 58;
    return 0;
}

// Keep a Redo branch while denying a group allocation or a file commit.
// Neither failure may retire even the oldest still-reversible change.
version (HistoryFaultTests)
private int allocationChecks()
{
    import studio.layers : LayerOp, LayerStack, maxLayers;
    import studio.contour : maxNodes;
    fill(source,0);
    e.load(source[0..8]);
    if (History.allocations || e.capacity().historyBytes != History.sizeof || !e.selectAll()) return 60;
    if (!e.nudge(Point(3,0)) || !e.changeLayer(LayerOp.rename,1,"New"w)) return 61;
    e.undo();
    const before = e.capacity();
    const rev = e.revision();
    const previousLayers = e.layers;
    candidate[0..8] = e.scene()[];
    if (!e.canRedo() || History.allocations != 2 || !e.protectRedo()) return 62;
    bool unchanged()
    {
        return e.scene() == candidate[0..8] && e.selectionCount() == 8 &&
               e.layers == previousLayers && e.capacity() == before &&
               e.revision() == rev && e.protectRedo() && History.allocations == 2;
    }
    History.failNext = true;
    if (e.nudge(Point(2,0)) || !e.takeHistoryWarning() || !unchanged()) return 63;
    bool called;
    bool reject()
    {
        called = true;
        return false;
    }
    History.failNext = true;
    if (e.accept(source[0..8],true,null,&reject) || called || !unchanged() || !e.takeHistoryWarning())
        return 64;
    if (e.accept(source[0..8],true,null,&reject) || !called || !unchanged()) return 65;
    // Dragging a selection paints a temporary geometry before button-up.
    View v;
    v.resize(1600,1000,0,1);
    v.actualSize();
    const hit = v.screen(e.strokes[4].at(0.5));
    if (!e.begin(v,hit) || !e.multiple()) return 66;
    e.move(v,plus(hit,Point(10,4)));
    if (e.scene() == candidate[0..8]) return 67;
    History.failNext = true;
    e.finish();
    if (e.busy() || !unchanged() || !e.takeHistoryWarning()) return 68;
    e.redo();
    if (e.layers.rows[0].label() != "New"w) return 69;
    e.undo();
    if (!e.selectId(1) || !e.nudge(Point(2,0)) || e.canRedo() || History.allocations != 1 ||
        e.capacity().historyBytes >= before.historyBytes) return 70;

    // A compact record must have room for the larger side, in either
    // direction. Recover construction data beyond the active contour too.
    e.load(source[0..8]);
    if (History.allocations) return 71;
    candidate[0..8] = source[0..8];
    foreach (ref s; candidate[0..8])
        foreach (j; 0 .. maxNodes) if (!s.loop.add(Point(10+j,90+j))) return 72;
    candidate[1].loop.count = 4;
    LayerStack stack;
    stack.count = maxLayers;
    foreach (i; 0 .. maxLayers)
    {
        stack.rows[i].id = i+1;
        stack.rows[i].name[0] = cast(wchar)('A'+i/10);
        stack.rows[i].name[6] = cast(wchar)('0'+i%10);
    }
    if (!stack.valid() || !e.accept(candidate[0..8],true,&stack) ||
        e.scene() != candidate[0..8] || e.layers != stack) return 73;
    const original = LayerStack.init;
    if (!e.accept(source[0..8],true,&original)) return 74;
    const peak = e.capacity().historyBytes;
    // No allocation on Undo/Redo, even across growth and shrinkage.
    History.failNext = true;
    foreach (i; 0 .. 10)
    {
        e.undo();
        if (e.scene() != candidate[0..8] || e.layers != stack) return 75;
        e.undo();
        if (e.scene() != source[0..8] || e.layers != original) return 76;
        e.redo();
        if (e.scene() != candidate[0..8] || e.layers != stack) return 77;
        e.redo();
        if (e.scene() != source[0..8] || e.layers != original || e.capacity().historyBytes != peak) return 78;
    }
    if (!History.failNext) return 79;
    History.failNext = false;
    e.load(null);
    return History.allocations || e.capacity().historyBytes != History.sizeof ? 80 : 0;
}

extern(C) void historyTestEntry()
{
    auto code = wholeDrawing();
    if (!code) code = sparse();
    if (!code) code = mixed();
    if (!code) code = partial();
    if (!code) code = combined();
    if (!code) code = objectIds();
    if (!code) code = wrapLayers();
    version (HistoryFaultTests) if (!code) code = allocationChecks();
    ExitProcess(code);
}
