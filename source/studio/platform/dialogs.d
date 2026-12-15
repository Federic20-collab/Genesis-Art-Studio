// SPDX-License-Identifier: 0BSD
module studio.platform.dialogs;

import core.sys.windows.windef;
import core.sys.windows.winuser;
import core.sys.windows.commdlg;
import core.sys.windows.winbase : GetEnvironmentVariableW, GetFileAttributesW;
import core.sys.windows.winnt : FILE_ATTRIBUTE_DIRECTORY;
import studio.curves;
import studio.view : pagePresets;
import studio.editor;
import studio.nodes;
import studio.contour : maxNodes;
import studio.document;
import studio.svg;
import studio.platform.files;
import studio.platform.png;
import studio.platform.recovery;

enum Command { none, blank, open, save, saveAs, svg, png, rename, live, objects, search, recover, retry, preview, transformBox, about,
               portrait, square, hd, large, largePortrait }

bool newCanvas(Command cmd)
{
    return cmd == Command.blank || (cmd >= Command.portrait && cmd <= Command.largePortrait);
}
private enum title = "Genesis Art Studio"w;

Command fileMenu(HWND owner, int x, int y, bool selected, bool live, bool objects, bool failed, bool multi)
{
    auto menu = CreatePopupMenu();
    if (!menu) return Command.none;
    scope(exit) DestroyMenu(menu);
    AppendMenuW(menu,0,Command.blank,"&New  1600 × 1000\tCtrl+N"w.ptr);
    auto sizes = CreatePopupMenu();
    if (sizes)
    {
        static assert(Command.largePortrait-Command.portrait+2 == pagePresets.length);
        AppendMenuW(sizes,0,Command.portrait,"&Portrait  1000 × 1600"w.ptr);
        AppendMenuW(sizes,0,Command.square,"&Square  1600 × 1600"w.ptr);
        AppendMenuW(sizes,0,Command.hd,"&Full HD  1920 × 1080"w.ptr);
        AppendMenuW(sizes,0,Command.large,"Large &landscape  3200 × 2000"w.ptr);
        AppendMenuW(sizes,0,Command.largePortrait,"Lar&ge portrait  2000 × 3200"w.ptr);
        if (!AppendMenuW(menu,MF_POPUP,cast(UINT_PTR)sizes,"New &canvas size"w.ptr))
            DestroyMenu(sizes);
    }
    AppendMenuW(menu,0,Command.open,"&Open…\tCtrl+O"w.ptr);
    AppendMenuW(menu,0,Command.recover,"Recover &draft…\tCtrl+Shift+R"w.ptr);
    if (failed) AppendMenuW(menu,0,Command.retry,"Retry recovery cop&y"w.ptr);
    AppendMenuW(menu,0,Command.save,"&Save\tCtrl+S"w.ptr);
    AppendMenuW(menu,0,Command.saveAs,"Save &as…\tCtrl+Shift+S"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,Command.png,"Export &PNG…\tCtrl+E"w.ptr);
    AppendMenuW(menu,0,Command.svg,"Export S&VG…\tCtrl+Shift+E"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,live ? MF_CHECKED : 0,Command.live,"&Live edits\tCtrl+L"w.ptr);
    AppendMenuW(menu,selected && !multi ? 0 : MF_GRAYED,Command.rename,"&Rename object…\tF2"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.transformBox,"&Transform selection\tT"w.ptr);
    AppendMenuW(menu,0,Command.preview,"&Clean view\tF4"w.ptr);
    AppendMenuW(menu,objects ? MF_CHECKED : 0,Command.objects,"O&bjects\tF3"w.ptr);
    AppendMenuW(menu,0,Command.search,"&Find object…\tCtrl+F"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,Command.about,"Ab&out Genesis Art Studio…"w.ptr);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(Command)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null);
}

NodeOp nodeMenu(HWND owner, int x, int y, bool vertex, int count)
{
    auto menu = CreatePopupMenu();
    if (!menu) return NodeOp.none;
    scope(exit) DestroyMenu(menu);
    AppendMenuW(menu,count >= maxNodes ? MF_GRAYED : 0,NodeOp.split,vertex ?
        "Split following edge at &midpoint\tIns"w.ptr : "&Insert anchor here\tIns"w.ptr);
    AppendMenuW(menu,0,NodeOp.straighten,vertex ?
        "Straighten following &edge"w.ptr : "Straighten &edge"w.ptr);
    if (vertex)
    {
        AppendMenuW(menu,MF_SEPARATOR,0,null);
        AppendMenuW(menu,0,NodeOp.smooth,"&Smooth anchor"w.ptr);
        AppendMenuW(menu,0,NodeOp.corner,"Make &corner"w.ptr);
        AppendMenuW(menu,count <= 2 ? MF_GRAYED : 0,NodeOp.remove,"&Remove anchor"w.ptr);
    }
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(NodeOp)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                                     p.x,p.y,0,owner,null);
}

private void error(HWND owner, wstring message)
{
    MessageBoxW(owner,message.ptr,title.ptr,MB_OK | MB_ICONWARNING);
}

