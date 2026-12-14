// SPDX-License-Identifier: CC0-1.0
module studio.platform.dialogs;

import core.sys.windows.windef;
import core.sys.windows.winuser;
import core.sys.windows.commdlg;
import studio.curves;
import studio.editor;
import studio.document;
import studio.svg;
import studio.platform.files;
import studio.platform.png;

enum Command { none, blank, open, save, saveAs, svg, png, rename, live, objects, search }
private enum title = "Genesis Art Studio"w;

Command fileMenu(HWND owner, int x, int y, bool selected, bool live, bool objects)
{
    auto menu = CreatePopupMenu();
    if (!menu) return Command.none;
    scope(exit) DestroyMenu(menu);
    AppendMenuW(menu,0,Command.blank,"&New\tCtrl+N"w.ptr);
    AppendMenuW(menu,0,Command.open,"&Open…\tCtrl+O"w.ptr);
    AppendMenuW(menu,0,Command.save,"&Save\tCtrl+S"w.ptr);
    AppendMenuW(menu,0,Command.saveAs,"Save &as…\tCtrl+Shift+S"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,Command.png,"Export &PNG…\tCtrl+E"w.ptr);
    AppendMenuW(menu,0,Command.svg,"Export S&VG…\tCtrl+Shift+E"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,live ? MF_CHECKED : 0,Command.live,"&Live edits\tCtrl+L"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.rename,"&Rename object…\tF2"w.ptr);
    AppendMenuW(menu,objects ? MF_CHECKED : 0,Command.objects,"O&bjects\tF3"w.ptr);
    AppendMenuW(menu,0,Command.search,"&Find object…\tCtrl+F"w.ptr);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(Command)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null);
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

private bool choose(HWND owner, Command cmd, ref FilePath path, const(wchar)* current)
{
    const open = cmd == Command.open;
    const svg = cmd == Command.svg, png = cmd == Command.png;
    const ext = svg ? "svg"w : (png ? "png"w : "genart"w);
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
    dialog.lpstrFilter = svg ? "Scalable Vector Graphics (*.svg)\0*.svg\0"w.ptr :
                         png ? "Transparent PNG (*.png)\0*.png\0"w.ptr :
                         "Genesis Art Studio (*.genart)\0*.genart\0"w.ptr;
    dialog.nFilterIndex = 1;
    dialog.lpstrFile = path.ptr;
    dialog.nMaxFile = path.length;
    dialog.lpstrDefExt = ext.ptr;
    dialog.lpstrTitle = open ? "Open drawing"w.ptr : svg ? "Export SVG"w.ptr :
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
    if (!ok) error(owner,svg ? "Use a .svg filename."w : png ? "Use a .png filename."w :
                   "Use a .genart filename for an editable drawing."w);
    return ok;
}

struct Projects
{
    FilePath path = 0;
    uint pathGeneration;
    private Document incoming;
    Block baseline;
    private bool titleDirty, initialized;

    bool named() const { return path[0] != 0; }

    void updateTitle(HWND owner, bool dirty)
    {
        if (initialized && titleDirty == dirty) return;
        titleDirty = dirty;
        initialized = true;
        wchar[pathLimit+48] text = void;
        size_t i;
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
            if (!choose(owner,Command.saveAs,target,path.ptr)) return false;
        }
        else target = path;
        if (!saveProject(target.ptr,e.strokes[0..e.count],&baseline,existing))
        {
            error(owner,"Could not save this drawing. Check the folder and available space, or try Save as."w);
            return false;
        }
        if (!existing) ++pathGeneration;
        path = target;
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

    bool execute(HWND owner, ref Editor e, Command cmd)
    {
        if (cmd == Command.none || !ready(owner,e)) return false;
        if (cmd == Command.save || cmd == Command.saveAs)
            return save(owner,e,cmd == Command.saveAs);
        if (cmd == Command.blank)
        {
            if (!canLeave(owner,e)) return false;
            baseline.free();
            path[0] = 0;
            initialized = false;
            e.load(null);
            return true;
        }
        FilePath target = 0;
        if (cmd == Command.open)
        {
            if (!choose(owner,cmd,target,path.ptr) || !canLeave(owner,e)) return false;
            if (!loadProject(target.ptr,incoming,&baseline))
            {
                error(owner,"Could not open this drawing. Check the file, format version and size. Your current canvas is unchanged."w);
                return false;
            }
            e.load(incoming.content());
            path = target;
            initialized = false;
            return true;
        }
        if (cmd != Command.png && cmd != Command.svg) return false;
        if (!choose(owner,cmd,target,path.ptr)) return false;
        const items = e.strokes[0..e.count];
        const ok = cmd == Command.png ? writePng(target.ptr,items) : writeSvg(target.ptr,items);
        if (!ok) error(owner,"Could not export. Check the output folder and available space."w);
        return ok;
    }

    void close() { baseline.free(); }
}
