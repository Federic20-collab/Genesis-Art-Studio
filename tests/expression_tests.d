// SPDX-License-Identifier: 0BSD
module studio.platform.expression_tests;

import core.sys.windows.windef;
import core.sys.windows.winuser;
import core.sys.windows.winbase : GetModuleHandleW, ExitProcess;
import studio.editor : Editor;
import studio.layers : maxLayers;
import studio.platform.dialogs : ExpressionDialog, Projects;
import studio.platform.swatchfile : VariantPreset;

// Exercise the real controls and result dispatch without opening an artist's window.
private __gshared Projects project;
private __gshared Editor model;
private int dialogControls()
{
    import studio.layers : Layer, layerName, LayerStack;
    LayerStack stack;
    stack.count = 16;
    foreach (i; 0 .. stack.count)
    {
        wchar[2] name = ['A',cast(wchar)('a'+i)];
        wchar[2] folder = ['G',cast(wchar)('a'+i/2)];
        stack.rows[i] = Layer(cast(uint)i+1,layerName(name[]));
        stack.rows[i].folder = layerName(folder[]);
    }
    if (!stack.valid()) return 1;
    model.load(null,stack);
    alias D = ExpressionDialog;
    D draft;
    draft.collect(model);
    if (draft.count != 8) return 2;
    draft.allowCompare = true;
    auto layout = D.build(draft.count,true);
    if (layout.used >= layout.words.length) return 12;
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&draft);
    if (!window) return 3;
    scope(exit) DestroyWindow(window);
    auto button = GetDlgItem(window,IDOK);
    auto compare = GetDlgItem(window,D.compare);
    if (!button || !compare || IsWindowVisible(window) ||
        IsWindowEnabled(button) || IsWindowEnabled(compare)) return 4;
    foreach (i; 0 .. 8)
    {
        if (SendDlgItemMessageW(window,D.first+i,CB_GETCOUNT,0,0) != 3 ||
            SendDlgItemMessageW(window,D.first+i,CB_GETCURSEL,0,0) != 0 ||
            draft.ids[draft.rows[i].start] != 16-2*i || draft.ids[draft.rows[i].start+1] != 15-2*i) return 5;
    }
    SendDlgItemMessageW(window,D.first,CB_SETCURSEL,1,0);
    SendMessageW(window,WM_COMMAND,D.first | (CBN_SELCHANGE << 16),0);
    if (!IsWindowEnabled(button) || !IsWindowEnabled(compare) ||
        draft.selected != 1 || draft.choices[0] != 16 || model.dirty()) return 6;
    VariantPreset proposal;
    const rev = model.revision();
    if (draft.finish(D.compare,model,proposal).length || proposal.count != 1 || proposal.ids[0] != 16 ||
        model.canUndo() || model.dirty() || model.revision() != rev) return 13;
    auto right = project.proposedExpression(model,proposal.choices());
    if (!right || right.layers.rows[15].hidden || !right.layers.rows[14].hidden ||
        model.layers != stack || model.revision() != rev) return 14;
    foreach (i; 0 .. 14) if (right.layers.rows[i] != stack.rows[i]) return 15;
    if (draft.finish(IDCANCEL,model,proposal).length || proposal.count || model.dirty()) return 16;
    draft.allowCompare = false;
    SendMessageW(window,WM_COMMAND,D.first | (CBN_SELCHANGE << 16),0);
    if (IsWindowEnabled(compare) || !IsWindowEnabled(button) ||
        draft.finish(D.compare,model,proposal).length || proposal.count || model.revision() != rev) return 17;
    draft.allowCompare = true;
    SendDlgItemMessageW(window,D.first,CB_SETCURSEL,0,0);
    SendMessageW(window,WM_COMMAND,D.first | (CBN_SELCHANGE << 16),0);
    if (IsWindowEnabled(button) || IsWindowEnabled(compare) || draft.selected) return 7;
    foreach (i; 0 .. 8) SendDlgItemMessageW(window,D.first+i,CB_SETCURSEL,1+i%2,0);
    SendMessageW(window,WM_COMMAND,D.first | (CBN_SELCHANGE << 16),0);
    if (draft.selected != 8 || !IsWindowEnabled(compare) || model.dirty() ||
        draft.finish(D.compare,model,proposal).length || proposal.count != 8 || model.canUndo() ||
        proposal.choices() != draft.choices[0..draft.selected] || !draft.finish(IDOK,model,proposal).length ||
        proposal.count || !model.dirty()) return 8;
    foreach (i; 0 .. 8)
        if (model.layers.rows[15-2*i].hidden != !!(i%2) || model.layers.rows[14-2*i].hidden == !!(i%2)) return 9;
    if (!project.proposedExpression(model,draft.choices[0..draft.selected])) return 18;
    model.undo();
    if (model.layers != stack || model.dirty() || model.canUndo()) return 10;
    stack.rows[1].locked = true;
    model.load(null,stack);
    draft.collect(model);
    if (draft.count != 7 || draft.ids[draft.rows[6].start+1]!=3) return 11;
    return 0;
}
private int pagedControls()
{
    import studio.layers : Layer, layerName, LayerStack;
    alias D = ExpressionDialog;
    LayerStack stack;
    stack.count = maxLayers;
    foreach (i; 0 .. stack.count)
    {
        wchar[2] name = ['A',cast(wchar)(0x410+i)];
        wchar[2] folder = ['G',cast(wchar)(0x410+i/2)];
        stack.rows[i] = Layer(cast(uint)i+1,layerName(name[]));
        stack.rows[i].folder = layerName(folder[]);
    }
    if (!stack.valid()) return 211;
    model.load(null,stack);
    D draft;
    draft.collect(model);
    draft.allowCompare = true;
    if (draft.count != maxLayers/2) return 212;
    auto layout = D.build(draft.count,true);
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&draft);
    if (!window) return 213;
    scope(exit) DestroyWindow(window);
    foreach (page; 0 .. maxLayers/16)
    {
        if (draft.offset != 8*page || !!IsWindowEnabled(GetDlgItem(window,D.next)) != (page+1 < maxLayers/16) ||
            !!IsWindowEnabled(GetDlgItem(window,D.previous)) != (page > 0)) return 214;
        foreach (i; 0 .. 8) SendDlgItemMessageW(window,D.first+i,CB_SETCURSEL,1+page%2,0);
        SendMessageW(window,WM_COMMAND,D.first | (CBN_SELCHANGE << 16),0);
        if (draft.selected != 8*(page+1)) return 215;
        if (page+1 < maxLayers/16) SendMessageW(window,WM_COMMAND,D.next,0);
    }
    SendMessageW(window,WM_COMMAND,D.previous,0);
    if (SendDlgItemMessageW(window,D.first,CB_GETCURSEL,0,0) != 1) return 216;
    VariantPreset proposal;
    if (draft.finish(D.compare,model,proposal).length || proposal.count != maxLayers/2 || model.dirty() ||
        !draft.finish(IDOK,model,proposal).length || !model.dirty()) return 217;
    foreach (i; 0 .. maxLayers/2)
        if (model.layers.rows[maxLayers-1-2*i].hidden != !!((i/8)%2)) return 218;
    model.undo();
    return model.layers == stack && !model.dirty() ? 0 : 219;
}