private size_t length(const(wchar)* p)
{
    size_t i;
    while (p[i]) ++i;
    return i;
}

private size_t basename(const(wchar)* p)
{
    size_t i = length(p);
    while (i && p[i-1] != '\\' && p[i-1] != '/') --i;
    return i;
}

private void documentsFolder(ref FilePath folder)
{
    const n = GetEnvironmentVariableW("USERPROFILE"w.ptr,folder.ptr,folder.length);
    enum documents = "\\Documents"w;
    if (n < 3 || n+documents.length >= folder.length) { folder[0] = 0; return; }
    folder[n..n+documents.length] = documents[];
    const attr = GetFileAttributesW(folder.ptr);
    if (attr == uint.max || !(attr & FILE_ATTRIBUTE_DIRECTORY)) folder[n] = 0;
}

private bool choose(HWND owner, Command cmd, ref FilePath path, const(wchar)* current,
                    bool afterRecovery = false)
{
    const recovery = cmd == Command.recover;
    const open = cmd == Command.open || recovery;
    const svg = cmd == Command.svg, png = cmd == Command.png;
    const ext = recovery ? "gasdraft"w : svg ? "svg"w : (png ? "png"w : "genart"w);
    if (!open && current[0])
    {
        const n = length(current);
        size_t end = n;
        if (svg || png)
        {
            while (end && current[end-1] != '.') --end;
            if (end) --end;
            else end = n;
        }
        foreach (i; 0 .. end) path[i] = current[i];
        if ((svg || png) && end+ext.length+2 < path.length)
        {
            path[end++] = '.';
            foreach (c; ext) path[end++] = c;
        }
    }
    static assert(OPENFILENAMEW.sizeof == 152);
    OPENFILENAMEW dialog = void;
    (cast(ubyte*)&dialog)[0..dialog.sizeof] = 0;
    dialog.lStructSize = dialog.sizeof;
    dialog.hwndOwner = owner;
    FilePath initial = 0;
    if (recovery) dialog.lpstrInitialDir = current;
    else if (afterRecovery && !current[0])
    {
        // The common dialog remembers the last folder, including hidden
        // recovery storage. Offer a normal destination for the new copy.
        documentsFolder(initial);
        if (initial[0]) dialog.lpstrInitialDir = initial.ptr;
    }
    dialog.lpstrFilter = recovery ? "Studio recovery copies (*.gasdraft)\0Draft-*.gasdraft\0"w.ptr :
                         svg ? "Scalable Vector Graphics (*.svg)\0*.svg\0"w.ptr :
                         png ? "Transparent PNG (*.png)\0*.png\0"w.ptr :
                         "Genesis Art Studio (*.genart)\0*.genart\0"w.ptr;
    dialog.nFilterIndex = 1;
    dialog.lpstrFile = path.ptr;
    dialog.nMaxFile = path.length;
    dialog.lpstrDefExt = ext.ptr;
    dialog.lpstrTitle = recovery ? "Recover draft as an unsaved copy"w.ptr : open ? "Open drawing"w.ptr : svg ? "Export SVG"w.ptr :
                         png ? "Export transparent PNG"w.ptr : "Save drawing"w.ptr;
    enum OFN_DONTADDTORECENT = 0x02000000; // Windows SDK CommDlg.h
    dialog.Flags = OFN_EXPLORER | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR | OFN_HIDEREADONLY |
                   OFN_DONTADDTORECENT | (open ? OFN_FILEMUSTEXIST : OFN_OVERWRITEPROMPT);
    if (!(open ? GetOpenFileNameW(&dialog) : GetSaveFileNameW(&dialog)))
    {
        if (CommDlgExtendedError()) error(owner,"Windows could not open the file dialog."w);
        return false;
    }
    const n = length(path.ptr);
    bool ok = n > ext.length+1 && path[n-ext.length-1] == '.';
    if (ok) foreach (i,c; ext)
        if ((path[n-ext.length+i] | 32) != c) ok = false;
    if (!ok) error(owner,recovery ? "Choose a Studio recovery copy."w : svg ? "Use a .svg filename."w : png ? "Use a .png filename."w :
                   "Use a .genart filename for an editable drawing."w);
    return ok;
}

struct Projects
{
    FilePath path = 0;
    uint pathGeneration;
    private Document incoming;
    private Pending pending;
    private bool afterRecovery;
    Block baseline;
    private bool titleDirty, initialized, cleanView, liveView, onHold;

    bool named() const { return path[0] != 0; }

    void updateTitle(HWND owner, bool dirty, bool preview, bool linked, bool paused)
    {
        if (initialized && titleDirty == dirty && cleanView == preview &&
            liveView == linked && onHold == paused) return;
        cleanView = preview;
        liveView = linked;
        onHold = paused;
        titleDirty = dirty;
        initialized = true;
        wchar[pathLimit+96] text = void;
        size_t i;
        if (preview)
        {
            foreach (c; "Clean view  ·  Esc to exit  ·  "w) text[i++] = c;
            if (linked) foreach (c; paused ? "Live on hold  ·  "w : "Live  ·  "w) text[i++] = c;
        }
        if (dirty) text[i++] = '*';
        if (named())
        {
            for (auto k = basename(path.ptr); path[k]; ++k) text[i++] = path[k];
        }
        else foreach (c; "Untitled"w) text[i++] = c;
        foreach (c; " — Genesis Art Studio"w) text[i++] = c;
        text[i] = 0;
        SetWindowTextW(owner,text.ptr);
    }

