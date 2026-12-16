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
    stack.count = maxLayers;
    foreach (i; 0 .. maxLayers)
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
            draft.rows[i].ids[0] != 16-2*i || draft.rows[i].ids[1] != 15-2*i) return 5;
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
        proposal.choices() != draft.choices[] || !draft.finish(IDOK,model,proposal).length ||
        proposal.count || !model.dirty()) return 8;
    foreach (i; 0 .. 8)
        if (model.layers.rows[15-2*i].hidden != !!(i%2) || model.layers.rows[14-2*i].hidden == !!(i%2)) return 9;
    if (!project.proposedExpression(model,draft.choices[])) return 18;
    model.undo();
    if (model.layers != stack || model.dirty() || model.canUndo()) return 10;
    stack.rows[1].locked = true;
    model.load(null,stack);
    draft.collect(model);
    if (draft.count != 7 || draft.rows[6].ids[1]!=3) return 11;
    return 0;
}
extern(C) void dialogCheckEntry()
{
    import core.sys.windows.winbase : ExitProcess;
    ExitProcess(dialogControls());
}