private int exportCheck()
{
    import studio.document : Document, loadProject;
    import studio.layers : Placement;
    import studio.platform.files : Block, unchanged, readProject;
    import studio.platform.png : PngMode, writePngAtSize;
    import studio.preview : PngResult;
    import studio.view : ResizeAnchor;
    import core.sys.windows.winbase : GetFileAttributesW;

    enum art = "../../art/eye-001/Lagoon-Variants.genart"w;
    enum right = "compared.png"w, applied = "applied.png"w;
    if (GetFileAttributesW(right.ptr) != uint.max || GetFileAttributesW(applied.ptr) != uint.max) return 20;
    static __gshared Document original;
    Block bytes;
    scope(exit) bytes.free();
    if (!loadProject(art.ptr,original,&bytes)) return 21;
    const uint[2] ids = [3,6];
    const page = original.layers.page;
    foreach (mode; [PngMode.transparent, PngMode.white, PngMode.trimmed])
    {
        model.load(original.content(),original.layers);
        if (!model.selectId(1)) return 22;
        const rev = model.revision(), selected = model.selected;
        auto shown = project.proposedExpression(model,ids[]);
        PngResult size, expected;
        if (!shown || !project.writeComparedPng(right.ptr,shown,mode,size) ||
            model.layers != original.layers || model.scene() != original.content() || model.dirty() ||
            model.revision() != rev || model.selected != selected || model.canUndo()) return 23;
        Block snapshot;
        scope(exit) snapshot.free();
        if (!readProject(right.ptr,snapshot) || !snapshot.bytes.length ||
            project.writeComparedPng(right.ptr,null,mode,expected) ||
            project.writeComparedPng(right.ptr,&original,mode,expected) ||
            project.writeComparedPng(right.ptr,shown,cast(PngMode)0,expected) ||
            !unchanged(right.ptr,snapshot)) return 24;
        if (model.setVariants(ids[]) != Placement.ready ||
            !writePngAtSize(applied.ptr,model.scene(),page,page,ResizeAnchor.center,mode,&expected) ||
            size != expected || !unchanged(applied.ptr,snapshot)) return 25;
        if (mode == PngMode.trimmed ? size.width >= page.width && size.height >= page.height :
            size.width != page.width || size.height != page.height) return 26;
        model.undo();
        if (model.dirty() || model.canUndo() || !unchanged(art.ptr,bytes)) return 27;
    }

    Block prior;
    scope(exit) prior.free();
    if (!readProject(right.ptr,prior)) return 28;
    // Leave the snapshot empty and change the working page after capturing it.
    auto stack = original.layers;
    stack.page.width = 317;
    stack.page.height = 193;
    model.load(null,stack);
    auto empty = project.proposedExpression(model,ids[]);
    model.load(original.content(),original.layers);
    PngResult result;
    if (!empty || project.writeComparedPng(right.ptr,empty,PngMode.trimmed,result) ||
        !result.empty || !unchanged(right.ptr,prior) ||
        !project.writeComparedPng(right.ptr,empty,PngMode.white,result) ||
        result != PngResult(317,193) || model.layers != original.layers || model.dirty()) return 29;
    return 0;
}