    private bool ready(HWND owner, ref Editor e)
    {
        if (!e.plotting()) return true;
        error(owner,"Finish the current path with Enter or cancel it with Escape first."w);
        return false;
    }

    bool save(HWND owner, ref Editor e, bool ask)
    {
        if (!ready(owner,e)) return false;
        FilePath target = 0;
        if (!ask && named() && !unchanged(path.ptr,baseline))
        {
            if (MessageBoxW(owner,"The file changed outside Studio or is unavailable. Save a separate copy?"w.ptr,
                title.ptr,MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2) != IDYES) return false;
            ask = true;
        }
        const existing = !ask && named();
        if (!existing)
        {
            if (!choose(owner,Command.saveAs,target,path.ptr,afterRecovery)) return false;
        }
        else target = path;
        if (!saveProject(target.ptr,e.strokes[0..e.count],&baseline,existing,e.layers))
        {
            error(owner,"Could not save this drawing. Check the folder and available space, or try Save as."w);
            return false;
        }
        if (!existing) ++pathGeneration;
        path = target;
        afterRecovery = false;
        initialized = false;
        e.markSaved();
        return true;
    }

    bool canLeave(HWND owner, ref Editor e)
    {
        if (!e.dirty()) return true;
        if (!ready(owner,e)) return false;
        const answer = MessageBoxW(owner,
            "Save changes to this drawing?\n\nChoose No to discard changes, or Cancel to keep editing."w.ptr,
            title.ptr,MB_YESNOCANCEL | MB_ICONQUESTION | MB_DEFBUTTON1);
        return answer == IDNO || (answer == IDYES && save(owner,e,false));
    }

    bool recover(HWND owner, ref Editor e, ref Recovery store)
    {
        if (!ready(owner,e)) return false;
        store.available = store.find();
        if (!store.available)
        {
            MessageBoxW(owner,"No interrupted drafts are available. Active drawings stay in their own windows."w.ptr,
                        title.ptr,MB_OK | MB_ICONINFORMATION);
            return false;
        }
        FilePath choice = 0;
        afterRecovery = true;
        if (!choose(owner,Command.recover,choice,store.directory())) return false;
        if (!store.read(choice.ptr,pending))
        {
            error(owner,"Choose a complete draft in the recovery folder that is not open in another window."w);
            return false;
        }
        scope(exit) pending.cancel();
        if (!canLeave(owner,e)) return false;
        if (!store.install(pending,e))
        {
            error(owner,"The draft changed or became unavailable. Your current drawing is still open."w);
            return false;
        }
        baseline.free();
        path[0] = 0;
        afterRecovery = true;
        initialized = false;
        ++pathGeneration;
        return true;
    }

    bool execute(HWND owner, ref Editor e, Command cmd)
    {
        if (cmd == Command.about)
        {
            enum details = "Genesis Art Studio   ·   Phase 041\r\nWindows x64   ·   Version 0.41.0\r\n\r\n"w ~
                           "Pencil   N      Brushes   Shift+B      Layers   Shift+F3\r\n\r\n"w ~
                           "Original code   0BSD\r\nOriginal documentation and sample art   CC0 1.0\r\n"w ~
                           "Your drawings are yours to license."w;
            MessageBoxW(owner,details.ptr,"About Genesis Art Studio"w.ptr,MB_OK);
            return false;
        }
        if (cmd == Command.none || !ready(owner,e)) return false;
        if (cmd == Command.save || cmd == Command.saveAs)
            return save(owner,e,cmd == Command.saveAs);
        if (newCanvas(cmd))
        {
            if (!canLeave(owner,e)) return false;
            baseline.free();
            path[0] = 0;
            initialized = false;
            typeof(e.layers) stack;
            if (cmd != Command.blank) stack.page = pagePresets[1+cmd-Command.portrait];
            e.load(null,stack);
            return true;
        }
        FilePath target = 0;
        if (cmd == Command.open)
        {
            if (!choose(owner,cmd,target,path.ptr,afterRecovery) || !canLeave(owner,e)) return false;
            if (!loadProject(target.ptr,incoming,&baseline))
            {
                error(owner,"Could not open this drawing. Check the file, format version and size. Your current canvas is unchanged."w);
                return false;
            }
            e.load(incoming.content(),incoming.layers);
            path = target;
            initialized = false;
            return true;
        }
        if (cmd != Command.png && cmd != Command.svg) return false;
        if (!choose(owner,cmd,target,path.ptr,afterRecovery)) return false;
        const items = e.strokes[0..e.count];
        const ok = cmd == Command.png ? writePng(target.ptr,items,e.layers.page) : writeSvg(target.ptr,items,e.layers.page);
        if (!ok) error(owner,"Could not export. Check the output folder and available space."w);
        return ok;
    }

    void close() { baseline.free(); }
}