private int partsDialog()
{
    import studio.platform.dialogs : PartsDialog;
    import studio.curves : Component, Attachment, PartAction, Stroke, Mask, Blend, Finish, Lighting;
    import studio.layers : Layer, LayerStack, layerName;
    import studio.selection : illuminate;
    import studio.view : Point, Page;
    alias D = PartsDialog;
    D.Draft draft;
    auto layout = D.build();
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&draft);
    if (!window) return 210;
    scope(exit) DestroyWindow(window);
    auto apply=GetDlgItem(window,IDOK);
    if (IsWindowVisible(window) || !IsWindowEnabled(apply) || draft.spec.kind!=Attachment.sleeve) return 211;
    SetDlgItemInt(window,D.field,321,false);
    if (IsWindowEnabled(apply)) return 212;
    SetDlgItemInt(window,D.field,66,false);
    CheckRadioButton(window,D.preset,D.preset+6,D.preset+6);
    SendMessageW(window,WM_COMMAND,D.preset+6,0);
    SetDlgItemTextW(window,D.field+4,"-120"w.ptr);
    if (!IsWindowEnabled(apply) || draft.spec.kind!=Attachment.instance || draft.spec.dx!=-120) return 213;
    Stroke root;
    root.id=1;
    root.defaultName();
    root.span(Point(300,300),Point(540,300));
    root.style.paint.stroke=0x284974;
    foreach (kind; 1 .. 8)
    {
        model.load((&root)[0..1]);
        Component spec;
        spec.kind=cast(Attachment)kind;
        spec.gravity=100;
        spec.density=4;
        spec.spacing=15;
        if (!model.selectId(1) || !model.components(PartAction.create,spec)) return 214;
        int[8] expected=[0,2,13,4,2,5,1,1];
        const n = expected[kind];
        if (model.count!=n+1 || model.selectionCount()!=n) return 215;
        foreach (i; 1 .. n+1)
        {
            const c=model.strokes[i].component;
            if (c.source!=1 || c.pieces!=n || c.index!=i-1 || !c.valid()) return 216;
        }
        if (kind==Attachment.pendant && model.strokes[1].b!=Point(540,364)) return 217;
        const old = model.strokes[1];
        model.undo();
        if (model.count!=1 || model.dirty() || model.strokes[0]!=root) return 218;
        model.redo();
        if (model.strokes[1]!=old || !model.selectId(1) || !model.nudge(Point(0,40)) ||
            !model.selectId(old.id) || !model.components(PartAction.refresh) || model.strokes[1]==old) return 219;
        model.undo();
        if (model.strokes[1]!=old) return 220;
    }
    // Changing reach deepens the compressed fold and alters the cuff.
    model.load((&root)[0..1]);
    if (!model.selectId(1) || !model.components(PartAction.create,Component(Attachment.folds))) return 221;
    const narrow=model.strokes[1].style.width;
    model.strokes[0].span(Point(300,300),Point(420,300));
    if (!model.components(PartAction.refresh) || model.strokes[1].style.width<=narrow) return 222;
    model.load((&root)[0..1]);
    if (!model.selectId(1) || !model.components(PartAction.create,Component(Attachment.instance)) ||
        !model.components(PartAction.local)) return 223;
    model.strokes[1].style.paint.stroke=0xa3932b;
    model.strokes[0].span(Point(200,340),Point(390,360));
    if (!model.components(PartAction.refresh) || model.strokes[1].a!=Point(280,340) ||
        model.strokes[1].style.paint.stroke!=0xa3932b || !model.components(PartAction.inherit) ||
        model.strokes[1].style.paint.stroke!=root.style.paint.stroke) return 224;
    if (!model.components(PartAction.detach) || model.strokes[1].component.source ||
        model.components(PartAction.refresh)) return 225;

    LayerStack stack;
    stack.count=3;
    stack.rows[1]=Layer(2,layerName("Mask"w));
    stack.rows[1].mask=Mask.reveal;
    stack.rows[2]=Layer(3,layerName("Detail"w));
    stack.rows[2].clipped=true;
    stack.rows[2].opacity=72;
    stack.rows[2].blend=Blend.multiply;
    stack.rows[0].folder=stack.rows[2].folder=layerName("Parts"w);
    static __gshared Stroke[3] source;
    foreach (i, ref s; source)
    {
        s.id=cast(uint)i+1;
        s.defaultName();
        s.loop.box(Point(20,20),Point(240,190),false);
        s.style.paint.solid=true;
        stack.bind(cast(int)i,s);
    }
    auto light=Lighting(Finish.cel,0x356780);
    light.link=2;
    if (!illuminate(source[0],light) || !illuminate(source[2],light)) return 226;
    source[2].component=Component(Attachment.instance,1);
    model.load(source[],stack);
    if (!model.insertStack(source[],stack) || model.count!=6 || model.layers.count!=6 ||
        model.scene()[0..3]!=source[] || model.layers.rows[3].folder==stack.rows[0].folder ||
        model.strokes[4].maskFor!=model.strokes[3].layer || model.strokes[5].clipBase!=model.strokes[3].layer ||
        model.strokes[5].layerBlend!=Blend.multiply || model.strokes[5].layerOpacity!=72 ||
        model.strokes[5].lighting.link==2 || model.strokes[5].lighting.link!=model.strokes[3].lighting.link ||
        model.strokes[5].component.source!=model.strokes[3].id) return 227;
    model.undo();
    if (model.count!=3 || model.layers!=stack || model.dirty() || model.canUndo()) return 228;
    auto wrong=stack;
    wrong.page=Page(2000,1100);
    if (model.insertStack(source[],wrong) || model.count!=3 || !model.canRedo()) return 229;
    model.redo();
    if (model.count!=6 || model.strokes[5].component.source!=model.strokes[3].id) return 230;
    return 0;
}

private int lightDialog()
{
    import studio.platform.dialogs : LightingDialog;
    import studio.curves : Stroke, Finish, Lighting, FillKind;
    import studio.view : Point;
    import studio.selection : illuminate, LightChange, LightOp;
    alias D = LightingDialog;
    static __gshared Stroke[3] patches;
    foreach (i, ref s; patches)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.loop.box(Point(20+200*i,20),Point(190+200*i,190),i!=0);
        s.style.paint.fill = i ? 0x325768 : 0x996c44;
        s.style.paint.solid = true;
        s.locked = i==2;
    }
    foreach (material; 1 .. 8) foreach (angle; [0,45,90,178,270,359])
    foreach (feather; [1,16]) foreach (split; [36,68])
    {
        auto setup = Lighting(cast(Finish)material,0x765832,angle,split,feather);
        setup.texture = 100;
        auto sample = patches[1];
        if (!illuminate(sample,setup) || !sample.gradient.valid() || sample.loop!=patches[1].loop) return 101;
        const g = sample.gradient;
        if (material == Finish.contact)
        {
            if (g.kind!=FillKind.radial || g.endOpacity || g.startOpacity!=setup.shadow) return 102;
        }
        else
        {
            if (g.count()!=8 || g.middle[4].position-g.middle[3].position!=feather ||
               g.middle[3].position!=split || (angle==90 && g.start.x!=g.end.x)) return 103;
            auto retry = patches[1];
            if (!illuminate(retry,setup) || sample!=retry) return 104;
            ++setup.seed;
            if (!illuminate(retry,setup) || retry.gradient==g) return 105;
        }
    }
    model.load(patches[]);
    if (!model.selectAll() || model.selectionCount()!=2 || !model.beginPaintPreview()) return 106;
    auto draft = D.Draft(null,&model,Lighting.init);
    auto layout = D.build();
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&draft);
    if (!window) return 107;
    scope(exit) DestroyWindow(window);
    auto apply = GetDlgItem(window,IDOK);
    if (IsWindowVisible(window) || !IsWindowEnabled(apply) || model.scene()[0].lighting.material!=Finish.cel) return 108;
    SetDlgItemInt(window,D.field,360,false);
    if (IsWindowEnabled(apply) || model.scene()!=patches[]) return 109;
    SetDlgItemInt(window,D.field,90,false);
    SetDlgItemInt(window,D.field+9,4,false);
    CheckRadioButton(window,D.preset,D.preset+6,D.preset+2);
    SendMessageW(window,WM_COMMAND,D.preset+2,0);
    if (!IsWindowEnabled(apply) || model.scene()[0].lighting.material!=Finish.hair ||
        model.scene()[0].lighting.base!=0x996c44 || model.scene()[1].lighting.base!=0x325768 ||
        model.scene()[2]!=patches[2] || !model.finishPaintPreview(true)) return 110;
    model.undo();
    if (model.scene()!=patches[] || model.canUndo() || model.dirty()) return 111;
    model.redo();
    if (model.strokes[0].lighting.link!=4 || model.strokes[1].lighting.link!=4) return 112;
    auto change = LightChange(model.strokes[0].lighting,LightOp.linked,true);
    change.recipe.base=0x456789;
    if (!model.selectId(1) || !model.beginPaintPreview() || model.previewLight(change) ||
        model.finishPaintPreview(true)) return 113;
    if (!model.selectAll() || !model.beginPaintPreview() || !model.previewLight(change) ||
        model.scene()[0].lighting.base!=change.recipe.base || model.scene()[1].lighting.base!=change.recipe.base ||
        model.finishPaintPreview(false) || model.strokes[0].lighting.base!=0x996c44) return 114;
    return 0;
}

private int hueDialog()
{
    import studio.platform.dialogs : ToneDialog, Command;
    import studio.curves : Stroke;
    import studio.view : Point;
    alias D = ToneDialog;
    static __gshared Stroke[1] line;
    line[0].id = 1;
    line[0].defaultName();
    line[0].span(Point(80,40),Point(180,120));
    line[0].style.paint.stroke = 0xff0000;
    model.load(line[]);
    if (!model.selectAll()) return 30;
    auto draft = D.Draft(null,&model,model.availableTone(),Command.hue);
    if (!model.beginPaintPreview()) return 31;
    auto layout = D.build(Command.hue);
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&draft);
    if (!window) return 32;
    scope(exit) DestroyWindow(window);
    auto apply = GetDlgItem(window,IDOK);
    if (IsWindowVisible(window) || !IsWindowEnabled(apply) || IsWindowEnabled(GetDlgItem(window,D.fills)) ||
        model.scene()[0].style.paint.stroke != 0xff8000) return 33;
    SetDlgItemInt(window,D.amount,181,false);
    if (IsWindowEnabled(apply) || model.scene() != line[]) return 34;
    SetDlgItemInt(window,D.amount,120,false);
    if (!IsWindowEnabled(apply) || model.scene()[0].style.paint.stroke != 0x00ff00) return 35;
    CheckRadioButton(window,D.lighter,D.darker,D.darker);
    SendMessageW(window,WM_COMMAND,D.darker,0);
    if (model.scene()[0].style.paint.stroke != 0x0000ff ||
        model.finishPaintPreview(false) || model.scene() != line[] || model.canUndo() || model.dirty()) return 36;
    line[0].style.paint.stroke = 0x204060;
    model.load(line[]);
    if (!model.selectAll()) return 37;
    auto color = D.Draft(null,&model,model.availableTone(),Command.saturation);
    if (!model.beginPaintPreview()) return 38;
    auto strength = D.build(Command.saturation);
    auto sat = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)strength.words.ptr,
                                           null,&D.respond,cast(LPARAM)&color);
    if (!sat) return 39;
    scope(exit) DestroyWindow(sat);
    SetDlgItemInt(sat,D.amount,101,false);
    if (IsWindowVisible(sat) || IsWindowEnabled(GetDlgItem(sat,IDOK)) || model.scene() != line[]) return 40;
    SetDlgItemInt(sat,D.amount,100,false);
    if (!IsWindowEnabled(GetDlgItem(sat,IDOK)) || model.scene()[0].style.paint.stroke != 0x004080) return 41;
    CheckRadioButton(sat,D.lighter,D.darker,D.darker);
    SendMessageW(sat,WM_COMMAND,D.darker,0);
    if (model.scene()[0].style.paint.stroke != 0x404040 || !model.finishPaintPreview(true)) return 42;
    model.undo();
    if (model.scene() != line[] || model.canUndo() || model.dirty()) return 43;
    return 0;
}

private int selectionFileCheck()
{
    import studio.curves : Stroke, Gradient, FillKind;
    import studio.document : Document, loadProject;
    import studio.platform.files : Block, readProject, unchanged;
    import studio.view : Point, Page;
    import studio.layers : LayerStack;
    static __gshared Stroke[3] src;
    foreach (i, ref s; src)
    {
        s.id = cast(uint)(i+11);
        s.defaultName();
        s.loop.box(Point(i*120+20,20),Point(i*120+100,150),false);
    }
    src[0].gradient = Gradient(FillKind.linear,0xaabbcc,Point(25,40),Point(80,60));
    src[1].hidden = true;
    LayerStack stack;
    stack.page = Page(480,240);
    model.load(src[],stack);
    if (!model.selectAll() || model.selectionCount() != 2 || !model.nudge(Point(5,0))) return 200;
    const rev = model.revision(), selected = model.selected;
    enum file = "selection.genart"w;
    static __gshared Document saved;
    Block bytes;
    scope(exit) bytes.free();
    if (!project.savePathsTo(file.ptr,model) || !loadProject(file.ptr,saved,&bytes) ||
        saved.count != 2 || saved.layers.count != 1 || saved.layers.page != stack.page ||
        !saved.items[0].equivalent(model.strokes[0]) || !saved.items[1].equivalent(model.strokes[2])) return 201;
    if (project.savePathsTo(file.ptr,model) || !unchanged(file.ptr,bytes) || !model.dirty() ||
        model.revision() != rev || model.selected != selected) return 202;
    // Make the non-selected middle path visible. An export of the full
    // scene, even a tightly cropped one, would now include extra ink.
    model.strokes[1].hidden = false;
    import studio.platform.png : PngMode, writePngAtSize;
    import studio.preview : PngResult;
    import studio.svg : writeSvg;
    import studio.view : ResizeAnchor;
    const page = stack.page;
    PngResult actual, expected;
    Block reference;
    scope(exit) reference.free();
    foreach (mode; [PngMode.transparent, PngMode.white, PngMode.trimmed])
    {
        if (!project.exportPathsTo("selected.png"w.ptr,model,false,mode,actual) ||
            !writePngAtSize("expected.png"w.ptr,saved.content(),page,page,ResizeAnchor.center,mode,&expected) ||
            actual != expected || !readProject("expected.png"w.ptr,reference) ||
            !unchanged("selected.png"w.ptr,reference)) return 209;
        if (mode == PngMode.trimmed && (actual.width >= page.width || actual.height >= page.height)) return 210;
        reference.free();
    }
    if (!project.exportPathsTo("selected.svg"w.ptr,model,true,PngMode.transparent,actual) ||
        !writeSvg("expected.svg"w.ptr,saved.content(),page) ||
        !readProject("expected.svg"w.ptr,reference) || !unchanged("selected.svg"w.ptr,reference) ||
        model.revision() != rev || model.selected != selected || !model.dirty()) return 211;
    model.strokes[1].hidden = true;
    model.undo();
    if (model.dirty() || model.scene() != src[]) return 203;
    bool limited;
    const seed = model.copySeed();
    if (project.insertPathsFrom("../../art/eye-001/Lagoon-Variants.genart"w.ptr,model,false,Point.init,limited) ||
        model.copySeed() != seed || model.dirty() || model.count != 3) return 204;
    if (!project.insertPathsFrom(file.ptr,model,false,Point.init,limited) || limited ||
        model.count != 5 || model.selectionCount() != 2 || model.strokes[3].id == src[0].id ||
        model.strokes[3].gradient != saved.items[0].gradient || model.strokes[4].loop != saved.items[1].loop) return 205;
    foreach (i; 0 .. model.count) if (model.find(model.strokes[i].id) != i) return 206;
    model.undo();
    if (!project.insertPathsFrom(file.ptr,model,true,Point(1,1),limited) || !limited ||
        model.strokes[3].loop.nodes[0].anchor != Point(0,0) ||
        model.strokes[3].gradient.start != Point(5,20) ||
        model.strokes[4].loop.nodes[0].anchor != Point(240,0)) return 207;
    model.undo();
    if (!unchanged(file.ptr,bytes) || model.scene() != src[] || model.dirty()) return 208;
    return 0;
}

private int positionControls()
{
    import studio.platform.dialogs : PositionDialog;
    import studio.curves : Stroke;
    import studio.view : Point;
    alias D = PositionDialog;
    static __gshared Stroke[2] lines;
    foreach (i, ref s; lines)
    {
        s.id = cast(uint)(i+1);
        s.defaultName();
        s.span(Point(100,100.123456789+i*50),Point(400,200.123456789+i*50));
        s.style.width = 90;
    }
    model.load(lines[]);
    if (!model.selectAll() || !model.beginSizePreview()) return 190;
    auto d = D(null,&model,model.selectionBounds());
    auto layout = D.build();
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&d);
    if (!window) return 191;
    scope(exit) DestroyWindow(window);
    auto apply = GetDlgItem(window,IDOK);
    if (!apply || IsWindowVisible(window) || IsWindowEnabled(apply) ||
        GetDlgItemInt(window,D.width,null,false) != 300 || GetDlgItemInt(window,D.height,null,false) != 150) return 192;
    SetDlgItemTextW(window,D.x,"253.25"w.ptr);
    if (!IsWindowEnabled(apply) || model.scene()[0].a != Point(253.25,lines[0].a.y) ||
        model.scene()[1].b != Point(553.25,lines[1].b.y)) return 193;
    const mark = model.scene()[0];
    CheckDlgButton(window,D.center,BST_CHECKED);
    SendMessageW(window,WM_COMMAND,D.center,0);
    if (model.scene()[0] != mark || GetDlgItemInt(window,D.x,null,false) != 403) return 194;
    SetDlgItemTextW(window,D.x,"1500"w.ptr);
    if (IsWindowEnabled(apply) || model.scene() != lines[]) return 195;
    SetDlgItemTextW(window,D.x,"800"w.ptr);
    if (!IsWindowEnabled(apply) || !model.finishSizePreview(true) ||
        model.strokes[0].a != Point(650,lines[0].a.y) || model.strokes[1].b.x != 950) return 196;
    model.undo();
    if (model.scene() != lines[] || model.canUndo() || model.dirty()) return 197;
    return 0;
}

private int repeatControls()
{
    import studio.platform.dialogs : RepeatDialog;
    import studio.curves : Stroke;
    import studio.view : Point;
    alias D = RepeatDialog;
    static __gshared Stroke[1] line;
    line[0].id = 3;
    line[0].defaultName();
    line[0].span(Point(300,300),Point(400,400));
    model.load(line[]);
    if (!model.selectAll()) return 180;
    const seed = model.copySeed();
    auto d = D(null,&model,Point(120,130));
    auto layout = D.build();
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,cast(DLGPROC)&D.respond,cast(LPARAM)&d);
    if (!window) return 181;
    scope(exit) DestroyWindow(window);
    auto apply = GetDlgItem(window,IDOK);
    if (!apply || IsWindowVisible(window) || !IsWindowEnabled(apply) ||
        IsWindowEnabled(GetDlgItem(window,D.dy)) || model.scene().length != 2) return 182;
    SetDlgItemInt(window,D.rows,3,false);
    SetDlgItemTextW(window,D.dx,"-110.5"w.ptr);
    if (!IsWindowEnabled(apply) || model.scene().length != 6 ||
        model.scene()[5].a != Point(189.5,560) || model.count != 1 ||
        model.dirty() || model.copySeed() != seed || model.canUndo()) return 183;
    SetDlgItemInt(window,D.rows,99,false);
    if (IsWindowEnabled(apply) || model.scene() != line[]) return 184;
    SetDlgItemInt(window,D.rows,3,false);
    if (model.finishRepeat(d.plan,false) || model.scene() != line[] || model.copySeed() != seed) return 185;
    SetDlgItemTextW(window,D.dx,"1x"w.ptr);
    if (IsWindowEnabled(apply) || model.scene() != line[]) return 186;
    SetDlgItemTextW(window,D.dx,"-110.5"w.ptr);
    const last = model.scene()[5];
    if (!d.valid || !model.finishRepeat(d.plan,true) || model.count != 6 || model.strokes[5] != last) return 187;
    model.undo();
    if (model.scene() != line[] || model.dirty() || model.canUndo()) return 188;
    return 0;
}

private int sizeControls()
{
    import studio.platform.dialogs : SizeDialog;
    import studio.curves : Stroke;
    import studio.view : Point;
    alias D = SizeDialog;
    static __gshared Stroke[1] line;
    line[0].id = 1;
    line[0].defaultName();
    line[0].span(Point(100,100),Point(400,200));
    model.load(line[]);
    if (!model.selectAll() || !model.beginSizePreview()) return 50;
    auto d = D(null,&model,model.selectionBounds());
    auto layout = D.build();
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&d);
    if (!window) return 51;
    scope(exit) DestroyWindow(window);
    auto apply = GetDlgItem(window,IDOK);
    if (!apply || IsWindowVisible(window) || IsWindowEnabled(apply) ||
        IsDlgButtonChecked(window,D.keep) != BST_CHECKED) return 52;
    SetDlgItemInt(window,D.widthEdit,100,false);
    if (!IsWindowEnabled(apply) || GetDlgItemInt(window,D.heightEdit,null,false) != 33 ||
        model.scene()[0].a.x != 200 || model.scene()[0].a.y < 133.333 || model.scene()[0].a.y > 133.334) return 53;
    SetDlgItemTextW(window,D.heightEdit,"22.5"w.ptr);
    if (IsWindowEnabled(apply) || model.scene() != line[]) return 54;
    SetDlgItemInt(window,D.heightEdit,50,false);
    if (!IsWindowEnabled(apply) || GetDlgItemInt(window,D.widthEdit,null,false) != 150 ||
        model.scene()[0].b != Point(325,175)) return 55;
    CheckDlgButton(window,D.keep,BST_UNCHECKED);
    SendMessageW(window,WM_COMMAND,D.keep,0);
    SetDlgItemInt(window,D.widthEdit,200,false);
    if (!IsWindowEnabled(apply) || model.scene()[0].b != Point(350,175) ||
        model.dirty() || model.canUndo()) return 56;
    SetDlgItemInt(window,D.widthEdit,999,false);
    if (IsWindowEnabled(apply) || model.scene() != line[]) return 57;
    SetDlgItemInt(window,D.widthEdit,200,false);
    if (!IsWindowEnabled(apply) || !model.finishSizePreview(true) ||
        model.scene()[0].b != Point(350,175) || !model.dirty()) return 58;
    model.undo();
    if (model.scene() != line[] || model.canUndo() || model.dirty()) return 59;
    return 0;
}

private int anchorControls()
{
    import studio.platform.dialogs : PointDialog;
    import studio.document : Document, loadProject;
    import studio.platform.files : Block, unchanged;
    import studio.editor : Tool;
    import studio.view : Point, View;
    alias D = PointDialog;
    enum source = "../../art/eye-001/Lagoon-A.genart"w;
    enum goal = "../../art/eye-001/Lagoon-B.genart"w;
    static __gshared Document a, b;
    Block first, last;
    scope(exit) { first.free(); last.free(); }
    if (!loadProject(source.ptr,a,&first) || !loadProject(goal.ptr,b,&last) || a.count != 137) return 60;
    model.load(a.content(),a.layers);
    model.use(Tool.edit);
    if (!model.selectId(100)) return 61;
    View v;
    v.resize(900,600,90,1.5);
    v.center = Point(1468,324);
    v.zoom = 2;
    const target = model.targetPoint(v,v.screen(v.center));
    Point start;
    if (!target.vertex || target.index != 3 || !model.beginPointPreview(target.index,start) || start != v.center)
        return 62;
    auto d = D(null,&model,start);
    auto layout = D.build();
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&d);
    if (!window) return 63;
    scope(exit) DestroyWindow(window);
    auto apply = GetDlgItem(window,IDOK);
    const rev = model.revision();
    if (!apply || IsWindowVisible(window) || IsWindowEnabled(apply) ||
        D.value(window,D.xEdit) != 1468 || D.value(window,D.yEdit) != 324) return 64;
    SetDlgItemTextW(window,D.yEdit,"235.125"w.ptr);
    SendMessageW(window,WM_COMMAND,D.up,0);
    if (!IsWindowEnabled(apply) || D.value(window,D.yEdit) != 234.125 ||
        model.scene()[model.selected].loop.nodes[3].anchor != Point(1468,234.125)) return 65;
    foreach (bad; ["1.2345678"w,"1000.000001"w,"-1"w,"17mm"w,"."w,""w,"000000000000000000000000001"w])
    {
        SetDlgItemTextW(window,D.yEdit,bad.ptr);
        if (IsWindowEnabled(apply) || model.scene() != a.content() || model.dirty()) return 66;
    }
    SetDlgItemInt(window,D.yEdit,0,false);
    if (IsWindowEnabled(GetDlgItem(window,D.up)) || !IsWindowEnabled(apply)) return 67;
    SetDlgItemInt(window,D.yEdit,234,false);
    if (!IsWindowEnabled(apply) || !d.valid || model.scene() != b.content() ||
        model.canUndo() || model.dirty() || model.revision() != rev) return 68;
    if (!model.finishPointPreview(true) || !model.dirty() || model.scene() != b.content()) return 69;
    model.undo();
    if (model.scene() != a.content() || model.dirty() || model.canUndo()) return 70;
    model.redo();
    if (model.scene() != b.content() || !unchanged(source.ptr,first) || !unchanged(goal.ptr,last)) return 71;

    // A coordinate can have more precision than the six displayed decimals.
    model.undo();
    model.strokes[model.selected].loop.nodes[3].anchor.x = 1468.123456789;
    if (!model.beginPointPreview(3,start)) return 72;
    auto second = D(null,&model,start);
    auto fine = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                            null,&D.respond,cast(LPARAM)&second);
    if (!fine) return 73;
    scope(exit) DestroyWindow(fine);
    SetDlgItemInt(fine,D.yEdit,250,false);
    if (!second.valid || model.scene()[model.selected].loop.nodes[3].anchor.x != start.x) return 74;
    if (D.value(fine,D.xEdit) != 1468.123457 || model.finishPointPreview(false) || model.dirty()) return 75;
    return 0;
}

private int handleControls()
{
    import studio.platform.dialogs : PointDialog;
    import studio.editor : Tool;
    import studio.nodes : PointKind;
    import studio.view : Point;
    import studio.curves : Stroke;
    alias D = PointDialog;
    static __gshared Stroke[1] shape;
    shape[0].id = 1;
    shape[0].defaultName();
    shape[0].loop.box(Point(200,200),Point(400,400),false);
    auto n = &shape[0].loop.nodes[0];
    n.incoming = Point(160,200);
    n.outgoing = Point(245,200);
    model.load(shape[]);
    model.use(Tool.edit);
    Point start;
    if (!model.selectId(1) || !model.beginPointPreview(0,start,PointKind.outgoing)) return 80;
    auto d = D(null,&model,start,PointKind.outgoing,true);
    auto layout = D.build(PointKind.outgoing,true);
    auto window = CreateDialogIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
                                              null,&D.respond,cast(LPARAM)&d);
    if (!window) return 81;
    scope(exit) DestroyWindow(window);
    auto apply = GetDlgItem(window,IDOK);
    if (!apply || IsWindowVisible(window) || IsWindowEnabled(apply) ||
        IsDlgButtonChecked(window,D.independent) != BST_CHECKED) return 82;
    SetDlgItemInt(window,D.xEdit,200,false);
    SetDlgItemTextW(window,D.yEdit,"-19.75"w.ptr);
    SendMessageW(window,WM_COMMAND,D.up,0);
    if (D.value(window,D.yEdit) != -20.75 || !IsWindowEnabled(apply)) return 83;
    auto expected = shape[0];
    auto node = &expected.loop.nodes[0];
    node.outgoing = Point(200,-20.75);
    if (model.scene()[0] != expected) return 84;
    foreach (control; [D.mirrored,D.aligned,D.independent,D.mirrored])
    {
        SendDlgItemMessageW(window,control,BM_CLICK,0,0);
        node.incoming = control == D.mirrored ? Point(200,420.75) :
                        control == D.aligned ? Point(200,240) : n.incoming;
        if (IsDlgButtonChecked(window,control) != BST_CHECKED || !IsWindowEnabled(apply) ||
            model.scene()[0] != expected || model.dirty() || model.canUndo()) return 85;
    }
    SetDlgItemTextW(window,D.yEdit,"-100000000"w.ptr);
    if (IsWindowEnabled(apply) || model.scene() != shape[]) return 86;
    SetDlgItemTextW(window,D.yEdit,"-20.75"w.ptr);
    if (!IsWindowEnabled(apply) || !model.finishPointPreview(true) || model.scene()[0] != expected) return 87;
    model.undo();
    if (model.scene() != shape[] || model.canUndo() || model.dirty()) return 88;
    D.display(window,D.xEdit,-99999999.123456);
    if (D.value(window,D.xEdit) != -99999999.123456) return 89;
    return 0;
}

// Inspect real popup items without displaying a menu or sending input.
private int drawingMenuControls()
{
    import studio.editor : DrawingAction, DrawingChoices;
    import studio.platform.dialogs : createDrawingMenu;
    alias A = DrawingAction;
    DrawingChoices choices;
    foreach (enabled; [false,true])
    {
        choices.selection = choices.paste = choices.place = choices.appearance = choices.overlap = choices.onPage = enabled;
        choices.ready = choices.grid = choices.snapping = enabled;
        choices.fixedGrid = enabled ? 25 : 0;
        auto menu = createDrawingMenu(choices);
        if (!menu) return 170;
        scope(exit) DestroyMenu(menu);
        if (GetMenuItemCount(menu) != 21 || GetMenuItemID(menu,16) != A.insertHere || GetMenuItemID(menu,14) != A.savePaths || GetMenuItemID(menu,13) != A.position) return 171;
        if (GetMenuItemID(menu,17) != A.exportPathsPng || GetMenuItemID(menu,18) != A.exportPathsSvg ||
            !!(GetMenuState(menu,A.exportPathsPng,MF_BYCOMMAND) & MF_GRAYED) != !enabled) return 199;
        auto repeat = GetSubMenu(menu,12);
        if (!repeat || GetMenuItemCount(repeat) != 15 || GetMenuItemID(repeat,14) != A.customRepeat || GetMenuItemID(repeat,3) != A.column5 ||
            GetMenuItemID(repeat,7) != A.tilesFit || GetMenuItemID(repeat,12) != A.ring12 ||
            !!(GetMenuState(repeat,A.ring4,MF_BYCOMMAND) & MF_GRAYED) != !enabled) return 178;
        auto shapes = GetSubMenu(menu,11);
        if (!shapes || GetMenuItemCount(shapes) != 7 || GetMenuItemID(shapes,3) != A.round20) return 175;
        auto stars = GetSubMenu(shapes,6);
        if (!stars || GetMenuItemCount(stars) != 5 || GetMenuItemID(stars,4) != A.star8) return 177;
        auto polygon = GetSubMenu(shapes,5);
        if (!polygon || GetMenuItemCount(polygon) != 8 || GetMenuItemID(polygon,7) != A.poly16) return 176;
        auto grid = GetSubMenu(menu,10);
        if (!grid || GetMenuItemCount(grid) != 10 ||
            !!(GetMenuState(grid,A.gridSnap,MF_BYCOMMAND) & MF_CHECKED) != enabled ||
            !(GetMenuState(grid,enabled ? A.grid25 : A.gridAuto,MF_BYCOMMAND) & MF_CHECKED) ||
            (GetMenuState(grid,A.grid10,MF_BYCOMMAND) & MF_CHECKED)) return 174;
        static immutable DrawingAction[9] ids = [A.copy,A.cut,A.paste,A.place,A.appearance,A.next,A.previous,A.center,A.shortcuts];
        static immutable wstring[9] suffixes = ["\tCtrl+C"w,"\tCtrl+X"w,"\tCtrl+V"w,"\tCtrl+Alt+V"w,
            "\tCtrl+Shift+B"w,"\tQ"w,"\tShift+Q"w,"here"w,"shortcuts…"w];
        foreach (i,id; ids)
        {
            const state = GetMenuState(menu,id,MF_BYCOMMAND);
            if (state == uint.max || !!(state & MF_GRAYED) != (!enabled && id != A.shortcuts)) return 172;
            wchar[96] label = void;
            const size = GetMenuStringW(menu,id,label.ptr,cast(int)label.length,MF_BYCOMMAND);
            const tail = suffixes[i];
            if (size <= 0 || size < tail.length || label[size-tail.length..size] != tail) return 173;
        }
    }
    return 0;
}

private int capacityReport()
{
    import studio.document : Document, loadProject;
    import studio.platform.dialogs : describeCapacity;
    import studio.layers : LayerOp;
    static __gshared Document saved;
    if (!loadProject("../../art/mira-001/Mira.genart"w.ptr,saved)) return 201;
    model.load(saved.content(),saved.layers);
    const revision = model.revision();
    wchar[512] text = void;
    auto n = describeCapacity(model,text);
    bool contains(wstring part)
    {
        for (size_t i; i+part.length <= n; ++i)
            if (text[i..i+part.length] == part) return true;
        return false;
    }
    if (!n || text[n] || !contains("559 / 2048    (1489 free)"w) || !contains("16 / 128"w) ||
        !contains("2400 x 3200 px"w) || !contains("16 / 16"w) || !contains("#178"w) ||
        !contains("Undo    0    /    Redo    0    (up to 128 total steps)"w) ||
        !contains("Most stops in a gradient    4 / 8"w) || !contains("Gradients at the limit    0"w) ||
        !contains("History storage    "w) || !contains(" / 12288 KiB"w)) return 202;
    if (model.revision() != revision || model.dirty() || model.scene() != saved.content()) return 203;
    if (!model.changeLayer(LayerOp.mask,15)) return 204;
    n = describeCapacity(model,text);
    if (!contains("17 / 128    (111 free, masks included)"w) || !contains("Undo    1"w)) return 205;
    model.undo();
    if (model.dirty() || model.capacity().redo != 1 || model.scene() != saved.content()) return 206;
    // Keep both first-ID hints visible, even with a hidden, locked gradient.
    foreach (ref path; saved.items[0..saved.count])
    {
        if (!path.gradient.active()) continue;
        path.id = uint.max-1;
        path.hidden = path.locked = true;
        foreach (p; 1 .. 100)
            if (path.gradient.count() < 8) path.gradient.insert(p,path.style.paint.fill);
        break;
    }
    model.load(saved.content(),saved.layers);
    n = describeCapacity(model,text);
    if (!n || text[n] || !contains("#178"w) || !contains("Most stops in a gradient    8 / 8"w) ||
        !contains("Gradients at the limit    1"w) || !contains("Ctrl+F    #4294967294"w) ||
        !contains("Counts include hidden and locked artwork."w) || model.dirty()) return 207;
    return 0;
}

extern(C) void dialogCheckEntry()
{
    const menu = drawingMenuControls();
    if (menu) ExitProcess(menu);
    const pages = pagedControls();
    if (pages) ExitProcess(pages);
    const code = dialogControls();
    if (code) ExitProcess(code);
    const bend = handleControls();
    if (bend) ExitProcess(bend);
    const positioned = anchorControls();
    if (positioned) ExitProcess(positioned);
    const savedPaths = selectionFileCheck();
    if (savedPaths) ExitProcess(savedPaths);
    const positionedSet = positionControls();
    if (positionedSet) ExitProcess(positionedSet);
    const repeated = repeatControls();
    if (repeated) ExitProcess(repeated);
    const sized = sizeControls();
    if (sized) ExitProcess(sized);
    const parts = partsDialog();
    if (parts) ExitProcess(parts);
    const light = lightDialog();
    if (light) ExitProcess(light);
    const hue = hueDialog();
    if (hue) ExitProcess(hue);
    const exported = exportCheck();
    ExitProcess(exported ? exported : capacityReport());
}
