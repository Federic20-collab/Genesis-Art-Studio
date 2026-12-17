// SPDX-License-Identifier: 0BSD
module app;

import core.sys.windows.windef;
import core.sys.windows.wingdi : CreateFontW, DeleteObject, SetBkColor, SetTextColor,
    SetDCBrushColor, GetStockObject, DC_BRUSH, DEFAULT_CHARSET, DEFAULT_QUALITY;
import core.sys.windows.commdlg : ChooseColorW, CHOOSECOLORW, CC_FULLOPEN, CC_RGBINIT, CC_ANYCOLOR;
import studio.palette;
import studio.platform.pen;
import studio.presets;
import studio.platform.swatchfile : SwatchFile, BrushFile, GuideLayout, VariantPreset, saveBinding, loadBinding;
import studio.brushes;
import studio.curves : ObjectName, nameLimit;
import studio.platform.dialogs;
import studio.platform.link;
import studio.platform.png : renderPixels;
import studio.platform.recovery;
import studio.live : Disk, GuideState;
import core.sys.windows.winbase : INFINITE;
import core.sys.windows.winuser;
import core.sys.windows.winbase : ExitProcess, GetModuleHandleW;
import studio.platform.direct2d : Pixels;
import studio.view;
import studio.pose : jointCount, FootAction;
import studio.editor;
import studio.transform : ObjectSpacing, SizeMatch, LimbReference;
import studio.nodes;
import studio.contour : maxNodes;
import studio.workspace;
import studio.objects;
import studio.layers;
import studio.groups : suggestGroup;
import studio.desktop : Desktop, DeskAction, tips, dataNames;
import studio.paintlive : PaintSession, Permission;
import studio.ground : TerrainTask;
import studio.document : Writer;
import core.sys.windows.winbase : GetCurrentProcessId, GetTickCount;
import studio.platform.files : FilePath;
import core.sys.windows.commdlg : OPENFILENAMEW, OFN_EXPLORER, OFN_PATHMUSTEXIST,
    OFN_NOCHANGEDIR, OFN_HIDEREADONLY, OFN_FILEMUSTEXIST, GetOpenFileNameW, GetSaveFileNameW;
import core.sys.windows.winbase : GetEnvironmentVariableW, CreateDirectoryW, GetSystemTimeAsFileTime, FILETIME;

private extern(Windows)
{
    BOOL SetProcessDpiAwarenessContext(void*);
    UINT GetDpiForWindow(HWND);
    UINT GetDpiForSystem();
    int DwmSetWindowAttribute(HWND, uint, const(void)*, uint);
}

private enum dpiChanged = 0x02E0;
private enum layerScrollTimer = 38;
private enum sprayTimer = 39;
private enum terrainTimer = 40;
private enum appName = "Genesis Art Studio"w;
private enum windowClass = "GenesisArtWorkspace"w;

private struct Studio
{
    HWND window, nameBox, searchBox;
    HFONT fieldFont;

    Desktop desk;
    TerrainTask terrain;
    bool exitAfterTerrain;
    PaintSession collaboration;
    uint lastGrant;
    bool painting, deskSpace, keyDrag;
    uint deskPointer;
    ubyte deskPressure;
    FilePath drafts = 0;
    size_t draftRoot;
    private WINDOWPLACEMENT savedWindow;
    private LONG savedStyle;

    // Display mode is independent of the docks and the document.
    bool monitorView(bool enable)
    {
        if (enable == desk.screen) return true;
        if (enable)
        {
            MONITORINFO m = void;
            m.cbSize = MONITORINFO.sizeof;
            savedWindow.length = WINDOWPLACEMENT.sizeof;
            if (!GetWindowPlacement(window,&savedWindow) ||
                !GetMonitorInfoW(MonitorFromWindow(window,MONITOR_DEFAULTTONEAREST),&m)) return false;
            savedStyle = GetWindowLongW(window,GWL_STYLE);
            if (!savedStyle) return false;
            if (IsZoomed(window)) ShowWindow(window,SW_RESTORE);
            const s = cast(LONG)((savedStyle & ~(WS_OVERLAPPEDWINDOW|WS_MAXIMIZE)) | WS_POPUP);
            const a = m.rcMonitor;
            if (SetWindowLongW(window,GWL_STYLE,s) &&
                SetWindowPos(window,HWND_TOP,a.left,a.top,a.right-a.left,a.bottom-a.top,
                             SWP_FRAMECHANGED | SWP_NOOWNERZORDER))
            {
                desk.screen = true;
                return true;
            }
        }
        if (!SetWindowLongW(window,GWL_STYLE,savedStyle & ~WS_MAXIMIZE)) return false;
        const placed = SetWindowPlacement(window,&savedWindow);
        const changed = SetWindowPos(window,null,0,0,0,0,SWP_FRAMECHANGED |
                         SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        desk.screen = false;
        return !enable && placed && changed;
    }

    void showPaint()
    {
        if (occupied() || ui.editor.busy() || ui.editor.plotting() || ui.region.active ||
            ui.pose.editing || ui.preview || ui.picking() || searchBox || link.active())
        {
            ui.report = "Finish editing and exit Live, preview or pose mode first."w;
            refresh(); return;
        }
        painting = true;
        layout();
        projects.invalidateTitle();
        SetWindowTextW(window,"Genesis Art Studio    /    Paint and materials"w.ptr);
        InvalidateRect(window,null,FALSE);
    }

    bool sketchFolder()
    {
        const n = GetEnvironmentVariableW("LOCALAPPDATA"w.ptr,drafts.ptr,drafts.length);
        if (!n || n >= drafts.length-100) return false;
        draftRoot = n;
        foreach (suffix; ["\\Genesis Art Studio"w,"\\Paint drafts"w])
        {
            foreach (c;suffix) drafts[draftRoot++] = c;
            drafts[draftRoot] = 0;
            CreateDirectoryW(drafts.ptr,null);
        }
        return true;
    }

    bool sketch()
    {
        if (desk.book.file.opened) return true;
        if (!sketchFolder()) { desk.report = "Choose File > New to set a project path."w; return false; }
        FILETIME ft;
        GetSystemTimeAsFileTime(&ft);
        const stamp = (cast(ulong)ft.dwHighDateTime<<32)|ft.dwLowDateTime;
        size_t pos = draftRoot;
        foreach (c;desk.maps ? "\\Material-"w : "\\Paint-"w) drafts[pos++] = c;
        foreach_reverse (i;0..16) drafts[pos++] = "0123456789ABCDEF"w[(stamp>>(4*i))&15];
        foreach (c;".gaspaint"w) drafts[pos++] = c;
        drafts[pos] = 0;
        const selection = desk.book.selection;
        const plane = desk.book.layer;
        const zoom = desk.book.zoom;
        const pan = desk.book.pan;
        const tool = desk.tool;
        const lit = desk.book.lit;
        const normals=desk.book.normals, repeatView=desk.book.repeatView, lighting=desk.book.lighting;
        const land=desk.book.land;
        const shape=desk.book.shape,angle=desk.book.angle,face=desk.book.face,solo=desk.book.solo,cutout=desk.book.cutout;
        const hidden = desk.book.hidden;
        const success = desk.create(drafts.ptr,desk.maps,2048,2048,null,true);
        drafts[draftRoot] = 0;
        if (success)
        {
            desk.book.selection = selection;
            desk.book.layer = plane; desk.book.lit = lit; desk.book.hidden = hidden;
            desk.book.normals=normals;desk.book.repeatView=repeatView;desk.book.lighting=lighting;
            desk.book.land=land;
            if (shape) desk.book.projectView(shape,angle);
            desk.book.face=face;desk.book.solo=solo;desk.book.cutout=cutout;
            desk.book.zoom = zoom; desk.book.pan = pan; desk.tool = tool;
            desk.layout();
        }
        return success;
    }

    bool deskPath(ref FilePath path, bool save, bool png = false, bool vector = false, bool localDraft = false,
                  bool preset = false,bool terrain=false,bool task=false)
    {
        OPENFILENAMEW dialog = void;
        (cast(ubyte*)&dialog)[0..dialog.sizeof] = 0;
        dialog.lStructSize = dialog.sizeof;
        dialog.hwndOwner = window;
        dialog.lpstrFilter = task ? "Genesis task checkpoint (*.gastask)\0*.gastask\0"w.ptr :
            terrain ? "Genesis terrain tiles (*.gastiles)\0*.gastiles\0"w.ptr :
            preset ? "Genesis paint brush (*.gasbrush)\0*.gasbrush\0"w.ptr :
            vector ? "Genesis drawing (*.genart)\0*.genart\0"w.ptr :
            png ? "PNG image (*.png)\0*.png\0"w.ptr : "Genesis paint document (*.gaspaint)\0*.gaspaint\0"w.ptr;
        dialog.lpstrFile = path.ptr;
        dialog.nMaxFile = path.length;
        dialog.lpstrDefExt = task?"gastask"w.ptr:terrain?"gastiles"w.ptr:preset ? "gasbrush"w.ptr : vector ? "genart"w.ptr : png ? "png"w.ptr : "gaspaint"w.ptr;
        dialog.lpstrTitle = task?(save?"Save full checkpoint. The task name is visible to an allowed client."w.ptr:
            "Resume a task checkpoint in a new working copy"w.ptr):terrain?(save?"Export a new terrain pack"w.ptr:"Compare terrain with this revision"w.ptr):
            preset ? (save ? "Save a new brush"w.ptr : "Open a paint brush"w.ptr) :
            vector ? "Choose an editable vector drawing to preserve"w.ptr :
            png ? (save?"Export current view to a new PNG"w.ptr:"Import PNG as an editable painting"w.ptr) :
            save ? "Choose a new painting filename"w.ptr : "Open a painting or material"w.ptr;
        if (localDraft && sketchFolder()) dialog.lpstrInitialDir = drafts.ptr;
        dialog.Flags = OFN_EXPLORER | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR | OFN_HIDEREADONLY |
                      (save ? 0 : OFN_FILEMUSTEXIST);
        return (save ? GetSaveFileNameW(&dialog) : GetOpenFileNameW(&dialog)) != 0;
    }

    bool workspaceLayout(bool save)
    {
        FilePath path=0;
        size_t used=GetEnvironmentVariableW("LOCALAPPDATA"w.ptr,path.ptr,path.length);
        if (!used || used>path.length-90) return false;
        foreach(c;"\\Genesis Art Studio"w) path[used++]=c;
        if (save) CreateDirectoryW(path.ptr,null);
        foreach(c;"\\Painting.layout"w) path[used++]=c;
        return desk.profile(path.ptr,save);
    }

    uint layoutChoices()
    {
        auto menu=CreatePopupMenu();
        if (!menu) return 0;
        scope(exit) DestroyMenu(menu);
        AppendMenuW(menu,0,DeskAction.findControl,"Find a visible control\tF6"w.ptr);
        AppendMenuW(menu,0,DeskAction.keyCursor,"Keyboard cursor\tF2"w.ptr);
        AppendMenuW(menu,0,DeskAction.full,desk.full?"Show panels\tTab"w.ptr:"Hide panels\tTab"w.ptr);
        AppendMenuW(menu,MF_SEPARATOR,0,null);
        AppendMenuW(menu,0,DeskAction.swap,desk.swap?"Dock on right"w.ptr:"Dock on left"w.ptr);
        AppendMenuW(menu,desk.width>=980?0:MF_GRAYED,DeskAction.controls,
            desk.collapsed?"Show brush shelf"w.ptr:"Hide brush shelf"w.ptr);
        foreach(i,t;["Standard dock"w,"Roomy dock"w,"Wide dock"w])
            AppendMenuW(menu,(desk.width<800?MF_GRAYED:0)|(desk.dockWidth==i?MF_CHECKED:0),211+i,t.ptr);
        AppendMenuW(menu,MF_SEPARATOR,0,null);
        AppendMenuW(menu,0,DeskAction.saveLayout,"Save layout for startup"w.ptr);
        AppendMenuW(menu,0,DeskAction.loadLayout,"Reload saved layout"w.ptr);
        AppendMenuW(menu,0,DeskAction.resetLayout,"Restore default layout"w.ptr);
        POINT pos;
        GetCursorPos(&pos);
        return cast(uint)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,pos.x,pos.y,0,window,null);
    }

    private uint paintMenu(bool preset)
    {
        auto menu = CreatePopupMenu();
        if (!menu) return 0;
        scope(exit) DestroyMenu(menu);
        if (preset)
        {
            foreach (i,name;tips) AppendMenuW(menu,i==desk.brush.tip?MF_CHECKED:0,101+i,name.ptr);
            AppendMenuW(menu,MF_SEPARATOR,0,null);
            AppendMenuW(menu,0,DeskAction.settings,"Brush settings\tP"w.ptr);
            AppendMenuW(menu,0,DeskAction.loadPreset,"Open brush…"w.ptr);
            AppendMenuW(menu,0,DeskAction.savePreset,"Save brush as…"w.ptr);
        }
        else
        {
            AppendMenuW(menu,0,DeskAction.newPage,"New 2048 × 2048\tCtrl+N"w.ptr);
            AppendMenuW(menu,0,202,"New 2400 × 3200"w.ptr);
            AppendMenuW(menu,0,203,"New 4096 × 4096"w.ptr);
            AppendMenuW(menu,0,DeskAction.open,"Open painting or material…\tCtrl+O"w.ptr);
            AppendMenuW(menu,0,201,"Open local draft…"w.ptr);
            AppendMenuW(menu,0,DeskAction.underlay,"Paint over a vector copy…"w.ptr);
            AppendMenuW(menu,0,DeskAction.loadPng,"Import PNG as painting…"w.ptr);
            AppendMenuW(menu,0,DeskAction.save,"Save as new painting…\tCtrl+S"w.ptr);
            AppendMenuW(menu,desk.book.file.opened&&desk.book.shareable?0:MF_GRAYED,
                DeskAction.saveTask,"Save task checkpoint…"w.ptr);
            AppendMenuW(menu,0,DeskAction.resumeTask,"Resume task in a new copy…"w.ptr);
            AppendMenuW(menu,0,DeskAction.png,"Export PNG…\tCtrl+E"w.ptr);
            AppendMenuW(menu,MF_SEPARATOR,0,null);
            AppendMenuW(menu,0,DeskAction.selection,"Rectangular selection\tR"w.ptr);
            AppendMenuW(menu,0,DeskAction.clearSelection,"Clear selection\tCtrl+D"w.ptr);
            AppendMenuW(menu,0,DeskAction.layers,"Layers, area and history\tL"w.ptr);
            AppendMenuW(menu,0,DeskAction.layoutMenu,"Layout and keyboard…"w.ptr);
            AppendMenuW(menu,0,DeskAction.screenMode,desk.screen ? "Exit full screen\tF11"w.ptr : "Full screen\tF11"w.ptr);
            AppendMenuW(menu,0,DeskAction.vector,"Vector studio\tCtrl+Tab"w.ptr);
        }
        POINT pt;
        GetCursorPos(&pt);
        return cast(uint)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,pt.x,pt.y,0,window,null);
    }

    void startPaintLive()
    {
        if (desk.sharing || link.active() || desk.drag != DeskAction.none) return;
        if (!desk.book.shareable)
        {
            desk.report = "Share Single and Channel, or a 3D view on a material channel."w;
            return;
        }
        auto menu = CreatePopupMenu();
        if (!menu) return;
        scope(exit) DestroyMenu(menu);
        wchar[96] taskName=0;
        if (desk.book.task.named)
        {
            size_t k;
            foreach(c;"Share task name    /    "w) taskName[k++]=c;
            foreach(c;desk.book.task.title[0..desk.book.task.titleLength]) taskName[k++]=c;
            AppendMenuW(menu,MF_DISABLED,0,taskName.ptr);
        }
        const restricted = desk.book.selection.valid(desk.book.w,desk.book.h);
        AppendMenuW(menu,MF_DISABLED,0,desk.book.solo ? "Local access to the isolated face"w.ptr :
            desk.book.projecting ? "Block projection on visible faces"w.ptr :
            desk.book.model ? "Sphere inspection only"w.ptr :
            restricted ? "Local access to the selected rectangle"w.ptr : "Local access to the full canvas"w.ptr);
        AppendMenuW(menu,0,Permission.inspect,"Allow inspection only"w.ptr);
        const canPaint=!desk.book.model || desk.book.projecting;
        if (canPaint)
        {
            AppendMenuW(menu,0,Permission.propose,"Review each proposed stroke"w.ptr);
            AppendMenuW(menu,0,Permission.live,"Allow live painting on the selected layer or map"w.ptr);
        }
        if (canPaint && desk.maps && desk.book.layer==0 && desk.book.file.image.surface.links)
        {
            AppendMenuW(menu,MF_SEPARATOR,0,null);
            foreach (i;0..6)
                if (desk.book.file.image.surface.links&(1u<<i))
                    AppendMenuW(menu,MF_DISABLED,0,dataNames[i].ptr);
            AppendMenuW(menu,0,102,"Review base color and all linked maps"w.ptr);
            AppendMenuW(menu,0,103,"Allow live painting on base color and all linked maps"w.ptr);
        }
        POINT pt;
        GetCursorPos(&pt);
        const choice=TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,pt.x,pt.y,0,window,null);
        const mode = cast(Permission)(choice>=102?choice-100:choice);
        if (mode == Permission.closed || !sketch()) return;
        if (!lastGrant) lastGrant = GetTickCount() ^ GetCurrentProcessId();
        if (!++lastGrant) ++lastGrant;
        if (!collaboration.start(desk,mode,lastGrant,choice>=102))
        {
            desk.report = "Choose a visible layer and check the lock or file status."w;
            return;
        }
        if (!link.start(desk.book.path.ptr))
        {
            collaboration.stop();
            desk.report = "Live unavailable. Check for another Studio session."w;
        }
    }

    void stopPaintLive()
    {
        if (!desk.sharing) return;
        collaboration.stop();
        link.stop();
        InvalidateRect(window,null,FALSE);
    }

    bool paintRequest(const(char)[] input, ref Writer reply)
    {
        return collaboration.request(input,reply);
    }

    void paintCommand(DeskAction op, uint arg = 0)
    {
        if (desk.drag != DeskAction.none) return;
        scope(exit) InvalidateRect(window,null,FALSE);
        if (desk.book.file.preview) { desk.resolveArea(op); return; }
        if (op == DeskAction.assistant) { startPaintLive(); return; }
        if (desk.sharing)
        {
            if (op == DeskAction.stop) stopPaintLive();
            else if (desk.proposed && op == DeskAction.compare)
            {
                desk.compareOriginal = !desk.compareOriginal; desk.repaint();
            }
            else if (op == DeskAction.accept || op == DeskAction.decline)
                collaboration.resolve(op == DeskAction.accept);
            else if (op == DeskAction.zoomIn || op == DeskAction.zoomOut || op == DeskAction.fit || op==DeskAction.reviewMap)
                desk.choose(op);
            else desk.report = "Take over to edit or change the granted scope."w;
            return;
        }
        FilePath path = 0;
        bool draft;
        int w = 2048, h = 2048;
        if (op == DeskAction.file || op == DeskAction.popup)
        {
            const id = paintMenu(op == DeskAction.popup);
            if (!id) return;
            if (id >= 101 && id < 101+tips.length) { desk.choose(DeskAction.tip,id-101); return; }
            if (id == 201) { draft = true; op = DeskAction.open; }
            else if (id == 202 || id == 203)
            {
                op = DeskAction.newPage;
                w = id == 202 ? 2400 : 4096; h = id == 202 ? 3200 : 4096;
            }
            else op = cast(DeskAction)id;
        }
        if (op==DeskAction.layoutMenu)
        {
            const id=layoutChoices();
            if (!id) return;
            if (id>=211 && id<=213) { op=DeskAction.dockSize;arg=id-211; }
            else op=cast(DeskAction)id;
        }
        switch (op)
        {
            case DeskAction.saveTask:
                if (deskPath(path,true,false,false,false,false,false,true))
                    desk.report=desk.checkpoint(path.ptr)?
                        "Checkpoint saved. Assistant can see its name after a grant."w:
                        "Use a new name, 1–64 letters A-Z, digits, spaces, - or _."w;
                break;
            case DeskAction.resumeTask:
                FilePath taskPath=0;
                if (deskPath(taskPath,false,false,false,false,false,false,true) && deskPath(path,true))
                    desk.report=desk.resumeTask(taskPath.ptr,path.ptr)?
                        "Working copy opened. Check the target before allowing access."w:
                        "Could not resume. Check the checkpoint and use a new working filename."w;
                break;
            case DeskAction.loadLayout: case DeskAction.saveLayout:
                const storing=op==DeskAction.saveLayout;
                desk.report=workspaceLayout(storing)?
                    (storing?"Layout saved for startup"w:"Layout restored"w):
                    (storing?"Could not save layout"w:"No valid saved layout"w);
                break;
            case DeskAction.revise:
                if (desk.revisionReady && deskPath(path,true)) desk.revise(path.ptr);
                break;
            case DeskAction.patch: case DeskAction.effect: case DeskAction.adjust:
            case DeskAction.editMask: case DeskAction.mixMode:
            case DeskAction.geometry:
            case DeskAction.surfaceOption: case DeskAction.linkMap: case DeskAction.linkValue:
                if (sketch()) desk.choose(op,arg);
                break;
            case DeskAction.screenMode:
                if (!monitorView(!desk.screen)) desk.report = "Windows could not change display mode."w;
                break;
            case DeskAction.savePreset: case DeskAction.loadPreset:
                const save=op==DeskAction.savePreset;
                if (deskPath(path,save,false,false,false,true))
                    desk.report=desk.preset(path.ptr,save) ? (save?"Brush saved"w:"Brush loaded"w) :
                        "Could not read the brush or create a new file."w;
                break;
            case DeskAction.figure: case DeskAction.vector:
                if (!monitorView(false)) { desk.report = "Restore the window before switching."w; break; }
                painting = false; deskSpace = false; ui.space = false;
                if (op == DeskAction.figure) command(Command.pose);
                refresh(); break;
            case DeskAction.newPage:
                if (deskPath(path,true)) desk.create(path.ptr,desk.maps,w,h);
                break;
            case DeskAction.open:
                if (deskPath(path,false,false,false,draft)) desk.open(path.ptr);
                break;
            case DeskAction.loadPng:
                FilePath inputPath=0;
                if (deskPath(inputPath,false,true) && deskPath(path,true) &&
                    !desk.fromPng(inputPath.ptr,path.ptr))
                    desk.report="Choose a PNG up to 8192 per side and an unused painting filename."w;
                break;
            case DeskAction.underlay:
                FilePath vectorPath = 0;
                if (deskPath(vectorPath,false,false,true) && deskPath(path,true) &&
                    !desk.fromVector(vectorPath.ptr,path.ptr))
                    desk.report = "Could not read the vector source or create the painting."w;
                break;
            case DeskAction.save:
                if (deskPath(path,true))
                {
                    if (!desk.book.file.opened) desk.create(path.ptr,desk.maps);
                    else if (!desk.book.file.saveCopy(path.ptr) || !desk.open(path.ptr))
                        desk.report = "Save as failed. Choose an unused filename and check space."w;
                }
                break;
            case DeskAction.saveGround: case DeskAction.checkGround:
                if (!desk.maps || !desk.book.file.opened) break;
                if (terrain.busy) {desk.report="Terrain check already running."w;break;}
                if (desk.book.w%8 || desk.book.h%8)
                {desk.report="Use material dimensions divisible by 8 for terrain."w;break;}
                const output=op==DeskAction.saveGround;
                if (deskPath(path,output,false,false,false,false,true))
                {
                    if (SetTimer(window,terrainTimer,125,null) &&
                        terrain.start(desk.book.file,desk.book.path.ptr,path.ptr,output))
                    {
                        desk.terrainBusy=true;
                        desk.report="Checking this terrain revision in the background. You can keep painting."w;
                    }
                    else
                    {
                        KillTimer(window,terrainTimer);
                        desk.report="Could not start. Check the path and use a new name for export."w;
                    }
                }
                break;
            case DeskAction.png:
                if (!desk.book.file.opened) { desk.report = "Paint a stroke before exporting."w; break; }
                if (deskPath(path,true,true))
                    desk.report = desk.book.exportPng(path.ptr) ? "PNG exported"w :
                        "Export failed. Choose an unused PNG name and check space."w;
                break;
            case DeskAction.color:
                auto request = CHOOSECOLORW(CHOOSECOLORW.sizeof,window,null,swapRedBlue(desk.brush.rgb),
                    customColors.ptr,CC_FULLOPEN | CC_RGBINIT | CC_ANYCOLOR,0,null,null);
                if (ChooseColorW(&request)) desk.brush.rgb = swapRedBlue(request.rgbResult);
                break;
            default: desk.choose(op,arg);
        }
    }

    void endPaint(bool cancel)
    {
        KillTimer(window,sprayTimer);
        desk.finish(cancel);
        keyDrag=false;
        deskPointer = 0;
        if (GetCapture() == window) ReleaseCapture();
        InvalidateRect(window,null,FALSE);
    }

    void paintDown(Point p, uint time, bool pan, uint pen = 0, float pressure = 1, uint tiltAngle=uint.max,
                   bool keyboard=false)
    {
        if (desk.drag != DeskAction.none) return;
        if (!keyboard) desk.clearKeys();
        const hit = desk.find(p);
        if (hit.action != DeskAction.none)
        {
            if (!pan && hit.action==DeskAction.navigator)
            {
                desk.navigate(p);
                InvalidateRect(window,null,FALSE);
            }
            else if (!pan) paintCommand(hit.action,hit.arg);
            return;
        }
        if (desk.sharing && !pan)
        {
            desk.report = "Use Take over or Esc to resume manual painting."w;
            InvalidateRect(window,null,FALSE);
            return;
        }
        if (!pan && desk.paper(p) && (desk.tool == DeskAction.pen || desk.tool == DeskAction.erase) &&
            !sketch()) { InvalidateRect(window,null,FALSE); return; }
        if (desk.down(p,time,pressure,pan,tiltAngle))
        {
            deskPointer = pen;
            keyDrag=keyboard;
            if (!pen && !keyboard) SetCapture(window);
            if (desk.spraying && !SetTimer(window,sprayTimer,16,null))
                desk.report="Timer unavailable. Move the airbrush to spray."w;
        }
        InvalidateRect(window,null,FALSE);
    }

    bool paintKeys(WPARAM key, bool repeat)
    {
        // Always allow Esc to stop a grant even while searching.
        if (key==VK_ESCAPE)
        {
            if (repeat) return true;
            if (desk.sharing)
            {
                if (desk.drag!=DeskAction.none) endPaint(true);
                desk.clearKeys();stopPaintLive();
            }
            else if (desk.drag!=DeskAction.none) endPaint(true);
            else if (desk.finding || desk.aiming) desk.clearKeys();
            else if (desk.book.file.preview) paintCommand(DeskAction.decline);
            else if (desk.full) paintCommand(DeskAction.full);
            else if (desk.screen) paintCommand(DeskAction.screenMode);
            else paintCommand(DeskAction.clearSelection);
            return true;
        }
        if (desk.drag==DeskAction.none && (key==VK_F6 || key==VK_F2))
        {
            if (repeat) return true;
            deskSpace=false;
            if (key==VK_F6)
            {
                if (desk.finding) desk.clearKeys();
                else desk.seekControl();
            }
            else if (desk.aiming) desk.clearKeys();
            else desk.startCursor();
            return true;
        }
        if (desk.finding)
        {
            if (key==VK_RETURN && !repeat)
            {
                const hit=desk.selectedControl();
                if (hit.action!=DeskAction.none)
                {
                    desk.clearKeys();
                    paintCommand(hit.action,hit.arg);
                }
            }
            else if (key==VK_LEFT || key==VK_UP) desk.seekControl(-1);
            else if (key==VK_RIGHT || key==VK_DOWN) desk.seekControl(1);
            else if (key==VK_TAB) desk.seekControl(GetKeyState(VK_SHIFT)<0?-1:1);
            return true;
        }
        if (!desk.aiming) return false;
        if (key==VK_RETURN)
        {
            if (!repeat)
            {
                if (keyDrag) endPaint(false);
                else paintDown(desk.cursor,GetMessageTime(),false,0,1,uint.max,true);
            }
            return true;
        }
        if (key==VK_LEFT || key==VK_RIGHT || key==VK_UP || key==VK_DOWN)
        {
            const step=GetKeyState(VK_SHIFT)<0?16:1;
            desk.stepCursor(key==VK_LEFT?-step:key==VK_RIGHT?step:0,
                            key==VK_UP?-step:key==VK_DOWN?step:0,GetMessageTime());
            if (keyDrag && desk.drag==DeskAction.none) endPaint(true);
            return true;
        }
        if (keyDrag || key==VK_SHIFT) return true;
        if (key=='B' || key=='E' || key=='I' || key=='R' || key=='H' || key==0xdb || key==0xdd)
            return false;
        desk.clearKeys();
        return false;
    }

    bool desktopEvent(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
    {
        switch (msg)
        {
            case WM_TIMER:
                if (wp!=sprayTimer) return false;
                desk.hold(GetMessageTime());
                if (!desk.spraying)
                {
                    KillTimer(window,sprayTimer);
                    if (desk.drag==DeskAction.none && !desk.proposed) endPaint(true);
                }
                else InvalidateRect(window,null,FALSE);
                return true;
            case WM_SETCURSOR:
                if (cast(HWND)wp != hwnd || cast(ushort)lp != HTCLIENT) return false;
                POINT pos;
                GetCursorPos(&pos);
                ScreenToClient(window,&pos);
                const p = Point(pos.x*96.0/dpi,pos.y*96.0/dpi);
                SetCursor(desk.find(p).action != DeskAction.none ? hand :
                    desk.paper(p) ? (deskSpace || desk.tool == DeskAction.move ? move : cross) : arrow);
                return true;
            case WM_MOUSEMOVE:
                if (!keyDrag && !deskPointer && desk.drag != DeskAction.none)
                {
                    desk.move(local(lp),GetMessageTime());
                    if (desk.drag == DeskAction.none) endPaint(true);
                    else InvalidateRect(window,null,FALSE);
                }
                return true;
            case WM_LBUTTONDOWN: case WM_MBUTTONDOWN:
                if (!deskPointer) paintDown(local(lp),GetMessageTime(),deskSpace || msg==WM_MBUTTONDOWN);
                return true;
            case WM_LBUTTONUP: case WM_MBUTTONUP:
                if (!keyDrag && !deskPointer && desk.drag != DeskAction.none)
                {
                    desk.move(local(lp),GetMessageTime());
                    endPaint(false);
                }
                return true;
            case WM_MOUSEWHEEL:
                POINT point = POINT(cast(short)lp,cast(short)(lp>>16));
                if (ScreenToClient(window,&point))
                {
                    desk.zoom(cast(short)(wp>>16)>0 ? 1.16 : 1/1.16,Point(point.x*96.0/dpi,point.y*96.0/dpi));
                    InvalidateRect(window,null,FALSE);
                }
                return true;
            case WM_KILLFOCUS: case WM_CANCELMODE: case WM_CAPTURECHANGED:
                deskSpace = false;
                if (desk.drag != DeskAction.none) endPaint(true);
                return true;
            case WM_CONTEXTMENU:
                if (!keyDrag) { desk.clearKeys(); paintCommand(DeskAction.popup); }
                return true;
            case penEnter: case penDown: case penLeave: case penUp: case penUpdate: case penCaptureChanged:
                const id = cast(uint)(wp&0xffff);
                PenPacket packet;
                Point penPoint;
                if (msg == penCaptureChanged || !readPen(id,packet) || packet.cancelled() ||
                    !packet.local(window,dpi/96.0,penPoint))
                {
                    if (deskPointer && id == deskPointer) endPaint(true);
                    return true;
                }
                if (msg == penDown && !deskPointer)
                {
                    deskPressure = packet.level();
                    paintDown(penPoint,packet.pointer.time,deskSpace,id,deskPressure/100f,
                              desk.penAngle(packet.tiltX,packet.tiltY,(packet.mask&12)==12));
                }
                else if (deskPointer == id && (msg == penUpdate || msg == penUp))
                {
                    if (packet.pointer.history > 1)
                    {
                        PenPacket[128] packets = void;
                        const n = readHistory(id,packets[]);
                        if (n > 1) foreach_reverse (ref pkt; packets[1..n])
                        {
                            Point at;
                            if (pkt.pointer.id != id || pkt.cancelled || !pkt.contact ||
                                !pkt.local(window,dpi/96.0,at)) continue;
                            deskPressure = pkt.level(deskPressure);
                            desk.move(at,pkt.pointer.time,deskPressure/100f);
                        }
                    }
                    deskPressure = packet.level(deskPressure);
                    desk.move(penPoint,packet.pointer.time,deskPressure/100f);
                    if (msg == penUp || desk.drag == DeskAction.none) endPaint(false);
                    else InvalidateRect(window,null,FALSE);
                }
                else if (msg == penLeave && id == deskPointer && !packet.contact) endPaint(true);
                return true;
            case WM_CHAR:
                if (desk.finding)
                {
                    desk.typeControl(cast(wchar)wp);
                    InvalidateRect(window,null,FALSE);
                }
                return true;
            case WM_KEYUP:
                if (wp == VK_SPACE) deskSpace = false;
                return true;
            case WM_KEYDOWN:
                if (paintKeys(wp,(lp & (1L<<30))!=0))
                {
                    InvalidateRect(window,null,FALSE);
                    return true;
                }
                if (wp == VK_SPACE) { deskSpace = true; return true; }
                if (desk.drag != DeskAction.none) return true;
                if (GetKeyState(VK_CONTROL) < 0)
                {
                    if (lp & (1L<<30)) return true;
                    switch (wp)
                    {
                        case 'Z': paintCommand(DeskAction.undo); break;
                        case 'Y': paintCommand(DeskAction.redo); break;
                        case 'N': paintCommand(DeskAction.newPage); break;
                        case 'S': paintCommand(DeskAction.save); break;
                        case 'E': paintCommand(DeskAction.png); break;
                        case 'O': paintCommand(DeskAction.open); break;
                        case 'D': paintCommand(DeskAction.clearSelection); break;
                        case VK_TAB: paintCommand(DeskAction.vector); break;
                        default: break;
                    }
                    return true;
                }
                switch (wp)
                {
                    case VK_F11: if (!(lp & (1L<<30))) paintCommand(DeskAction.screenMode); break;
                    case VK_TAB: if (!(lp & (1L<<30))) paintCommand(DeskAction.full); break;
                    case 'P': if (!(lp & (1L<<30))) paintCommand(DeskAction.settings); break;
                    case 'L': if (!(lp & (1L<<30))) paintCommand(DeskAction.layers); break;
                    case VK_RETURN: if (desk.book.file.preview && !(lp & (1L<<30))) paintCommand(DeskAction.accept); break;
                    case 'B': paintCommand(DeskAction.pen); break;
                    case 'E': paintCommand(DeskAction.erase); break;
                    case 'I': paintCommand(DeskAction.sampler); break;
                    case 'F': paintCommand(DeskAction.fit); break;
                    case 'H': paintCommand(DeskAction.move); break;
                    case 'R': paintCommand(DeskAction.selection); break;
                    case 0xdb: paintCommand(DeskAction.smaller); break;
                    case 0xdd: paintCommand(DeskAction.larger); break;
                    default: break;
                }
                return true;
            default: return false;
        }
    }

    void styleField(HWND field)
    {
        if (fieldFont) DeleteObject(fieldFont);
        fieldFont = CreateFontW(-cast(int)(14*dpi/96),0,0,0,400,0,0,0,DEFAULT_CHARSET,0,0,
                                DEFAULT_QUALITY,0,"Segoe UI"w.ptr);
        if (fieldFont) SendMessageW(field,WM_SETFONT,cast(WPARAM)fieldFont,TRUE);
        SendMessageW(field,EM_SETLIMITTEXT,nameLimit,0);
        SetFocus(field);
        SendMessageW(field,EM_SETSEL,0,-1);
    }
    Projects projects;
    Recovery recovery;
    SwatchFile personalFile;
    BrushFile brushFile;
    Link link;

    bool choosingNode, choosingFolder;
    bool occupied() { return held || choosingNode || choosingFolder || nameBox !is null || ui.mirroring; }

    bool firstFollow;

    void followLive()
    {
        if (!ui.following || occupied() || searchBox || ui.region.active || ui.preview ||
            ui.picking() || ui.editor.busy() || ui.editor.plotting()) return;
        ui.syncPage();
        if (link.session.lastEdit.follow(ui.view,firstFollow))
        {
            firstFollow = false;
            ui.report = "Following Live edits   /   Ctrl + F6 to stop"w;
        }
    }

    void watch()
    {
        if (!link.active()) return;
        const old = link.session.disk;
        if (link.session.checkFile(projects.path.ptr,projects.baseline,ui.editor,occupied() || ui.pose.editing))
        {
            ui.dropper.clear();
            ui.report = "Live update from the drawing file"w;
            followLive();
        }
        else if (old != link.session.disk)
        {
            if (link.session.disk == Disk.waiting) ui.report = "File changed. Save a copy or reopen to resolve."w;
            else if (link.session.disk == Disk.locked) ui.report = "File changed a locked part. Save a copy or reopen."w;
            else if (link.session.disk == Disk.memory) ui.report = "Low memory. File update paused. Reopen when ready."w;
            else if (link.session.disk == Disk.pageMismatch) ui.report = "Canvas size differs. Save a copy or reopen the file."w;
            else if (link.session.disk == Disk.invalid) ui.report = "Incomplete file. Keeping the last valid drawing."w;
            else if (link.session.disk == Disk.missing) ui.report = "Waiting for a readable drawing file"w;
            else if (old != Disk.refreshed) ui.report = null;
        }
    }

    void toggleLive()
    {
        if (link.active())
        {
            link.stop();
            ui.report = "Live edits off"w;
            return;
        }
        if ((!projects.named() || ui.editor.dirty()) && !projects.save(window,ui.editor,false)) return;
        if (!link.start(projects.path.ptr))
        {
            MessageBoxW(window,"Cannot start Live. Check the drawing folder and close any other active Live link."w.ptr,
                        appName.ptr,MB_OK | MB_ICONWARNING);
            return;
        }
        ui.report = "Live on. Drawing edits save automatically."w;
        watch();
    }

    bool showLiveExpression(const(uint)[] ids)
    {
        if (occupied() || searchBox || !ui.canShowExpression()) return false;
        auto drawing = projects.proposedExpression(ui.editor,ids);
        if (!ui.compareDrawing(drawing,"Live proposal"w,true)) return false;
        // Paint before the link acknowledges the proposal. This is not a saved edit.
        refresh();
        UpdateWindow(window);
        return true;
    }

    void liveEvent(bool file)
    {
        if (painting)
        {
            if (file) link.rearm();
            else
            {
                const applied = link.step(null,projects.baseline,ui.editor,false,null,&paintRequest);
                InvalidateRect(window,null,FALSE);
                if (applied)
                {
                    UpdateWindow(window);
                    link.acknowledge();
                }
            }
            if (!link.active()) stopPaintLive();
            return;
        }
        if (file)
        {
            if (link.rearm()) watch();
            else ui.report = "Live stopped. Check the drawing folder."w;
        }
        else
        {
            link.session.guides = GuideState(ui.figures,ui.landmarks,ui.showFigureGuides(),ui.showLandmarks(),
                                            ui.face,ui.showFace());
            link.session.pose = &ui.pose;
            const previousPose = ui.pose.revision;
            const previousProposal = link.session.proposalId;
            const accepted = link.step(projects.path.ptr,projects.baseline,ui.editor,occupied(),&showLiveExpression);
            if (accepted && previousPose != ui.pose.revision)
            {
                ui.report = "Live pose updated   /   Ctrl + Z to undo   /   Ctrl + F8 to save guides"w;
                refresh();
                UpdateWindow(window);
                link.acknowledge();
                return;
            }
            if (accepted)
            {
                ui.dropper.clear();
                ui.report = link.session.lastEdit.available(ui.editor.layers.page) ?
                    "Live edit saved   /   Ctrl + Shift + F to frame"w : "Live edit saved"w;
                followLive();
                refresh();
                UpdateWindow(window);
                link.acknowledge();
                return;
            }
            if (!link.active()) ui.report = "Live disconnected. Press Ctrl + L to reconnect."w;
            else if (previousProposal == link.session.proposalId) return;
            else if (link.session.proposalId)
            {
                link.session.proposalShown = !searchBox && !occupied() &&
                    ui.compareCorrection(&link.session.proposed,link.session.proposalId,link.session.proposalRegion());
                if (!link.session.proposalShown) ui.report = "Proposal ready for Live review"w;
            }
            else ui.report = "Proposal discarded"w;
        }
        refresh();
        UpdateWindow(window);
    }
    Renderer renderer;
    Workspace ui;
    Pixels pixels;
    uint dpi = 96;
    uint held;
    uint activePen;
    ubyte penLevel = 100;
    View beforeDrag;
    HCURSOR arrow, hand, move, cross, slider;
    bool tracking;
    uint[16] customColors = 0xffffff;

    void beginSearch()
    {
        if (searchBox) return;
        ui.space = false;
        ui.showList(true);
        const b = ui.button(Action.search);
        const ratio = ui.view.pixelRatio;
        searchBox = CreateWindowExW(0,"EDIT"w.ptr,ui.list.filter.ptr,
            WS_VISIBLE | WS_CHILD | ES_AUTOHSCROLL,
            cast(int)((b.left+34)*ratio),cast(int)(((b.top+b.bottom-23)/2)*ratio),
            cast(int)((ui.list.tight(ui.view.height) ? 50 : ObjectList.width-104)*ratio),cast(int)(23*ratio),
            window,null,GetModuleHandleW(null),null);
        if (!searchBox) return;
        ui.list.typing = true;
        styleField(searchBox);
        refresh();
    }

    void updateSearch()
    {
        ObjectName value = 0;
        const n = GetWindowTextW(searchBox,value.ptr,value.length);
        ui.list.setQuery(value[0..n]);
        refresh();
    }

    void finishSearch(bool clear = false, bool choose = false)
    {
        if (!searchBox) return;
        auto child = searchBox;
        searchBox = null;
        ui.list.typing = false;
        DestroyWindow(child);
        if (clear) ui.list.reset();
        else if (choose && ui.list.count)
            ui.list.choose(ui.editor,ui.list.indices[0]);
        SetFocus(window);
        refresh();
    }

    bool namingGroup, namingLayer, namingFolder;
    int namingBrush = -1;

    bool finishBrushName(const(wchar)[] name)
    {
        import studio.curves : validName;
        if (namingBrush < 0 || namingBrush >= brushCount || (name.length && !validName(name))) return false;
        auto next = ui.editor.brushes;
        auto b = &next.slots[namingBrush];
        b.title[] = 0;
        b.title[0..name.length] = name;
        if (next == ui.editor.brushes) return true;
        if (!brushFile.save(next)) return false;
        ui.editor.brushes = next;
        if (link.active()) link.session.advance();
        return true;
    }

    void expressionFile(bool save)
    {
        if (occupied() || ui.editor.busy() || ui.editor.plotting() || ui.region.active || ui.preview || ui.picking())
            return;
        choosingFolder = true;
        scope(exit) choosingFolder = false;
        ui.report = variantFile(window,save,projects.path.ptr,ui.editor);
        ui.list.reset();
    }

    void mixExpression()
    {
        if (occupied() || ui.editor.busy() || ui.editor.plotting() || ui.region.active || ui.preview || ui.picking())
            return;
        choosingFolder = true;
        scope(exit) choosingFolder = false;
        VariantPreset proposal;
        ui.report = combineVariants(window,ui.editor,ui.canShowExpression(),proposal);
        if (proposal.count)
        {
            if (!ui.canShowExpression())
            {
                ui.report = "Close the comparison or widen Studio to compare"w;
                return;
            }
            auto drawing = projects.proposedExpression(ui.editor,proposal.choices());
            if (!ui.compareDrawing(drawing,"New expression"w,true))
                ui.report = "Cannot compare these choices   /   Check the folders and locks"w;
        }
        else if (ui.report.length) ui.list.reset();
    }

    void folderMenu()
    {
        auto menu = CreatePopupMenu();
        if (!menu) return;
        scope(exit) DestroyMenu(menu);
        enum Choice { cancel, create, above, below, rename, toggle, unfile, dissolve, eye, raise, lower, duplicateFolder, showOnly, previousVariant, nextVariant, combine, saveLook, loadLook, compareLook, useLook, saveComparedLook }
        const rank = ui.editor.folderOwner();
        const owner = &ui.editor.layers.rows[rank];
        const id = owner.id;
        if (!owner.folder[0])
            AppendMenuW(menu,0,Choice.create,"&New folder from layer…"w.ptr);
        else
        {
            AppendMenuW(menu,0,Choice.toggle,owner.collapsed ? "&Expand folder"w.ptr : "&Collapse folder"w.ptr);
            AppendMenuW(menu,0,Choice.eye,owner.folderHidden ? "&Show folder"w.ptr : "&Hide folder"w.ptr);
            const variant = ui.editor.layers.variantStatus(id,ui.editor.scene());
            AppendMenuW(menu,variant == Placement.ready ? 0 : variant == Placement.unchanged ?
                        MF_GRAYED | MF_CHECKED : MF_GRAYED,Choice.showOnly,"Show only this &variant"w.ptr);
            uint target;
            const canStep = ui.editor.layers.adjacentVariant(id,false,ui.editor.scene(),target) == Placement.ready;
            AppendMenuW(menu,canStep ? 0 : MF_GRAYED,Choice.previousVariant,"Previous variant\tCtrl+Page Up"w.ptr);
            AppendMenuW(menu,canStep ? 0 : MF_GRAYED,Choice.nextVariant,"Next variant\tCtrl+Page Down"w.ptr);
            AppendMenuW(menu,MF_SEPARATOR,0,null);
            AppendMenuW(menu,ui.editor.copyStatus(true) == CopyStatus.ready ? 0 : MF_GRAYED,
                        Choice.duplicateFolder,"Du&plicate folder"w.ptr);
            AppendMenuW(menu,ui.editor.canArrange(LayerOp.raiseFolder) ? 0 : MF_GRAYED,Choice.raise,"Ra&ise folder"w.ptr);
            AppendMenuW(menu,ui.editor.canArrange(LayerOp.lowerFolder) ? 0 : MF_GRAYED,Choice.lower,"Lo&wer folder"w.ptr);
            AppendMenuW(menu,MF_SEPARATOR,0,null);
            AppendMenuW(menu,ui.editor.folderNeighbor(true) < 0 ? MF_GRAYED : 0,Choice.above,"Include layer &above"w.ptr);
            AppendMenuW(menu,ui.editor.folderNeighbor(false) < 0 ? MF_GRAYED : 0,Choice.below,"Include layer &below"w.ptr);
            auto trial = ui.editor.layers;
            const canRemove = trial.edit(null,LayerOp.unfile,id,ObjectName.init);
            trial = ui.editor.layers;
            const canEdit = trial.edit(null,LayerOp.dissolve,id,ObjectName.init);
            AppendMenuW(menu,canRemove ? 0 : MF_GRAYED,Choice.unfile,"Remove &layer from folder"w.ptr);
            AppendMenuW(menu,MF_SEPARATOR,0,null);
            AppendMenuW(menu,canEdit ? 0 : MF_GRAYED,Choice.rename,"&Rename folder…"w.ptr);
            AppendMenuW(menu,canEdit ? 0 : MF_GRAYED,Choice.dissolve,"&Dissolve folder"w.ptr);
        }
        AppendMenuW(menu,MF_SEPARATOR,0,null);
        AppendMenuW(menu,0,Choice.combine,"Combine variants…\tCtrl+Shift+M"w.ptr);
        AppendMenuW(menu,0,Choice.compareLook,"Compare saved expression…"w.ptr);
        if (ui.expressionReference)
        {
            AppendMenuW(menu,0,Choice.useLook,"Apply compared expression"w.ptr);
            AppendMenuW(menu,0,Choice.saveComparedLook,"Save compared expression as…"w.ptr);
        }
        AppendMenuW(menu,0,Choice.saveLook,"Save shown variants as…"w.ptr);
        AppendMenuW(menu,0,Choice.loadLook,"Apply saved expression…\tCtrl+M"w.ptr);
        const b = ui.button(Action.folders);
        auto p = POINT(cast(int)(b.right*dpi/96),cast(int)((b.bottom+4)*dpi/96));
        ClientToScreen(window,&p);
        choosingFolder = true;
        const choice = cast(Choice)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTALIGN,p.x,p.y,0,window,null);
        choosingFolder = false;
        final switch (choice)
        {
            case Choice.cancel: return;
            case Choice.create: case Choice.rename: beginRename(false,false,true); return;
            case Choice.above: case Choice.below: ui.editor.includeNeighbor(choice == Choice.above); break;
            case Choice.eye: ui.editor.toggleFolderEye(rank); break;
            case Choice.combine: mixExpression(); return;
            case Choice.compareLook: command(Command.compareLook); return;
            case Choice.useLook: command(Command.useLook); return;
            case Choice.saveComparedLook: command(Command.saveComparedLook); return;
            case Choice.saveLook: case Choice.loadLook: expressionFile(choice == Choice.saveLook); return;
            case Choice.previousVariant: case Choice.nextVariant:
                ui.stepVariant(choice == Choice.previousVariant);
                return;
            case Choice.showOnly:
                if (ui.editor.changeLayer(LayerOp.showOnly,id))
                    ui.report = "Variant shown   /   Ctrl + Z to restore the previous layers"w;
                break;
            case Choice.duplicateFolder: ui.editor.duplicateLayer(true); break;
            case Choice.raise: case Choice.lower: ui.editor.moveActiveFolder(choice == Choice.raise); break;
            case Choice.unfile: ui.editor.changeLayer(LayerOp.unfile,id); break;
            case Choice.dissolve: ui.editor.changeLayer(LayerOp.dissolve,id); break;
            case Choice.toggle: ui.editor.changeLayer(owner.collapsed ? LayerOp.expand : LayerOp.collapse,id); break;
        }
        ui.list.reset();
    }

    bool finishFolderName(const(wchar)[] name)
    {
        const owner = &ui.editor.layers.rows[ui.editor.folderOwner()];
        if (!name.length) return false;
        const value = layerName(name);
        if (owner.folder[0] && owner.folder == value) return true;
        if (ui.editor.layers.folderIndex(value) >= 0) return false;
        return ui.editor.changeLayer(owner.folder[0] ? LayerOp.renameFolder : LayerOp.folder,owner.id,name);
    }

    void beginRename(bool group = false, bool layer = false, bool folder = false, int slot = -1)
    {
        if (nameBox || ui.editor.plotting() || ui.editor.busy()) return;
        if (slot >= 0 ? slot >= brushCount : folder ? !ui.enabled(Action.folders) : layer ? !ui.enabled(Action.layerRename) :
            (!group && ui.editor.multiple()) || ui.editor.selected < 0 || ui.editor.protectedSelection()) return;
        namingGroup = group;
        namingLayer = layer;
        namingFolder = folder;
        ObjectName value = 0;
        if (group)
        {
            value = suggestGroup(ui.editor.strokes[0..ui.editor.count],ui.editor.selectedMask());
            ui.showList(true);
            ui.list.showGroups(true);
            ui.list.reset();
        }
        if (folder)
        {
            const owner = &ui.editor.layers.rows[ui.editor.folderOwner()];
            value = owner.folder[0] ? owner.folder : owner.name;
        }
        else if (layer) value = ui.editor.layers.rows[ui.editor.layers.find(ui.editor.activeLayer)].name;
        else if (slot >= 0) value = ui.editor.brushes.slots[slot].title;
        else if (!group) value = ui.editor.strokes[ui.editor.selected].name;
        const left = ui.windowWidth >= 980 ? 417 : 56;
        const width = ui.windowWidth >= 980 ? ui.button(Action.undo).left-12-left : ui.windowWidth-80;
        nameBox = CreateWindowExW(WS_EX_CLIENTEDGE,"EDIT"w.ptr,value.ptr,
            WS_VISIBLE | WS_CHILD | ES_AUTOHSCROLL,
            cast(int)(left*dpi/96),14*dpi/96,cast(int)(width*dpi/96),34*dpi/96,
            window,null,GetModuleHandleW(null),null);
        if (!nameBox) return;
        styleField(nameBox);
        namingBrush = slot;
        ui.report = slot >= 0 ? "Name the brush. Enter saves. Esc cancels."w :
            folder ? "Name the folder. Enter applies. Esc cancels."w :
            layer ? "Name the layer. Enter applies. Esc cancels."w : group ? "Name the group. Enter applies. Esc cancels."w :
            "Enter to rename   /   Escape to cancel"w;
        refresh();
    }

    bool finishRename(bool cancel)
    {
        if (!nameBox) return true;
        if (!cancel)
        {
            ObjectName name = 0;
            const n = GetWindowTextW(nameBox,name.ptr,name.length);
            const ok = namingBrush >= 0 ? finishBrushName(name[0..n]) : namingFolder ? finishFolderName(name[0..n]) : namingLayer ?
                (name == ui.editor.layers.rows[ui.editor.layers.find(ui.editor.activeLayer)].name ||
                 ui.editor.changeLayer(LayerOp.rename,ui.editor.activeLayer,name[0..n])) :
                namingGroup ? n > 0 && ui.editor.setGroup(name[0..n]) : ui.editor.rename(name[0..n]);
            if ((namingFolder || namingLayer) && ok) ui.list.reset();
            if (!ok)
            {
                MessageBoxW(window,namingBrush >= 0 ? "Check the brush name and that the library is writable and current."w.ptr :
                            namingFolder ? "Use a unique folder name without quotes or leading or trailing spaces."w.ptr :
                            namingLayer ? "Use a unique layer name without quotes or leading or trailing spaces."w.ptr :
                            "Enter a name without double quotes or spaces at the beginning or end."w.ptr,
                            appName.ptr,MB_OK | MB_ICONWARNING);
                SetFocus(nameBox);
                return false;
            }
        }
        DestroyWindow(nameBox);
        nameBox = null;
        namingGroup = namingLayer = namingFolder = false;
        namingBrush = -1;
        ui.report = null;
        SetFocus(window);
        refresh();
        return true;
    }

    void drawingActions()
    {
        if (occupied() || searchBox || ui.pose.editing || ui.region.active || ui.preview || ui.picking() || ui.space) return;
        // Pause Live writes while the menu refers to this selection.
        choosingNode = true;
        scope(exit) choosingNode = false;
        const choices = ui.drawingChoices();
        const point = ui.inside ? ui.pointer : Point(12,48);
        const item = drawingMenu(window,ui.view.clientPixel(point.x),ui.view.clientPixel(point.y),choices);
        if (item == DrawingAction.shortcuts) drawingShortcuts(window);
        else if (choices.ready && (item == DrawingAction.insertPaths ||
                 (item == DrawingAction.insertHere && choices.onPage)))
        {
            ui.focus = Action.none;
            ui.report = projects.insertPaths(window,ui.editor,item == DrawingAction.insertHere,choices.documentPoint);
            if (ui.list.opened) ui.list.sync(ui.editor,ui.view.height,true);
        }
        else if ((item == DrawingAction.exportPathsPng || item == DrawingAction.exportPathsSvg) &&
                 choices.selection && ui.canAlign())
            ui.report = projects.exportPaths(window,ui.editor,item == DrawingAction.exportPathsSvg);
        else if (item == DrawingAction.savePaths && choices.selection && ui.canAlign())
            ui.report = projects.savePaths(window,ui.editor);
        else if (item == DrawingAction.position && choices.selection && ui.canAlign())
        {
            ui.focus = Action.none;
            ui.report = positionSelection(window,ui.editor);
        }
        else if (item == DrawingAction.customRepeat && choices.selection && ui.canAlign())
        {
            ui.focus = Action.none;
            ui.report = customRepeat(window,ui.editor,ui.view.fixedGrid);
            if (ui.list.opened) ui.list.sync(ui.editor,ui.view.height,true);
        }
        else if (item != DrawingAction.none)
        {
            ui.focus = Action.none;
            ui.runDrawingAction(item,choices);
        }
        setCursor();
        refresh();
    }

    void command(Command op)
    {
        if (op == Command.paintDesktop) { showPaint(); return; }
        ui.dropper.clear();
        ui.focus = Action.none;
        ui.space = false;
        const(wchar)[] pngReport;
        const generation = projects.pathGeneration;
        scope(exit) if (link.active() && generation != projects.pathGeneration && op != Command.live)
        {
            link.stop();
            refresh();
        }
        if (op == Command.drawingActions) { drawingActions(); return; }
        if (op == Command.pngRegion && !ui.region.active)
        {
            ui.beginRegion();
            setCursor();
        }
        else if (op == Command.recover)
        {
            if (projects.recover(window,ui.editor,recovery))
            {
                link.stop();
                ui.resetDrawingView();
                ui.channel = ui.editor.plotting() ? Channel.fill : Channel.stroke;
                ui.report = ui.editor.plotting() ? "Draft recovered. Continue the path or press Escape."w :
                    "Draft recovered. Save to choose a new file."w;
            }
        }
        else if (op == Command.transformBox) ui.transformSelection(Action.transformBox);
        else if (op == Command.selectionSize)
        {
            if (occupied() || !ui.canAlign()) ui.report = "Select editable paths to resize"w;
            else
            {
                choosingNode = true;
                ui.report = sizeSelection(window,ui.editor);
                choosingNode = false;
            }
        }
        else if (op == Command.followLive)
        {
            if (!link.active()) ui.report = "Enable Live with Ctrl + L first"w;
            else
            {
                ui.following = !ui.following;
                firstFollow = ui.following;
                ui.report = ui.following ? "Following the next Live edit   /   Ctrl + F6 to stop"w :
                    "Follow off. Live edits still save automatically."w;
            }
        }
        else if (op == Command.frameLive)
        {
            if (!link.active()) ui.report = "Enable Live with Ctrl + L first"w;
            else if (!occupied() && !ui.region.active && !ui.preview && !ui.editor.busy())
            {
                ui.report = link.session.lastEdit.frame(ui.view) ?
                    "Last Live edit   /   F fits the page"w : "No visible Live edit to frame"w;
            }
        }
        else if (op == Command.sameColor) ui.selectMatchingColor();
        else if (op == Command.replaceColor)
        {
            if (occupied() || ui.preview || ui.region.active ||
                !replacePaint(window,ui.editor,ui.editor.editingGradient() ? Channel.fill : ui.channel,
                              ui.replacementSource(),customColors.ptr))
                ui.report = "Select visible, unlocked artwork outside masks"w;
        }
        else if (op == Command.parts || op == Command.importStack)
        {
            if (occupied() || ui.preview || ui.region.active) return;
            ui.report = op == Command.parts ? attachedParts(window,ui.editor) : projects.importStack(window,ui.editor);
            ui.list.reset();
        }
        else if (op == Command.lighting)
        {
            if (occupied() || ui.preview || ui.region.active || !adjustLighting(window,ui.editor))
                ui.report = "Select visible, unlocked filled shapes outside masks"w;
        }
        else if (op == Command.tone || op == Command.hue || op == Command.saturation)
        {
            if (!adjustColors(window,ui.editor,op))
                ui.report = "Select visible, unlocked artwork outside masks"w;
        }
        else if (op == Command.matchShading) ui.matchShading();
        else if (op == Command.reverseShading) ui.reverseShading();
        else if (op == Command.preview) ui.togglePreview();
        else if (op == Command.transparency) ui.toggleTransparency();
        else if (op == Command.grayscale) ui.toggleGrayscale();
        else if (op == Command.navigator) ui.toggleNavigator();
        else if (op == Command.compareViews) ui.toggleReference();
        else if (op == Command.compareValues) ui.toggleReference(true);
        else if (op == Command.selectReview) ui.selectReviewed();
        else if (op == Command.restorePaths) ui.restoreSelectedPaths();
        else if (op == Command.nextChange || op == Command.previousChange)
            ui.stepChange(op == Command.previousChange);
        else if (op == Command.pngComparison)
        {
            if (occupied() || !ui.savedReference || !ui.canCompareDrawing()) return;
            choosingFolder = true;
            scope(exit) choosingFolder = false;
            ui.report = projects.exportComparison(window,ui.savedReference);
        }
        else if (op == Command.compareLook || op == Command.useLook || op == Command.saveComparedLook)
        {
            if (occupied() || ui.editor.plotting() || !ui.canCompareDrawing()) return;
            choosingFolder = true;
            scope(exit) choosingFolder = false;
            if (op == Command.compareLook)
            {
                auto drawing = projects.openExpression(window,ui.editor,ui.report);
                if (drawing) ui.compareDrawing(drawing,projects.referenceName(),true);
            }
            else if (op == Command.saveComparedLook)
            {
                if (ui.expressionReference && ui.showReference())
                    ui.report = projects.saveComparedExpression(window,ui.editor);
            }
            else if (ui.expressionReference && ui.showReference())
            {
                ui.report = projects.applyExpression(ui.editor);
                ui.list.reset();
            }
        }
        else if (op == Command.compareDrawing)
        {
            if (ui.savedReference)
            {
                const discard = ui.correctionId != 0;
                ui.closeDrawingReference();
                if (discard) ui.report = "Proposal discarded"w;
            }
            else if (ui.canCompareDrawing())
            {
                auto drawing = projects.openReference(window);
                if (drawing) ui.compareDrawing(drawing,projects.referenceName());
            }
        }
        else if (op == Command.chooseReference)
        {
            if (ui.enabled(Action.reference) && !ui.wholeReference())
            {
                const b = ui.button(Action.reference);
                const index = referenceMenu(window,cast(int)(b.left*dpi/96),cast(int)((b.bottom+4)*dpi/96),
                                            ui.figures.columns,ui.workingColumn(),ui.pinnedReference);
                if (index >= -1) ui.chooseReference(index);
            }
            else ui.report = "Open Compare columns with F11 first"w;
        }
        else if (op == Command.nextView || op == Command.previousView)
            ui.visitColumn(-1,op == Command.previousView);
        else if (op == Command.copyView)
        {
            const from = ui.copySource();
            if (ui.figures.columns < 2) ui.report = "Choose two or more views with Shift + F7"w;
            else if (occupied() || from < 0) ui.report = "Select editable paths within one view"w;
            else
            {
                const b = ui.button(Action.file);
                choosingNode = true;
                const to = columnMenu(window,cast(int)(b.left*dpi/96),cast(int)((b.bottom+4)*dpi/96),
                                      ui.figures.columns,from,true);
                choosingNode = false;
                if (to >= 0) ui.copyToView(to);
            }
        }
        else if (op == Command.alignObjects)
        {
            if (occupied() || !ui.canAlign() || !ui.editor.multiple())
                ui.report = "Select two or more editable objects to align"w;
            else
            {
                const b = ui.button(Action.file);
                choosingNode = true;
                ObjectSpacing spacing;
                SizeMatch sizing;
                const target = objectAlignmentMenu(window,cast(int)(b.left*dpi/96),cast(int)((b.bottom+4)*dpi/96),
                    ui.editor.strokes[ui.editor.selected],ui.editor.selectionCount(),spacing,sizing);
                choosingNode = false;
                if (sizing) ui.matchSize(sizing);
                else if (spacing) ui.distribute(spacing);
                else if (target) ui.alignToPrimary(target);
            }
        }
        else if (op == Command.alignGuide)
        {
            if (occupied() || !ui.canAlign()) ui.report = "Select editable objects to align"w;
            else
            {
                const b = ui.button(Action.file);
                choosingNode = true;
                const target = alignmentMenu(window,cast(int)(b.left*dpi/96),cast(int)((b.bottom+4)*dpi/96),
                                             ui.figures.columns);
                choosingNode = false;
                if (target) ui.alignToGuide(target);
            }
        }
        else if (op == Command.matchPointers) ui.toggleMatches();
        else if (op == Command.figures) ui.showFigures(!ui.figuresVisible);
        else if (op == Command.pose)
        {
            if (occupied() || !ui.startPose()) ui.report = "Finish the current edit before posing"w;
            setCursor();
        }
        else if (op == Command.landmarks) ui.displayLandmarks(!ui.showLandmarks());
        else if (op == Command.face) ui.displayFace(!ui.showFace());
        else if (op == Command.faceLevels)
        {
            if (chooseLandmarks(window,ui.face)) ui.displayFace(true);
        }
        else if (op == Command.levels)
        {
            if (chooseLandmarks(window,ui.landmarks)) ui.displayLandmarks(true);
        }
        else if (op == Command.viewSet || op == Command.planeSet)
        {
            const layout = GuideLayout(ui.figures,ui.landmarks,ui.landmarksVisible,ui.face,ui.faceVisible);
            if (projects.exportViews(window,ui.editor,layout,op == Command.planeSet))
                ui.report = op == Command.planeSet ? "3D planes and textures exported to ZIP"w :
                    "Exported transparent views and guides to ZIP"w;
        }
        else if (op == Command.loadGuides || op == Command.saveGuides)
        {
            auto layout = GuideLayout(ui.figures,ui.landmarks,ui.landmarksVisible,ui.face,ui.faceVisible);
            if (ui.pose.visible) layout.pose = ui.pose.pose;
            if (chooseLayout(window,op,projects.path.ptr,layout))
            {
                if (op == Command.loadGuides)
                {
                    ui.figures = layout.figures;
                    ui.syncReference();
                    ui.landmarks = layout.landmarks;
                    ui.landmarksVisible = layout.showMarks;
                    ui.face = layout.face;
                    ui.faceVisible = layout.showFace;
                    ui.pose.load(layout.pose);
                    ui.showFigures(true);
                    ui.report = layout.pose.present ? "Pose loaded   /   Ctrl + Shift + F9 to edit"w :
                        "Figure layout loaded   /   F7 to hide"w;
                }
                else ui.report = "Figure layout saved   /   Ctrl + F7 to open"w;
            }
        }
        else if (op == Command.proportions)
        {
            if (chooseFigures(window,ui.figures))
            {
                ui.syncReference();
                ui.showFigures(true);
            }
        }
        else if (op == Command.retry)
        {
            recovery.sync(ui.editor,projects.path.ptr,true);
            if (!recovery.failed) ui.report = "Recovery copy updated"w;
        }
        else if (op == Command.objects) ui.showList(!ui.list.opened);
        else if (op == Command.search) beginSearch();
        else if (op == Command.live) toggleLive();
        else if (op == Command.rename) beginRename();
        else if (projects.execute(window,ui.editor,op,pngReport,ui.region.bounds,ui.region.scale,ui.framedColumn()))
        {
            if (op == Command.pngRegion) ui.regionExported();
            if (newCanvas(op) || op == Command.open || generation != projects.pathGeneration) link.stop();
            if (op == Command.save && link.active())
            {
                link.session.advance();
                link.session.disk = Disk.current;
            }
            if (newCanvas(op) || op == Command.open)
            {
                ui.resetDrawingView();
                ui.channel = Channel.stroke;
            }
            ui.report = op == Command.svg ? "SVG exported"w :
                        pngReport.length ? pngReport :
                        op == Command.saveCopy ? (ui.editor.dirty() ? "Copy saved   /   Current changes still unsaved"w :
                            "Copy saved   /   Current drawing stays open"w) :
                        op == Command.save || op == Command.saveAs ? "Drawing saved"w : null;
        }
        refresh();
    }

    void brushSlot(Action action)
    {
        const slot = cast(int)action-Action.brush0;
        const control = GetKeyState(VK_CONTROL) < 0;
        if (GetKeyState(VK_SHIFT) < 0)
        {
            auto next = ui.editor.brushes;
            if (control) next.slots[slot] = starterBrushes.slots[slot];
            else if (!ui.editor.captureBrush(next.slots[slot]))
            {
                ui.paletteNotice = "Use Pencil or select a curve"w;
                return;
            }
            if (!control) next.slots[slot].title = ui.editor.brushes.slots[slot].title;
            if (!brushFile.save(next))
            {
                ui.paletteNotice = "Save failed. Reopen Studio."w;
                return;
            }
            ui.editor.brushes = next;
            if (link.active()) link.session.advance();
            ui.paletteNotice = control ? "Starter brush restored"w : "Brush saved"w;
        }
        else if (control)
        {
            ui.paletteNotice = ui.editor.applyBrush(slot) ? "Brush applied   /   Ctrl + Z to undo"w :
                "Select one editable curve"w;
        }
        else ui.activate(action);
    }

    void storeSlot(Action action)
    {
        auto next = ui.editor.personal;
        const gradient = action >= Action.ramp0 && action <= Action.ramp5;
        if (gradient)
        {
            if (!ui.editor.canGradient() ||
                !next.ramps[cast(int)action-Action.ramp0].capture(ui.editor.strokes[ui.editor.selected]))
            {
                ui.paletteNotice = "Select a shape with a gradient first"w;
                return;
            }
        }
        else next.colors[cast(int)action-Action.color0] = ui.currentColor();
        if (!personalFile.save(next))
        {
            ui.paletteNotice = "Palette save failed. Check the file."w;
            return;
        }
        ui.editor.personal = next;
        // A palette inspection used by an assistant may now be stale.
        if (link.active()) link.session.advance();
        ui.paletteNotice = gradient ? "Gradient saved to Personal"w : "Color saved to Personal"w;
    }

    void togglePick()
    {
        const paper = GetKeyState(VK_SHIFT) < 0;
        ui.focus = Action.none;
        ui.report = null;
        if (!ui.enabled(Action.eyedropper))
            ui.report = "Choose one editable target and finish any path"w;
        else if (ui.picking() && ui.dropper.paper() == paper) ui.dropper.clear();
        else if (!ui.dropper.prepare(&renderPixels,ui.editor.strokes[0..ui.editor.count],paper,ui.editor.layers.page))
            ui.report = "Could not render the drawing for sampling"w;
        setCursor();
        refresh();
    }

    void chooseRegionColumn()
    {
        if (held || !ui.enabled(Action.regionColumn)) return;
        ui.space = false;
        const page = ui.view.page;
        const b = ui.button(Action.regionColumn);
        const index = columnMenu(window,cast(int)(b.left*dpi/96),cast(int)((b.bottom+4)*dpi/96),
                                 ui.figures.columns,ui.framedColumn());
        if (index >= 0) ui.frameColumn(page,index);
        refresh();
    }

    void editRegionSize()
    {
        if (held || !ui.enabled(Action.regionSize)) return;
        ui.space = false;
        const frame = ui.region.bounds;
        const page = ui.view.page;
        auto scale = ui.region.scale;
        if (chooseRegionSize(window,page,frame,scale) && ui.region.active && ui.view.page == page &&
            ui.editor.layers.page == page && ui.region.bounds == frame) ui.region.scale = scale;
        refresh();
    }

    void editRegionBounds()
    {
        if (!ui.region.active || held) return;
        ui.space = false;
        const page = ui.view.page;
        auto frame = ui.initialBounds();
        if (chooseRegionBounds(window,page,frame)) ui.applyBounds(page,frame);
        refresh();
    }

    void activate(Action action)
    {
        if (!ui.enabled(action)) return;
        if (action == Action.cancelRegion) { cancelRegion(); return; }
        if (action == Action.exportRegion) { command(Command.pngRegion); return; }
        if (action == Action.regionBounds) { editRegionBounds(); return; }
        if (action == Action.regionSize) { editRegionSize(); return; }
        if (action == Action.regionColumn) { chooseRegionColumn(); return; }
        if (action == Action.eyedropper) { togglePick(); return; }
        ui.dropper.clear();
        if (action >= Action.brush0 && action <= Action.brush5) brushSlot(action);
        else if (action == Action.steady && GetKeyState(VK_SHIFT) < 0) ui.editor.cycleStabilizer(true);
        else if (action == Action.pressure && GetKeyState(VK_SHIFT) < 0) ui.nextInk();
        else if (ui.libraryOpen && !ui.showingBrushes && ui.pageIndex == personalIndex && GetKeyState(VK_SHIFT) < 0 &&
            ((action >= Action.color0 && action <= Action.color15) ||
             (action >= Action.ramp0 && action <= Action.ramp5))) storeSlot(action);
        else if (action == Action.file)
        {
            const b = ui.button(action);
            command(fileMenu(window,cast(int)(b.left*dpi/96),cast(int)((b.bottom+4)*dpi/96),
                             ui.editor.selected >= 0 && !ui.editor.protectedSelection(),link.active(),ui.list.opened,
                             recovery.failed,ui.editor.multiple(),ui.transparency,ui.grayscale,ui.navigatorOpen,ui.figuresVisible,ui.showLandmarks(),ui.showFace(),ui.matching(),
                             ui.editor.canReverseSelection(),link.session.lastEdit.available(ui.view.page),ui.following,ui.comparing && !ui.wholeReference(),ui.compareValues,ui.savedReference !is null,ui.expressionReference));
        }
        else if (action == Action.applyExpression && ui.correctionId)
        {
            const error = !link.active() || occupied() ? "paused" :
                link.session.acceptProposal(ui.correctionId,projects.path.ptr,projects.baseline,ui.editor);
            if (!error.length)
            {
                ui.closeDrawingReference();
                ui.report = "Proposal saved   /   Ctrl + Z to undo"w;
            }
            else ui.report = error == "conflict" ? "File changed on disk. Discard and review the drawing."w :
                error == "write-failed" ? "Save failed. Original kept. Retry or discard."w :
                "Proposal unavailable. Check Live and the current drawing."w;
        }
        else if (action == Action.applyExpression) command(Command.useLook);
        else if (action == Action.reference) command(ui.savedReference ? Command.compareDrawing :
            ui.compareValues ? Command.grayscale : Command.chooseReference);
        else if (action == Action.recover) command(Command.recover);
        else if (action == Action.search) beginSearch();
        else if (action == Action.groupName) beginRename(true);
        else if (action == Action.folders) folderMenu();
        else if (action == Action.layerRename) beginRename(false,true);
        else if (action == Action.rename) command(Command.rename);
        else if (action == Action.live) command(Command.live);
        else if (action == Action.custom)
        {
            const rgb = ui.currentColor();
            auto request = CHOOSECOLORW(CHOOSECOLORW.sizeof,window,null,swapRedBlue(rgb),
                customColors.ptr,CC_FULLOPEN | CC_RGBINIT | CC_ANYCOLOR,0,null,null);
            if (ChooseColorW(&request))
                ui.chooseColor(swapRedBlue(request.rgbResult));
        }
        else ui.activate(action);
        refresh();
    }

    void refresh()
    {
        if (link.active() && link.session.disk == Disk.waiting && !occupied() && !ui.pose.editing &&
            !ui.editor.dirty() && !ui.editor.protectRedo()) watch();
        if (link.session.proposalId && (!link.session.currentProposal(ui.editor) ||
            ui.editor.dirty() || (link.session.proposalShown && !ui.correctionId)))
            link.session.discardProposal();
        if (ui.correctionId && (!link.active() || ui.correctionId != link.session.proposalId))
        {
            const status = ui.report;
            ui.closeDrawingReference();
            ui.report = status;
        }
        ui.syncPage();
        ui.linked = link.active();
        if (!ui.linked) ui.following = firstFollow = false;
        ui.changes = link.session.updates;
        ui.paused = ui.linked && (ui.pose.editing || ui.layerDrag.moving || ui.mirroring || ui.editor.dirty() || ui.editor.protectRedo() ||
            link.session.disk == Disk.waiting || link.session.disk == Disk.invalid || link.session.disk == Disk.pageMismatch ||
            link.session.disk == Disk.missing || link.session.disk == Disk.locked || link.session.disk == Disk.memory);
        if (ui.editor.takeHistoryWarning())
            ui.report = "Insufficient Undo memory. Drawing unchanged. Free memory and retry."w;
        ui.syncChannel();
        ui.named = projects.named();
        recovery.sync(ui.editor,projects.path.ptr);
        ui.hasDraft = recovery.available;
        ui.backupFailed = recovery.failed;
        ui.protectedDraft = recovery.current() !is null && !recovery.failed;
        if (!ui.preview && !ui.region.active) ui.list.sync(ui.editor,ui.view.height);
        projects.updateTitle(window,ui.editor.dirty(),ui.preview,ui.linked,ui.paused,ui.grayscale);
        InvalidateRect(window, null, FALSE);
    }

    void layout()
    {
        RECT bounds;
        if (!GetClientRect(window, &bounds)) return;
        pixels = Pixels(bounds.right, bounds.bottom);
        if (pixels.w && pixels.h) ui.resize(pixels.w, pixels.h, dpi);
        if (painting)
        {
            endPaint(true);
            desk.resize(pixels.w,pixels.h,dpi);
            InvalidateRect(window,null,FALSE);
            return;
        }
        refresh();
    }

    void setCursor()
    {
        if (ui.pose.editing)
        {
            const hot = ui.poseHit(ui.pointer);
            SetCursor(ui.pose.dragging || ui.dragging || ui.pose.hit(ui.view,ui.pointer) >= 0 ? move :
                ui.canPose(hot) ? hand : arrow);
            return;
        }
        const button = ui.hit(ui.pointer);
        const inView = ui.view.contains(ui.pointer);
        const nav = ui.navigator();
        if (ui.movingLandmark >= 0 || (!held && ui.landmarkAt(ui.pointer) >= 0)) SetCursor(move);
        else if (ui.navigating) SetCursor(move);
        else if (!held && nav.contains(ui.pointer))
            SetCursor(nav.closeAt(ui.pointer) || nav.surface(ui.pointer) ? hand : arrow);
        else if (ui.region.active && inView)
        {
            const moving = ui.region.hit(ui.view,ui.pointer) == ExportRegion.Part.move;
            SetCursor(ui.dragging || ui.space || (!held && moving) ? move : cross);
        }
        else if (ui.editor.part == Part.fillAxis || ui.editor.part == Part.bend) SetCursor(cross);
        else if (ui.layerDrag.moving || ui.dragging || (ui.isPan() && inView)) SetCursor(move);
        else if (((button == Action.width || button == Action.opacity || button == Action.layerOpacity || button == Action.stopStrip) && ui.enabled(button)) ||
                 ui.editor.part == Part.width || ui.editor.part == Part.opacity || ui.editor.part == Part.layerOpacity || ui.editor.part == Part.stopStrip) SetCursor(slider);
        else if (button == Action.graph || ui.editor.part == Part.pressure) SetCursor(cross);
        else if (ui.scrolling || ui.rowAt(ui.pointer) >= 0) SetCursor(hand);
        else if (button != Action.none) SetCursor(ui.enabled(button) ? hand : arrow);
        else if (inView && (ui.picking() || ui.mirroring)) SetCursor(cross);
        else if (inView && (ui.editor.busy() || ui.editor.grip(ui.view,ui.pointer) != Part.none))
            SetCursor(move);
        else SetCursor(inView && (ui.editor.tool == Tool.curve || ui.editor.tool == Tool.pencil || ui.editor.tool == Tool.eraser ||
                                  ui.editor.shapeTool()) ? cross : arrow);
    }

    Point local(LPARAM coordinates)
    {
        const x = cast(short) coordinates;
        const y = cast(short)(coordinates >> 16);
        return Point(x / ui.view.pixelRatio, y / ui.view.pixelRatio);
    }

    // The pen owns one implicitly captured pointer from down through up.
    // Other pointer types continue through the Windows default handler.
    bool penMessage(uint msg, uint id)
    {
        if (msg == penCaptureChanged)
        {
            if (!activePen || id != activePen) return false;
            stopGesture(true);
            return true;
        }
        PenPacket info;
        if (!readPen(id,info))
        {
            if (!activePen || id != activePen) return false;
            stopGesture(true);
            return true;
        }
        if ((held && id != activePen) || (activePen && id != activePen)) return true;
        if (info.cancelled() || msg == penLeave)
        {
            if (activePen == id && (info.cancelled() || !info.contact())) stopGesture(true);
            ui.inside = false;
            refresh();
            return true;
        }
        Point p;
        if (!info.local(window,ui.view.pixelRatio,p))
        {
            if (activePen == id) stopGesture(true);
            return true;
        }
        if (msg == penDown && !held)
        {
            activePen = id;
            penLevel = info.level();
            down(WM_LBUTTONDOWN,p,penLevel);
            if (!held) activePen = 0;
        }
        else if ((msg == penUp && activePen == id) || msg == penUpdate || msg == penEnter)
        {
            if (activePen == id)
            {
                if (ui.editor.part == Part.pencil && info.pointer.history > 1)
                {
                    PenPacket[128] history = void;
                    const n = readHistory(id,history[]);
                    POINT offset = POINT(0,0);
                    if (n > 1 && ScreenToClient(window,&offset))
                        queueContacts(ui.editor,ui.view,id,history[0..n],offset,penLevel);
                }
                penLevel = info.level(penLevel);
            }
            if (msg == penUp) up(WM_LBUTTONDOWN,p,penLevel);
            else pointerMove(p,penLevel);
        }
        return true;
    }

    void pointerMove(Point p, ubyte level = 100)
    {
        ui.editor.inputMillis = cast(uint)GetMessageTime();
        if (ui.layerDrag.index >= 0)
        {
            const moving = ui.layerDrag.moving;
            ui.previewLayerDrag(p);
            if (!moving && ui.layerDrag.moving) SetTimer(window,layerScrollTimer,150,null);
        }
        else if (ui.scrolling) ui.scroll(p.y);
        else if (ui.pose.dragging) ui.pose.slide(ui.view,p);
        else if (ui.movingLandmark >= 0) ui.moveLandmark(p);
        else if (ui.navigating) ui.navigate(p);
        else if (ui.dragging) ui.view.pan(p.x - ui.pointer.x, p.y - ui.pointer.y);
        else if (ui.region.active) ui.region.update(ui.view,p);
        else if (ui.mirroring && held == WM_LBUTTONDOWN && ui.pressed == Action.none)
            ui.moveGuide(ui.view.document(p));
        else if (ui.editor.part == Part.stopStrip) ui.editor.moveStrip(ui.stripPosition(p.x));
        else if (ui.editor.part == Part.pressure) ui.updatePressure(p);
        else if (ui.editor.part == Part.width) ui.updateWidth(p.x);
        else if (ui.editor.part == Part.layerOpacity) ui.updateLayerOpacity(p.x);
        else if (ui.editor.part == Part.opacity) ui.updateOpacity(p.x);
        else if (ui.editor.busy()) ui.editor.move(ui.view,p,GetKeyState(VK_SHIFT) < 0,GetKeyState(VK_CONTROL) < 0,level);
        ui.inside = true;
        ui.pointer = p;
        if (!tracking)
        {
            auto request = TRACKMOUSEEVENT(TRACKMOUSEEVENT.sizeof, TME_LEAVE, window, 0);
            tracking = TrackMouseEvent(&request) != 0;
        }
        setCursor();
        refresh();
    }

    void cancelRegion()
    {
        if (held) stopGesture(true);
        ui.endRegion();
        setCursor();
        refresh();
    }

    void refineAt(Point p, bool insert)
    {
        if (ui.pose.editing) return;
        if (ui.region.active) { cancelRegion(); return; }
        if (ui.mirroring)
        {
            if (held) stopGesture(true);
            ui.finishMirror(false);
            setCursor();
            refresh();
            return;
        }
        if (ui.picking())
        {
            ui.dropper.clear();
            if (held) stopGesture(true);
            ui.report = null;
            setCursor();
            refresh();
            return;
        }
        if (occupied() || ui.isPan() || !ui.view.contains(p) || ui.navigator().contains(p) || ui.landmarkAt(p) >= 0) return;
        finishSearch();
        const target = insert ? ui.editor.targetNode(ui.view,p) : ui.editor.targetPoint(ui.view,p);
        ui.report = null;
        if (target.index < 0)
        {
            ui.report = ui.editor.refining() ? "Point to an anchor or edge of the selection"w :
                ui.editor.canPositionPoint() && !insert ? "Point to a square or a round handle"w :
                "Choose Edit and select an unlocked shape"w;
            refresh();
            return;
        }
        const count = ui.editor.strokes[ui.editor.selected].loop.count;
        auto op = NodeOp.split;
        if (!insert)
        {
            choosingNode = true;
            PointKind kind = target.kind;
            bool position = kind != PointKind.anchor;
            if (position) op = NodeOp.none;
            else op = nodeMenu(window,ui.view.clientPixel(p.x),ui.view.clientPixel(p.y),
                               target.vertex,count,target.index,position,kind);
            if (position) ui.report = editPointPosition(window,ui.editor,target.index,kind);
            choosingNode = false;
        }
        if (op != NodeOp.none && !ui.editor.editNode(target,op))
            ui.report = op == NodeOp.split && count == maxNodes ? "This shape already has 16 anchors"w :
                "Cannot edit this point. Try another edge."w;
        refresh();
    }

    void down(uint message, Point p, ubyte level = 100)
    {
        ui.editor.inputMillis = cast(uint)GetMessageTime();
        if (held || !finishRename(false)) return;
        finishSearch();
        ui.report = null;
        ui.paletteNotice = null;
        SetFocus(window);
        ui.focus = Action.none;
        if (ui.pose.editing)
        {
            pointerMove(p);
            if (ui.view.contains(p))
            {
                if (message != WM_LBUTTONDOWN || ui.space ||
                    !ui.pose.grabJoint(ui.view,p,GetKeyState(VK_SHIFT) < 0))
                {
                    beforeDrag = ui.view;
                    ui.dragging = true;
                }
            }
            else
            {
                const action = ui.poseHit(p);
                if (message != WM_LBUTTONDOWN || !ui.canPose(action)) return;
                ui.posePressed = action;
            }
            held = message;
            if (!activePen) SetCapture(window);
            setCursor();
            refresh();
            return;
        }
        if (!ui.view.contains(p) && ui.hit(p) != Action.eyedropper) ui.dropper.clear();
        pointerMove(p);
        if (ui.view.contains(p))
        {
            const nav = ui.navigator();
            if (nav.contains(p))
            {
                if (nav.closeAt(p) && message == WM_LBUTTONDOWN)
                {
                    ui.toggleNavigator();
                    setCursor();
                    refresh();
                    return;
                }
                if (!nav.surface(p)) return;
                beforeDrag = ui.view;
                ui.navigating = ui.dragging = true;
                ui.navigate(p);
                refresh();
            }
            else if (message == WM_LBUTTONDOWN && !ui.space && ui.beginLandmark(p)) refresh();
            else if (message == WM_MBUTTONDOWN || ui.isPan())
            {
                beforeDrag = ui.view;
                ui.dragging = true;
            }
            else if (ui.region.active)
            {
                ui.region.begin(ui.view,p);
                refresh();
            }
            else if (ui.mirroring)
            {
                ui.moveGuide(ui.view.document(p));
                refresh();
            }
            else if (!ui.picking() && !ui.editor.press(ui.view,p,GetKeyState(VK_SHIFT) < 0,GetKeyState(VK_CONTROL) < 0,level))
            {
                if (ui.editor.tool == Tool.edit && ui.editor.multiple() && GetKeyState(VK_SHIFT) < 0 &&
                    GetKeyState(VK_CONTROL) < 0 && !ui.editor.canReverseSelection())
                    ui.report = "Select only editable gradient fills to share an axis"w;
                // A click on the first path node can complete an edit on button down.
                refresh();
                return;
            }
        }
        else if (ui.mirroring && ui.hit(p) == Action.none) return;
        else if (message == WM_LBUTTONDOWN && ui.rowAt(p) >= 0)
        {
            const index = ui.rowAt(p);
            if (ui.editor.plotting()) ui.report = "Finish the current path before changing objects"w;
            else if (ui.stateColumn(p) != Column.name)
            {
                if (ui.list.isFolder(index)) ui.editor.toggleFolderEye(index-maxLayers);
                else if (ui.list.layers)
                    ui.editor.changeLayer(ui.stateColumn(p) == Column.lock ? LayerOp.lock : LayerOp.visibility,
                                          ui.editor.layers.rows[index].id);
                else if (ui.list.groups) ui.editor.toggleGroupState(index,ui.stateColumn(p) == Column.lock);
                else ui.editor.toggleState(index,ui.stateColumn(p) == Column.lock);
            }
            else if (ui.beginLayerDrag(p))
            {
                held = message;
                if (!activePen) SetCapture(window);
            }
            else ui.list.choose(ui.editor,index,GetKeyState(VK_CONTROL) < 0,GetKeyState(VK_SHIFT) < 0);
            refresh();
            return;
        }
        else if (message == WM_LBUTTONDOWN && ui.startScroll(p))
        {
            refresh();
        }
        else if (message == WM_LBUTTONDOWN && ui.hit(p) != Action.none)
        {
            if (!ui.enabled(ui.hit(p))) return;
            ui.pressed = ui.hit(p);
            if (ui.pressed == Action.stopStrip)
            {
                if (!ui.beginStrip(p.x)) { ui.pressed = Action.none; ui.report = "Maximum 8 stops"w; }
                refresh();
            }
            else if (ui.pressed == Action.graph)
            {
                ui.knot = -1;
                if (!ui.editor.beginPressure()) { ui.pressed = Action.none; return; }
                ui.updatePressure(p);
                refresh();
            }
            else if (ui.pressed == Action.layerOpacity)
            {
                if (!ui.editor.beginLayerOpacity()) { ui.pressed = Action.none; return; }
                ui.focus = Action.layerOpacity;
                ui.updateLayerOpacity(p.x);
                refresh();
            }
            else if (ui.pressed == Action.opacity)
            {
                ui.editor.beginOpacity(ui.channel);
                ui.updateOpacity(p.x);
            }
            else if (ui.pressed == Action.width)
            {
                ui.editor.beginWidth();
                ui.updateWidth(p.x);
            }
        }
        else return;
        if (ui.editor.part == Part.eraser) refresh();
        held = message;
        if (!activePen) SetCapture(window);
        setCursor();
    }

    void stopGesture(bool revert = false)
    {
        if (ui.dragging && revert) ui.view = beforeDrag;
        if (!revert && ui.editor.bendRejected()) ui.report = "Handle limit reached. Kept the last valid bend."w;
        if (!ui.region.active && !revert && ui.editor.eraseFailure().length) ui.report = ui.editor.eraseFailure();
        if (!ui.region.active && !revert && ui.editor.pencilRejected()) ui.report = ui.editor.pencilFailure();
        if (ui.pose.editing)
        {
            if (!revert && ui.pose.rejected) ui.report = ui.pose.pins || ui.pose.pivots || ui.pose.hasBends ?
                "Restored. Check limits, pins and reach."w : "Outside page. Restored the previous pose."w;
            ui.pose.finish(revert);
            ui.posePressed = PoseAction.none;
        }
        else if (ui.movingLandmark >= 0) ui.finishLandmark(revert);
        else if (ui.navigating) ui.navigating = false;
        else if (ui.region.active) ui.region.finish(revert);
        else if (ui.layerDrag.index >= 0)
        {
            KillTimer(window,layerScrollTimer);
            ui.finishLayerDrag(revert);
        }
        else if (revert) ui.editor.cancel();
        else ui.editor.finish();
        ui.dragging = false;
        ui.scrolling = false;
        ui.pressed = Action.none;
        held = activePen = 0;
        penLevel = 100;
        if (GetCapture() == window) ReleaseCapture();
        refresh();
    }

    void up(uint downMessage, Point p, ubyte level = 100)
    {
        if (held != downMessage) return;
        pointerMove(p,level);
        if (ui.pose.editing)
        {
            const pressed = ui.posePressed;
            stopGesture();
            if (pressed != PoseAction.none && pressed == ui.poseHit(p)) poseAction(pressed);
            setCursor();
            return;
        }
        const action = ui.pressed;
        if (ui.picking() && !ui.dragging && action == Action.none && downMessage == WM_LBUTTONDOWN)
        {
            if (ui.pickAt(p))
            {
                ui.dropper.clear();
                ui.report = ui.editor.selected < 0 ? "Color picked for the next drawing tool"w :
                            ui.editor.editingGradient() ? "Gradient stop color picked"w :
                            ui.channel == Channel.stroke ? "Stroke color picked"w : "Fill color picked"w;
            }
            else ui.report = "Pick a painted pixel or press Shift + I to include white"w;
        }
        stopGesture();
        if (action != Action.none && action != Action.width && action != Action.opacity &&
            action != Action.layerOpacity && action != Action.stopStrip && action != Action.graph && ui.hit(p) == action) activate(action);
        setCursor();
    }

    void wheel(WPARAM wp, LPARAM lp)
    {
        if (held && !ui.layerDrag.moving) return;
        POINT screen;
        screen.x = cast(short)lp;
        screen.y = cast(short)(lp >> 16);
        if (!ScreenToClient(window, &screen)) return;
        const p = Point(screen.x / ui.view.pixelRatio, screen.y / ui.view.pixelRatio);
        if (ui.pose.editing)
        {
            if (ui.view.contains(p)) ui.view.wheel(p,cast(short)(wp >> 16));
            pointerMove(p);
            return;
        }
        if (ui.layerDrag.moving)
        {
            if (ui.inList(p)) ui.list.wheel(cast(short)(wp >> 16));
            pointerMove(p);
            return;
        }
        if ((ui.mirroring || ui.region.active) && !ui.view.contains(p)) return;
        if (ui.hit(p) == Action.layerOpacity)
        {
            if (ui.enabled(Action.layerOpacity))
                ui.editor.stepLayerOpacity(cast(short)(wp >> 16) > 0 ? 5 : -5);
            pointerMove(p);
            return;
        }
        if (ui.inList(p))
        {
            ui.list.wheel(cast(short)(wp >> 16));
            pointerMove(p);
            return;
        }
        if (ui.picking() && !ui.view.contains(p)) return;
        if (ui.hit(p) == Action.stopStrip)
        {
            ui.editor.nudgeStop(cast(short)(wp >> 16) > 0 ? 1 : -1);
            pointerMove(p);
            return;
        }
        if (ui.hit(p) == Action.opacity)
        {
            ui.editor.stepOpacity(ui.channel,cast(short)(wp >> 16) > 0 ? 5 : -5);
            pointerMove(p);
            return;
        }
        if (ui.hit(p) == Action.width)
        {
            const step = GetKeyState(VK_SHIFT) < 0 && ui.editor.tool != Tool.eraser ? 0.5f : 1f;
            ui.editor.stepWidth(cast(short)(wp >> 16) > 0 ? step : -step);
            pointerMove(p);
            return;
        }
        if (!ui.view.contains(p)) return;
        const nav = ui.navigator();
        if (nav.surface(p)) ui.navigate(p,cast(short)(wp >> 16));
        else if (!nav.contains(p)) ui.view.wheel(p, cast(short)(wp >> 16));
        pointerMove(p);
    }

    void poseAction(PoseAction a)
    {
        if (!ui.canPose(a)) return;
        ui.report = null;
        final switch (a)
        {
            case PoseAction.none: return;
            case PoseAction.bindLimb:
                if (ui.binding) ui.releaseBinding();
                else ui.beginBinding();
                break;
            case PoseAction.bindApply: ui.applyBinding(); break;
            case PoseAction.bindMode: case PoseAction.bindBand: case PoseAction.bindCompare:
                ui.limbAction(a,GetKeyState(VK_SHIFT) < 0); break;
            case PoseAction.bindSave: case PoseAction.bindOpen:
            {
                import studio.platform.files : FilePath;
                const save = a == PoseAction.bindSave;
                LimbReference frame;
                FilePath file = 0;
                if (save && !ui.captureLimb(frame)) break;
                if (!bindingFile(window,save,projects.path.ptr,file)) break;
                const ok = save ? saveBinding(file.ptr,ui.editor.scene(),ui.editor.layers,frame) :
                    loadBinding(file.ptr,ui.editor.scene(),ui.editor.layers,frame) && ui.recallLimb(frame);
                if (!ok) MessageBoxW(window,save ? "Could not save this limb reference."w.ptr :
                    "Check the original drawing, selection dependencies and binding file."w.ptr,
                    "Limb binding"w.ptr,MB_OK|MB_ICONWARNING);
                break;
            }
            case PoseAction.contact: case PoseAction.cardTab: case PoseAction.shoeTab:
            case PoseAction.depthTab: case PoseAction.rollTab: case PoseAction.contactSide:
            case PoseAction.contactField: case PoseAction.contactLess: case PoseAction.contactMore: case PoseAction.neutral:
                ui.contactAction(a,GetKeyState(VK_SHIFT) < 0); break;
            case PoseAction.undo: ui.pose.history(false); break;
            case PoseAction.redo: ui.pose.history(true); break;
            case PoseAction.reset: ui.pose.reset(ui.view.page,ui.figures,ui.landmarks); break;
            case PoseAction.fit: ui.view.fit(); break;
            case PoseAction.pivot: ui.pose.configure(!ui.pose.pivots,ui.pose.pins); break;
            case PoseAction.pins: ui.pose.configure(ui.pose.pivots,(ui.pose.pins+1)%4); break;
            case PoseAction.side: case PoseAction.cap: case PoseAction.applyBend:
                ui.bendAction(a,GetKeyState(VK_SHIFT) < 0); break;
            case PoseAction.feet: case PoseAction.plant: case PoseAction.lift:
                ui.footAction(a); break;
            case PoseAction.smaller: case PoseAction.dimension: case PoseAction.larger:
                ui.sizeAction(a,GetKeyState(VK_SHIFT) < 0); break;
            case PoseAction.forms: case PoseAction.ribs: case PoseAction.pelvis:
            case PoseAction.camera: case PoseAction.highView: case PoseAction.levelView:
            case PoseAction.lowView: case PoseAction.backForms:
            case PoseAction.less: case PoseAction.setting: case PoseAction.more: case PoseAction.clearForms:
                ui.formAction(a,GetKeyState(VK_SHIFT) < 0); break;
            case PoseAction.palms: case PoseAction.palmDone: case PoseAction.palmLeft:
            case PoseAction.palmRight: case PoseAction.palmAngle: case PoseAction.palmWidth:
            case PoseAction.palmLength: case PoseAction.palmWrist: case PoseAction.palmLess:
            case PoseAction.palmValue: case PoseAction.palmMore: case PoseAction.palmBases:
            case PoseAction.palmTips: case PoseAction.palmRemove: case PoseAction.palmDetail: case PoseAction.quickThumb:
                ui.palmAction(a,GetKeyState(VK_SHIFT) < 0); break;
            case PoseAction.head: case PoseAction.front: case PoseAction.headTilt: case PoseAction.headTurn:
            case PoseAction.headPitch:
            case PoseAction.headLevel: case PoseAction.headSpacing: case PoseAction.headLess:
            case PoseAction.faceNose: case PoseAction.faceMouth: case PoseAction.faceWidth:
            case PoseAction.faceEars: case PoseAction.faceHeight: case PoseAction.headFace:
            case PoseAction.headValue: case PoseAction.headMore: case PoseAction.headRemove:
                ui.headAction(a,GetKeyState(VK_SHIFT) < 0); break;
            case PoseAction.save: command(Command.saveGuides); return;
            case PoseAction.trace: ui.endPose(true); break;
            case PoseAction.hide: ui.endPose(false); break;
        }
        setCursor();
        refresh();
    }

    bool poseKey(WPARAM code)
    {
        if (held)
        {
            if (code == VK_ESCAPE) stopGesture(true);
            return true;
        }
        const shift = GetKeyState(VK_SHIFT) < 0;
        if (GetKeyState(VK_CONTROL) < 0)
        {
            if (code == 'Z') poseAction(shift ? PoseAction.redo : PoseAction.undo);
            else if (code == 'Y') poseAction(PoseAction.redo);
            else if (code == VK_F8) poseAction(PoseAction.save);
            else if (code == 'L' && link.active()) toggleLive();
            else if (code == VK_F9 && shift) poseAction(PoseAction.hide);
            else ui.report = "Finish Pose with Enter or Esc to use drawing commands"w;
        }
        else if (code == 'Z' || (ui.binding && code == VK_ESCAPE)) poseAction(PoseAction.bindLimb);
        else if (ui.binding && code == 'M') poseAction(PoseAction.bindMode);
        else if (ui.binding && code == 'D') poseAction(PoseAction.bindBand);
        else if (ui.binding && code == 'B') poseAction(PoseAction.bindCompare);
        else if (ui.binding && shift && code == VK_RETURN) poseAction(PoseAction.bindApply);
        else if (code >= '2' && code <= '5')
        {
            if (!ui.contactPanel) poseAction(PoseAction.contact);
            poseAction(cast(PoseAction)(PoseAction.cardTab+code-'2'));
        }
        else if (ui.contactPanel && code == VK_ESCAPE) poseAction(PoseAction.contact);
        else if (ui.contactPanel && code == 'C') poseAction(PoseAction.contactSide);
        else if (ui.contactPanel && code == 'D') poseAction(PoseAction.contactField);
        else if (ui.contactPanel && code == 'J') poseAction(PoseAction.contactLess);
        else if (ui.contactPanel && code == 'K') poseAction(PoseAction.contactMore);
        else if (ui.contactPanel && code == 'X') poseAction(PoseAction.neutral);
        else switch (code)
        {
            case 'N': poseAction(PoseAction.head); break;
            case 'M': poseAction(PoseAction.headFace); break;
            case 'U': poseAction(PoseAction.headPitch); break;
            case 'O': poseAction(PoseAction.palms); break;
            case 'I': poseAction(PoseAction.palmBases); break;
            case VK_ESCAPE: poseAction(ui.adjustingPalms ? PoseAction.palmDone : ui.adjustingFeatures ? PoseAction.headFace :
                ui.adjustingHead ? PoseAction.head : ui.adjustingView ? PoseAction.backForms :
                ui.adjustingForms ? PoseAction.forms : PoseAction.hide); break;
            case 'W': poseAction(ui.adjustingView ? PoseAction.backForms : PoseAction.camera); break;
            case 'H': poseAction(ui.adjustingPalms && !ui.adjustingTips ? PoseAction.quickThumb : PoseAction.highView); break;
            case 'Q': if (ui.adjustingPalms && !ui.adjustingBases) poseAction(PoseAction.palmDetail); break;
            case 'E': poseAction(PoseAction.levelView); break;
            case 'V': poseAction(PoseAction.forms); break;
            case 'C': poseAction(ui.adjustingPalms ? (ui.palmSide ? PoseAction.palmLeft : PoseAction.palmRight) :
                ui.formPart ? PoseAction.ribs : PoseAction.pelvis); break;
            case 'D': poseAction(ui.adjustingPalms ? PoseAction.palmValue : ui.adjustingHead ? PoseAction.headValue : PoseAction.setting); break;
            case VK_RETURN: poseAction(PoseAction.trace); break;
            case 'R': poseAction(PoseAction.reset); break;
            case 'P': poseAction(PoseAction.pivot); break;
            case 'A': poseAction(PoseAction.pins); break;
            case 'B': poseAction(ui.adjustingTips ? PoseAction.palmDetail : PoseAction.side); break;
            case 'L': poseAction(ui.adjustingView ? PoseAction.lowView : PoseAction.cap); break;
            case 'X': poseAction(PoseAction.applyBend); break;
            case 'S': poseAction(PoseAction.dimension); break;
            case 'J': poseAction(ui.adjustingPalms ? PoseAction.palmLess : ui.adjustingHead ? PoseAction.headLess : ui.adjustingForms ? PoseAction.less : PoseAction.smaller); break;
            case 'K': poseAction(ui.adjustingPalms ? PoseAction.palmMore : ui.adjustingHead ? PoseAction.headMore : ui.adjustingForms ? PoseAction.more : PoseAction.larger); break;
            case 'G': poseAction(PoseAction.feet); break;
            case 'T': poseAction(ui.adjustingPalms ? PoseAction.palmTips : PoseAction.plant); break;
            case 'Y': poseAction(PoseAction.lift); break;
            case 'F': case '0': case VK_HOME: poseAction(PoseAction.fit); break;
            case VK_SPACE: ui.space = true; break;
            case '1': ui.view.actualSize(); break;
            case VK_ADD: case VK_OEM_PLUS: ui.view.zoomAt(ui.view.midpoint(),ui.view.zoom*1.25); break;
            case VK_SUBTRACT: case VK_OEM_MINUS: ui.view.zoomAt(ui.view.midpoint(),ui.view.zoom/1.25); break;
            case VK_TAB:
                const count = ui.pose.pose.handleCount;
                ui.pose.selected = (ui.pose.selected+(shift ? count-1 : 1))%count;
                break;
            case VK_LEFT: case VK_RIGHT: case VK_UP: case VK_DOWN:
                const index = ui.pose.selected;
                auto p = ui.pose.pose.handle(index).pixels(ui.view.page);
                const step = shift ? 10 : 1;
                p.x += code == VK_LEFT ? -step : code == VK_RIGHT ? step : 0;
                p.y += code == VK_UP ? -step : code == VK_DOWN ? step : 0;
                const moved = index < jointCount ? ui.pose.move(index,ui.view.page,p,false) :
                    ui.pose.feet(cast(FootAction)(FootAction.leftHeel+index-jointCount),ui.view.page,p);
                if (!moved)
                    ui.report = ui.pose.pins || ui.pose.pivots || ui.pose.hasBends ?
                        "Blocked. Check limits, pins and reach."w : "Move would leave the page"w;
                break;
            default: break;
        }
        setCursor();
        refresh();
        return true;
    }

    bool regionKey(WPARAM code)
    {
        if (code == VK_ESCAPE) { cancelRegion(); return true; }
        if (held) return true;
        if (GetKeyState(VK_CONTROL) < 0)
        {
            if (code == 'A')
                ui.region.bounds = PageRegion(0,0,ui.view.page.width,ui.view.page.height);
            else if (code >= '1' && code <= '4') ui.frameColumn(ui.view.page,cast(int)code-'1');
            else if (code >= VK_NUMPAD1 && code <= VK_NUMPAD4) ui.frameColumn(ui.view.page,cast(int)code-VK_NUMPAD1);
        }
        else switch (code)
        {
            case 'B': editRegionBounds(); break;
            case 'C': chooseRegionColumn(); break;
            case 'D': editRegionSize(); break;
            case 'R': ui.activate(Action.reuseRegion); break;
            case 'S':
                ui.activate(ui.region.scale == RegionScale(100) ? Action.region2x :
                            ui.region.scale == RegionScale(200) ? Action.region4x : Action.region1x);
                break;
            case VK_RETURN:
                if (ui.enabled(Action.exportRegion)) command(Command.pngRegion);
                break;
            case VK_LEFT: case VK_RIGHT: case VK_UP: case VK_DOWN:
                ui.region.nudge(ui.view.page,code == VK_LEFT ? -1 : code == VK_RIGHT ? 1 : 0,
                                code == VK_UP ? -1 : code == VK_DOWN ? 1 : 0,GetKeyState(VK_SHIFT) < 0);
                break;
            case VK_SPACE: ui.space = true; break;
            case 'F': case '0': case VK_NUMPAD0: case VK_HOME: ui.view.fit(); break;
            case '1': case VK_NUMPAD1: ui.view.actualSize(); break;
            case VK_OEM_PLUS: case VK_ADD: ui.view.wheel(ui.view.midpoint(),120); break;
            case VK_OEM_MINUS: case VK_SUBTRACT: ui.view.wheel(ui.view.midpoint(),-120); break;
            default: break;
        }
        setCursor();
        refresh();
        return true;
    }

    bool mirrorKey(WPARAM code)
    {
        if (code == VK_ESCAPE)
        {
            if (held) stopGesture(true);
            ui.finishMirror(false);
        }
        else if (!held && GetKeyState(VK_CONTROL) >= 0)
        {
            const shift = GetKeyState(VK_SHIFT) < 0;
            switch (code)
            {
                case VK_RETURN: ui.finishMirror(true); break;
                case 'M': ui.startMirror(shift); break;
                case 'C': ui.activate(Action.centerAxis); break;
                case 'R': ui.activate(Action.radialAxis); break;
                case 'K': ui.activate(Action.kaleidoscopeAxis); break;
                case 0xdb: ui.activate(Action.fewerSectors); break;
                case 0xdd: ui.activate(Action.moreSectors); break;
                case VK_LEFT: case VK_UP: ui.nudgeGuide(shift ? -10 : -1,code == VK_UP); break;
                case VK_RIGHT: case VK_DOWN: ui.nudgeGuide(shift ? 10 : 1,code == VK_DOWN); break;
                case VK_SPACE: ui.space = true; break;
                case 'G': ui.activate(Action.grid); break;
                case 'F': case '0': case VK_NUMPAD0: case VK_HOME: ui.activate(Action.fit); break;
                case '1': case VK_NUMPAD1: ui.activate(Action.actual); break;
                case VK_OEM_PLUS: case VK_ADD: ui.activate(Action.larger); break;
                case VK_OEM_MINUS: case VK_SUBTRACT: ui.activate(Action.smaller); break;
                default: break;
            }
        }
        setCursor();
        refresh();
        return true;
    }

    bool key(WPARAM code)
    {
        if (code == VK_TAB && GetKeyState(VK_CONTROL) < 0) { showPaint(); return true; }
        ui.report = null;
        ui.paletteNotice = null;
        if (ui.pose.editing) return poseKey(code);
        if (code == VK_F1 && GetKeyState(VK_CONTROL) >= 0 && GetKeyState(VK_SHIFT) >= 0)
        {
            drawingActions();
            return true;
        }
        // Keep the current sample map and tool, even in Clean view or guide placement.
        if (code == VK_F5 && GetKeyState(VK_CONTROL) >= 0)
        {
            if (!held)
            {
                if (GetKeyState(VK_SHIFT) < 0) ui.toggleGrayscale();
                else ui.toggleTransparency();
                refresh();
            }
            return true;
        }
        if (ui.region.active) return regionKey(code);
        if (ui.mirroring) return mirrorKey(code);
        if (code == 'U' && GetKeyState(VK_CONTROL) < 0 && GetKeyState(VK_SHIFT) >= 0)
        {
            if (!held && !ui.preview && !ui.picking()) command(Command.saturation);
            return true;
        }
        if (code == 'K' && GetKeyState(VK_CONTROL) < 0)
        {
            if (!held && !ui.preview && !ui.picking())
                command(GetKeyState(VK_SHIFT) < 0 ? Command.replaceColor : Command.sameColor);
            return true;
        }
        if ((code == 'K' || code == 'U') && GetKeyState(VK_SHIFT) < 0 && GetKeyState(VK_CONTROL) >= 0)
        {
            if (!held && !ui.preview && !ui.picking()) command(code == 'U' ? Command.hue : Command.tone);
            return true;
        }
        if (code == 'A' && GetKeyState(VK_CONTROL) >= 0)
        {
            if (!held && !ui.preview && !ui.picking())
                command(GetKeyState(VK_SHIFT) < 0 ? Command.copyView : Command.alignGuide);
            return true;
        }
        if (code == VK_F12)
        {
            const ctrl = GetKeyState(VK_CONTROL) < 0, shift = GetKeyState(VK_SHIFT) < 0;
            if (!held && !ui.preview && !ui.picking())
                command(ctrl ? (shift ? Command.restorePaths : Command.selectReview) :
                    shift ? Command.previousChange : Command.nextChange);
            return true;
        }
        if (code == VK_F11)
        {
            const ctrl = GetKeyState(VK_CONTROL) < 0, shift = GetKeyState(VK_SHIFT) < 0;
            if (!held && !ui.preview && !ui.picking())
                command(ctrl && shift ? Command.compareDrawing :
                    ctrl ? Command.compareValues : shift ? Command.chooseReference : Command.compareViews);
            return true;
        }
        if (code == VK_F9)
        {
            if (!held && !ui.preview && !ui.picking())
            {
                command(GetKeyState(VK_CONTROL) < 0 ?
                    (GetKeyState(VK_SHIFT) < 0 ? Command.pose : Command.matchPointers) :
                    GetKeyState(VK_SHIFT) < 0 ? Command.previousView : Command.nextView);
                setCursor();
            }
            return true;
        }
        if (!held && !ui.preview && !ui.picking() && GetKeyState(VK_CONTROL) < 0 &&
            GetKeyState(VK_SHIFT) >= 0 && ((code >= '1' && code <= '4') ||
            (code >= VK_NUMPAD1 && code <= VK_NUMPAD4)))
        {
            ui.visitColumn(cast(int)code-(code >= VK_NUMPAD1 ? VK_NUMPAD1 : '1'));
            setCursor();
            refresh();
            return true;
        }
        if ((code == VK_F7 || code == VK_F8) && GetKeyState(VK_CONTROL) < 0)
        {
            if (!held && !ui.preview && !ui.picking())
            {
                if (GetKeyState(VK_SHIFT) < 0)
                    command(code == VK_F7 ? Command.face : Command.faceLevels);
                else command(code == VK_F7 ? Command.loadGuides : Command.saveGuides);
            }
            return true;
        }
        if (code == VK_F8 && GetKeyState(VK_CONTROL) >= 0)
        {
            if (!held && !ui.preview && !ui.picking())
                command(GetKeyState(VK_SHIFT) < 0 ? Command.levels : Command.landmarks);
            return true;
        }
        if (code == VK_F7 && GetKeyState(VK_CONTROL) >= 0)
        {
            if (!held && !ui.preview && !ui.picking())
                command(GetKeyState(VK_SHIFT) < 0 ? Command.proportions : Command.figures);
            return true;
        }
        if (code == VK_F6 && GetKeyState(VK_CONTROL) < 0 && GetKeyState(VK_SHIFT) >= 0)
        {
            if (!held && !ui.preview && !ui.picking()) command(Command.followLive);
            return true;
        }
        if (code == VK_F6 && GetKeyState(VK_CONTROL) >= 0 && GetKeyState(VK_SHIFT) >= 0)
        {
            if (!held && !ui.preview && !ui.picking())
            {
                ui.toggleNavigator();
                setCursor();
                refresh();
            }
            return true;
        }
        if (!held && !ui.preview && code == 'M' && GetKeyState(VK_CONTROL) >= 0)
        {
            ui.startMirror(GetKeyState(VK_SHIFT) < 0);
            setCursor();
            refresh();
            return true;
        }
        if (ui.picking())
        {
            if (code == VK_ESCAPE)
            {
                ui.dropper.clear();
                if (held) stopGesture(true);
                setCursor();
                refresh();
                return true;
            }
            if (held) return true;
            const navigation = code == VK_SPACE || code == VK_SHIFT || code == VK_CONTROL ||
                code == 'I' || code == '0' || code == '1' || code == VK_HOME || code == VK_NUMPAD0 ||
                code == VK_NUMPAD1 || code == VK_OEM_PLUS || code == VK_OEM_MINUS ||
                code == VK_ADD || code == VK_SUBTRACT;
            if (!navigation) ui.dropper.clear();
        }
        if (!held && !ui.preview && code == 'I' && GetKeyState(VK_CONTROL) >= 0)
        {
            togglePick();
            return true;
        }
        if (!held && (code == VK_F4 || (ui.preview && code == VK_ESCAPE)))
        {
            ui.togglePreview();
            setCursor();
            refresh();
            return true;
        }
        if (ui.preview && !held)
        {
            if (GetKeyState(VK_CONTROL) < 0)
            {
                if (code == 'L' && GetKeyState(VK_SHIFT) >= 0) command(Command.live);
                return true;
            }
            switch (code)
            {
                case VK_LEFT: case VK_RIGHT: case VK_UP: case VK_DOWN:
                case '0': case '1': case VK_NUMPAD0: case VK_NUMPAD1:
                case VK_OEM_PLUS: case VK_OEM_MINUS: case VK_ADD: case VK_SUBTRACT:
                case 'F': case VK_HOME: break;
                default: return true;
            }
        }
        if (!held && code == VK_INSERT && ui.editor.editingGradient())
        {
            ui.activate(Action.addStop);
            refresh();
            return true;
        }
        if (!held && code == VK_INSERT && ui.inside)
        {
            refineAt(ui.pointer,true);
            return true;
        }
        if (!held && code == VK_F3 && GetKeyState(VK_SHIFT) < 0)
        {
            ui.showList(true);
            ui.activate(Action.layerTab);
            refresh();
            return true;
        }
        if (!held && code == VK_F3) { command(Command.objects); return true; }
        if (!held && code == VK_F2)
        {
            if (ui.libraryOpen && ui.showingBrushes && ui.focus >= Action.brush0 && ui.focus <= Action.brush5)
            {
                beginRename(false,false,false,cast(int)ui.focus-Action.brush0);
                return true;
            }
            if (ui.list.opened && ui.list.layers) beginRename(false,true);
            else command(Command.rename);
            return true;
        }
        if (!held && GetKeyState(VK_CONTROL) < 0)
        {
            const shift = GetKeyState(VK_SHIFT) < 0;
            switch (code)
            {
                case 'M':
                    if (shift) mixExpression();
                    else expressionFile(false);
                    refresh();
                    return true;
                case VK_PRIOR: case VK_NEXT:
                    if (!shift) ui.stepVariant(code == VK_PRIOR);
                    refresh();
                    return true;
                case VK_RETURN:
                    if (ui.focus < Action.brush0 || ui.focus > Action.brush5 || !ui.enabled(ui.focus))
                        return false;
                    activate(ui.focus);
                    return true;
                case 'R':
                    command(shift ? Command.recover : Command.pngRegion);
                    return true;
                case VK_LEFT: case VK_RIGHT: case VK_UP: case VK_DOWN:
                    const n = shift ? 10 : 1;
                    const x = code == VK_LEFT ? -n : (code == VK_RIGHT ? n : 0);
                    const y = code == VK_UP ? -n : (code == VK_DOWN ? n : 0);
                    if (!ui.editor.nudge(Point(x,y))) ui.report = "Select an unlocked part and stay on the page"w;
                    refresh();
                    return true;
                case 'T':
                    if (shift) return false;
                    command(Command.selectionSize);
                    return true;
                case 'J':
                    if (ui.editor.setCoat(!shift))
                        ui.report = shift ? "Opacity applied to each curve"w : "One coat of ink across the selection"w;
                    else ui.report = shift ? "Select unlocked open curves"w :
                        "Select adjacent curves with matching ink and opacity"w;
                    refresh();
                    return true;
                case 'G':
                    if (shift) ui.editor.setGroup(null);
                    else beginRename(true);
                    refresh();
                    return true;
                case 'A':
                    if (shift) { command(Command.alignObjects); return true; }
                    if (ui.list.opened) ui.list.selectMatches(ui.editor);
                    else ui.editor.selectAll();
                    ui.focus = Action.none;
                    refresh();
                    return true;
                case 'F': command(shift ? Command.frameLive : Command.search); return true;
                case 'D':
                    if (shift && ui.list.opened && ui.list.layers) ui.activate(Action.layerDuplicate);
                    else ui.editor.duplicate();
                    refresh();
                    return true;
                case 0xdb: case 0xdd:
                    const up = code == 0xdd;
                    ui.editor.stepOrder(up ? 1 : -1,shift);
                    refresh();
                    return true;
                case 'H':
                    ui.editor.toggleSelectedState(false);
                    refresh();
                    return true;
                case 'L':
                    if (shift)
                    {
                        ui.editor.toggleSelectedState(true);
                        refresh();
                    }
                    else command(Command.live);
                    return true;
                case 'N': command(Command.blank); return true;
                case 'O': command(Command.open); return true;
                case 'S': command(shift ? Command.saveAs : Command.save); return true;
                case 'B':
                    if (!shift) return false;
                    ui.pasteAppearance();
                    refresh();
                    return true;
                case 'C': case 'X':
                    if (shift) return false;
                    ui.copyPaths(code == 'X');
                    refresh();
                    return true;
                case 'V':
                    if (shift) command(Command.saveCopy);
                    else { ui.pastePaths(GetKeyState(VK_MENU) < 0); refresh(); }
                    return true;
                case 'P': command(shift ? Command.viewSet : Command.planeSet); return true;
                case 'E': command(shift ? Command.svg : Command.png); return true;
                case 'Z': case 'Y': break;
                default: return false;
            }
        }
        if (code == VK_ESCAPE)
        {
            if (!held && ui.pressureMode())
            {
                ui.pressureOpen = false;
                ui.focus = Action.none;
                refresh();
                return true;
            }
            if (!held && ui.libraryOpen)
            {
                ui.toggleLibrary();
                refresh();
                return true;
            }
            if (!held && (ui.editor.tool == Tool.transformBox || ui.editor.editingGradient()))
            {
                ui.editor.use(Tool.edit);
                ui.focus = Action.none;
                refresh();
                return true;
            }
            if (!held)
            {
                ui.editor.selected = -1;
                ui.editor.draft.count = 0;
            }
            ui.editor.full = false;
            stopGesture(true);
            ui.focus = Action.none;
            return true;
        }
        if (held && (code == VK_UP || code == VK_DOWN || code == VK_LEFT || code == VK_RIGHT) &&
            GetKeyState(VK_CONTROL) >= 0 && ui.editor.adjustShape(ui.view,ui.pointer,
                code == VK_UP || code == VK_RIGHT ? 1 : -1,
                code == VK_LEFT || code == VK_RIGHT,GetKeyState(VK_SHIFT) < 0))
        {
            refresh();
            return true;
        }
        if (code == 'D' && GetKeyState(VK_CONTROL) >= 0 && !ui.preview && !ui.picking() &&
            (!held || ui.editor.part == Part.draw) &&
            ui.editor.toggleOrigin(ui.view,ui.pointer,GetKeyState(VK_SHIFT) < 0))
        {
            ui.report = ui.editor.fromCenter ? "Box and Oval   /   Draw from center"w :
                                               "Box and Oval   /   Draw from corner"w;
            refresh();
            return true;
        }
        if (held) return false;
        if (GetKeyState(VK_CONTROL) < 0 && (code == 'Z' || code == 'Y'))
        {
            ui.activate(code == 'Y' || GetKeyState(VK_SHIFT) < 0 ? Action.redo : Action.undo);
            refresh();
            return true;
        }
        if (code == 'T' || (GetKeyState(VK_SHIFT) < 0 && (code == 'H' || code == 'V' || code == 'R')))
        {
            ui.transformSelection(code == 'T' ? Action.transformBox : code == 'H' ? Action.flipX :
                                  code == 'V' ? Action.flipY : Action.turn);
            refresh();
            return true;
        }
        if (ui.focus == Action.layerOpacity && ui.enabled(Action.layerOpacity) &&
            (code == VK_LEFT || code == VK_RIGHT))
        {
            ui.editor.stepLayerOpacity(code == VK_LEFT ? -1 : 1);
            refresh();
            return true;
        }
        if (ui.focus == Action.opacity && (code == VK_LEFT || code == VK_RIGHT))
        {
            ui.editor.stepOpacity(ui.channel,code == VK_LEFT ? -1 : 1);
            refresh();
            return true;
        }
        if (!ui.preview && ui.editor.innerStop() && (code == VK_LEFT || code == VK_RIGHT))
        {
            ui.editor.nudgeStop(code == VK_LEFT ? -1 : 1);
            refresh();
            return true;
        }
        if (ui.focus == Action.width && (code == VK_LEFT || code == VK_RIGHT))
        {
            const increment = GetKeyState(VK_SHIFT) < 0 && ui.editor.tool != Tool.eraser ? 0.5f : 1f;
            ui.editor.stepWidth(code == VK_LEFT ? -increment : increment);
            refresh();
            return true;
        }
        enum step = 48;
        switch (code)
        {
            case VK_PRIOR: case VK_NEXT:
                if (ui.list.opened)
                {
                    ui.list.step(ui.editor,code == VK_PRIOR ? -1 : 1);
                    ui.focus = Action.none;
                    break;
                }
                if (ui.editor.count && !ui.editor.plotting())
                {
                    ui.editor.use(Tool.edit);
                    const n = ui.editor.count;
                    const i = ui.editor.selected;
                    const k = code == VK_PRIOR ? (i+1)%n : (i <= 0 ? n-1 : i-1);
                    ui.editor.selectId(ui.editor.strokes[k].id);
                    ui.focus = Action.none;
                    ui.report = "Page Up / Down to select another object"w;
                }
                break;
            case VK_TAB:
                const backwards = GetKeyState(VK_SHIFT) < 0;
                int next = cast(int)ui.focus;
                do
                {
                    next += backwards ? -1 : 1;
                    if (next < 1) next = Action.max;
                    if (next > Action.max) next = 1;
                } while (!ui.enabled(cast(Action)next) ||
                         (ui.editor.editingGradient() && next >= Action.curve && next <= Action.path));
                ui.focus = cast(Action)next;
                break;
            case VK_SPACE:
                if (ui.focus == Action.none) ui.space = true;
                else activate(ui.focus);
                break;
            case VK_RETURN:
                if (ui.editor.plotting()) activate(Action.closePath);
                else activate(ui.focus);
                break;
            case 'Q': ui.pickUnder(GetKeyState(VK_SHIFT) < 0); break;
            case 'O': ui.activate(Action.ellipse); ui.focus = Action.none; break;
            case 'R': ui.activate(Action.box); ui.focus = Action.none; break;
            case 'P': ui.activate(Action.path); ui.focus = Action.none; break;
            case 'C': if (!ui.editor.closedSelection()) ui.activate(Action.closePath); break;
            case 'J':
                if (GetKeyState(VK_SHIFT) < 0 && GetKeyState(VK_CONTROL) >= 0) ui.matchShading();
                else if (ui.editor.multiple() && ui.editor.canReverseSelection())
                    ui.report = "Ctrl + Shift + drag for an axis   /   Shift + J match stops"w;
                else if (ui.editor.canGradient()) ui.activate(Action.closePath);
                else ui.report = "Select one unlocked shape with a fill"w;
                break;
            case 'X':
                if (GetKeyState(VK_SHIFT) < 0 && GetKeyState(VK_CONTROL) >= 0) ui.reverseShading();
                else if (ui.editor.editingGradient()) ui.editor.nextStop();
                else ui.activate(ui.channel == Channel.stroke ? Action.fill : Action.stroke);
                break;
            case 'L': ui.toggleLibrary(); break;
            case 'K': activate(Action.custom); break;
            case VK_DELETE: case VK_BACK: ui.activate(Action.remove); break;
            case 'B':
                if (GetKeyState(VK_SHIFT) < 0)
                {
                    if (!ui.libraryOpen) ui.toggleLibrary();
                    ui.activate(Action.brushesTab);
                    ui.focus = ui.enabled(Action.brush0) ? Action.brush0 : Action.none;
                }
                else
                {
                    ui.activate(Action.curve);
                    ui.focus = Action.none;
                }
                break;
            case 'W':
                if (!ui.editor.canPressure()) return false;
                if (GetKeyState(VK_SHIFT) < 0) ui.nextInk();
                else ui.activate(Action.pressure);
                ui.focus = Action.none;
                break;
            case 'E': ui.activate(Action.eraser); ui.focus = Action.none; break;
            case 'N': ui.activate(Action.pencil); ui.focus = Action.none; break;
            case 'Y':
                if (ui.editor.tool != Tool.pencil) return false;
                ui.activate(GetKeyState(VK_SHIFT) < 0 ? Action.symmetryGuide : Action.symmetry);
                ui.focus = Action.none;
                break;
            case 'S':
                if (ui.editor.tool != Tool.pencil) return false;
                if (GetKeyState(VK_SHIFT) < 0) ui.editor.cycleStabilizer(true);
                else ui.activate(Action.steady);
                ui.focus = Action.none;
                break;
            case 'V': ui.activate(Action.edit); ui.focus = Action.none; break;
            case 'H': ui.activate(Action.pan); ui.focus = Action.none; break;
            case 0xdb: case 0xdd:
                const sign = code == 0xdb ? -1 : 1;
                if (GetKeyState(VK_SHIFT) < 0) ui.editor.stepOpacity(ui.channel,sign*5);
                else ui.editor.stepWidth(sign);
                break;
            case 'G':
                if (GetKeyState(VK_SHIFT) < 0) ui.toggleSnapping();
                else ui.activate(Action.grid);
                break;
            case 'F':
                if (GetKeyState(VK_SHIFT) < 0) frameSelection(ui.editor,ui.view);
                else ui.activate(Action.fit);
                break;
            case '0': case VK_NUMPAD0: case VK_HOME: ui.activate(Action.fit); break;
            case '1': case VK_NUMPAD1: ui.activate(Action.actual); break;
            case VK_OEM_PLUS: case VK_ADD: ui.activate(Action.larger); break;
            case VK_OEM_MINUS: case VK_SUBTRACT: ui.activate(Action.smaller); break;
            case VK_LEFT: ui.view.pan(step, 0); break;
            case VK_RIGHT: ui.view.pan(-step, 0); break;
            case VK_UP: ui.view.pan(0, step); break;
            case VK_DOWN: ui.view.pan(0, -step); break;
            default: return false;
        }
        setCursor();
        refresh();
        return true;
    }
}

// One window and its rendering resources belong to the UI thread.
private __gshared Studio host;

private extern(Windows) LRESULT procedure(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
    if (msg==WM_TIMER && wp==terrainTimer)
    {
        bool ok;
        if (host.terrain.finish(ok))
        {
            host.desk.terrainBusy=false;
            KillTimer(hwnd,terrainTimer);
            host.desk.report=host.terrain.output ?
                (ok?"Four tiles saved at the requested revision. All samples verified."w:
                    "Tile export failed. Check available memory, space and destination."w):
                (ok?"Tile pack matches the requested revision."w:"Terrain pack invalid or different from the requested revision."w);
            InvalidateRect(hwnd,null,FALSE);
            if (host.exitAfterTerrain && ok) PostMessageW(hwnd,WM_CLOSE,0,0);
            host.exitAfterTerrain=false;
        }
        return 0;
    }
    if (host.painting && host.desktopEvent(hwnd,msg,wp,lp)) return 0;
    switch (msg)
    {
        case WM_CREATE:
            host.window = hwnd;
            host.recovery.initialize();
            host.workspaceLayout(false);
            host.ui.paletteUnavailable = !host.personalFile.initialize(host.ui.editor.personal);
            host.ui.brushesUnavailable = !host.brushFile.initialize(host.ui.editor.brushes);
            host.dpi = GetDpiForWindow(hwnd);
            host.layout();
            return 0;
        case WM_GETMINMAXINFO:
            auto sizes = cast(MINMAXINFO*)lp;
            sizes.ptMinTrackSize.x = 640 * host.dpi / 96;
            sizes.ptMinTrackSize.y = 480 * host.dpi / 96;
            return 0;
        case WM_CTLCOLOREDIT:
            if (cast(HWND)lp == host.searchBox || cast(HWND)lp == host.nameBox)
            {
                auto dc = cast(HDC)wp;
                const bg = swapRedBlue(cast(HWND)lp == host.searchBox ? 0x191a1f : 0x1e1f26);
                SetTextColor(dc,swapRedBlue(0xf2f3f5));
                SetBkColor(dc,bg);
                SetDCBrushColor(dc,bg);
                return cast(LRESULT)GetStockObject(DC_BRUSH);
            }
            break;
        case WM_COMMAND:
            if (host.searchBox && cast(HWND)lp == host.searchBox && (wp >> 16) == EN_CHANGE)
            {
                host.updateSearch();
                return 0;
            }
            break;
        case WM_SIZE:
            host.finishSearch();
            if (host.held) host.stopGesture(true);
            host.layout();
            return 0;
        case dpiChanged:
            host.dpi = cast(ushort)wp;
            auto next = cast(RECT*)lp;
            SetWindowPos(hwnd, null, next.left, next.top, next.right-next.left,
                         next.bottom-next.top, SWP_NOZORDER | SWP_NOACTIVATE);
            host.layout();
            return 0;
        case WM_ERASEBKGND:
            return 1;
        case WM_PAINT:
            PAINTSTRUCT ps;
            BeginPaint(hwnd, &ps);
            host.ui.previewBinding();
            const ok = host.painting ? host.renderer.paintDesktop(hwnd,host.pixels,host.desk) :
                                       host.renderer.paint(hwnd, host.pixels, host.ui);
            EndPaint(hwnd, &ps);
            if (!ok) PostQuitMessage(30);
            return 0;
        case WM_SETCURSOR:
            if (cast(HWND)wp == hwnd && cast(ushort)lp == HTCLIENT)
            {
                host.setCursor();
                return TRUE;
            }
            break;
        case penEnter: case penLeave: case penDown: case penUpdate: case penUp: case penCaptureChanged:
            if (host.penMessage(msg,cast(uint)(wp & 0xffff))) return 0;
            break;
        case WM_MOUSEMOVE:
            if (!host.activePen) host.pointerMove(host.local(lp));
            return 0;
        case WM_MOUSELEAVE:
            host.tracking = false;
            host.ui.inside = false;
            host.refresh();
            return 0;
        case WM_CONTEXTMENU:
            if (cast(HWND)wp != hwnd) break;
            if (lp == -1)
            {
                if (host.ui.inside) host.refineAt(host.ui.pointer,false);
            }
            else
            {
                POINT pt = POINT(cast(short)lp,cast(short)(lp>>16));
                if (ScreenToClient(hwnd,&pt))
                    host.refineAt(Point(pt.x/host.ui.view.pixelRatio,pt.y/host.ui.view.pixelRatio),false);
            }
            return 0;
        case WM_TIMER:
            if (wp != layerScrollTimer) break;
            if (host.held && host.ui.inside && host.ui.scrollLayerDrag(host.ui.pointer)) host.refresh();
            return 0;
        case WM_MOUSEWHEEL:
            host.wheel(wp, lp);
            return 0;
        case WM_MBUTTONDOWN: case WM_LBUTTONDOWN:
            host.down(msg, host.local(lp));
            return 0;
        case WM_LBUTTONUP: case WM_MBUTTONUP:
            if (!host.activePen) host.up(msg == WM_LBUTTONUP ? WM_LBUTTONDOWN : WM_MBUTTONDOWN, host.local(lp));
            return 0;
        case WM_CANCELMODE: case WM_CAPTURECHANGED: case WM_KILLFOCUS:
            if (msg == WM_KILLFOCUS) host.ui.space = false;
            if (host.held) host.stopGesture(true);
            break;
        case WM_KEYUP:
            if (wp == VK_SHIFT && host.held &&
                host.ui.editor.shiftPreview(host.ui.view,host.ui.pointer,false))
            {
                host.refresh();
                return 0;
            }
            if (wp == VK_SPACE)
            {
                host.ui.space = false;
                host.setCursor();
                host.refresh();
                return 0;
            }
            break;
        case WM_KEYDOWN:
            if (wp == VK_SHIFT && host.held &&
                host.ui.editor.shiftPreview(host.ui.view,host.ui.pointer,true))
            {
                host.refresh();
                return 0;
            }
            if ((lp & (1L << 30)) && (wp == VK_SPACE || wp == VK_DELETE ||
                wp == VK_BACK || wp == VK_INSERT || wp == VK_RETURN || wp == 'D' || wp == 'G' || wp == 'Q' || wp == 'M' || wp == 'I' || wp == 'L' || wp == 'W' || wp == 'T' || wp == 'S' || (wp == 'Y' && GetKeyState(VK_CONTROL) >= 0) || wp == VK_F1 || wp == VK_F3 || wp == VK_F4 || wp == VK_F5 || wp == VK_F6 || wp == VK_F7 || wp == VK_F8 || wp == VK_F9 || wp == VK_F11 || wp == VK_F12 || wp == 'A' ||
                ((wp == 'B' || wp == 'R' || wp == 'C') && host.ui.region.active) ||
                ((wp == 'H' || wp == 'V' || wp == 'R' || wp == 'X' || wp == 'J' || wp == 'K' || wp == 'U') && GetKeyState(VK_SHIFT) < 0) ||
                ((wp == VK_PRIOR || wp == VK_NEXT || wp == 'B' || wp == 'C' || wp == 'X' || wp == 'G' || wp == 'H' || wp == 'J' || wp == 'K' || wp == 'U' || wp == 'V' || wp == 'P') && GetKeyState(VK_CONTROL) < 0))) return 0;
            if (host.key(wp)) return 0;
            break;
        case WM_CLOSE:
            if (host.terrain.busy)
            {
                host.exitAfterTerrain=true;
                host.desk.report="Finishing the terrain job before closing."w;
                InvalidateRect(hwnd,null,FALSE);
                return 0;
            }
            host.stopPaintLive();
            if (host.painting) host.endPaint(true);
            host.finishSearch();
            if (host.held) host.stopGesture(true);
            if (!host.finishRename(false) || !host.projects.canLeave(hwnd,host.ui.editor)) return 0;
            host.recovery.close(true);
            host.personalFile.close();
            host.brushFile.close();
            break;
        case WM_DESTROY:
            if (host.terrain.busy) {bool ok; host.terrain.finish(ok,true);}
            host.stopPaintLive();
            host.desk.close();
            host.ui.releaseBinding();
            host.ui.editor.releaseHistory();
            PostQuitMessage(0);
            return 0;
        default: break;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

// Match the toolbar mark in the title bar using an in-memory Windows icon.
private HICON studioIcon(HINSTANCE instance)
{
    ushort[16] mask = void;
    uint[256] pixels = void;
    foreach (y; 0 .. 16)
    {
        mask[y] = 0;
        foreach (x; 0 .. 16)
        {
            const distance = x < 8 ? 7 - x : x - 8;
            const row = y - 2 - distance / 2;
            uint rgb = 0x25262c;
            if (distance < 6 && row >= 0 && row < 10 && row % 4 < 2)
                rgb = row < 4 ? 0xffc19b : (row < 8 ? 0xff956b : 0xf67252);
            pixels[y*16 + x] = 0xff000000 | rgb;
        }
    }
    return CreateIcon(instance, 16, 16, 1, 32, cast(ubyte*)mask.ptr, cast(ubyte*)pixels.ptr);
}

private int run()
{
    SetProcessDpiAwarenessContext(cast(void*)-4); // Per-monitor aware V2.
    host.dpi = GetDpiForSystem();
    if (!host.renderer.initialize()) return 10;
    host.arrow = LoadCursorW(null, IDC_ARROW);
    host.hand = LoadCursorW(null, IDC_HAND);
    host.move = LoadCursorW(null, IDC_SIZEALL);
    host.cross = LoadCursorW(null, IDC_CROSS);
    host.slider = LoadCursorW(null, IDC_SIZEWE);
    // BetterC has no exception runtime. COM declarations omit the nothrow annotation.
    auto wc = WNDCLASSEXW(WNDCLASSEXW.sizeof, CS_HREDRAW | CS_VREDRAW,
        cast(WNDPROC)&procedure, 0, 0, GetModuleHandleW(null),
        null, null, null, null, windowClass.ptr, null);
    wc.hIcon = wc.hIconSm = studioIcon(wc.hInstance);
    if (!RegisterClassExW(&wc)) return 11;

    RECT work;
    if (!SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0)) return 12;
    const availableW = work.right - work.left;
    const availableH = work.bottom - work.top;
    int w = 1280 * host.dpi / 96;
    int h = 860 * host.dpi / 96;
    if (w > availableW - 48) w = availableW - 48;
    if (h > availableH - 48) h = availableH - 48;
    auto hwnd = CreateWindowExW(0, windowClass.ptr, "Untitled — Genesis Art Studio"w.ptr,
        WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN, work.left + (availableW - w)/2, work.top + (availableH - h)/2,
        w, h, null, null, wc.hInstance, null);
    if (!hwnd) return 13;
    int dark = 1;
    DwmSetWindowAttribute(hwnd, 20, &dark, int.sizeof);
    host.showPaint();
    ShowWindow(hwnd, SW_SHOWMAXIMIZED);
    UpdateWindow(hwnd);

    MSG message;
    for (;;)
    {
        int status;
        if (host.link.active())
        {
            HANDLE[2] handles = [host.link.directory,host.link.event];
            const wake = MsgWaitForMultipleObjectsEx(2,handles.ptr,INFINITE,QS_ALLINPUT,MWMO_INPUTAVAILABLE);
            if (wake < 2) host.liveEvent(wake == 0);
            else if (wake != 2)
            {
                if (host.painting) host.stopPaintLive();
                else { host.link.stop(); host.refresh(); }
            }
            if (!PeekMessageW(&message,null,0,0,PM_REMOVE)) continue;
            status = message.message != WM_QUIT;
        }
        else status = GetMessageW(&message, null, 0, 0);
        if (status < 0) return 14;
        if (!status)
        {
            if (IsWindow(hwnd)) DestroyWindow(hwnd);
            UnregisterClassW(windowClass.ptr, wc.hInstance);
            if (wc.hIcon) DestroyIcon(wc.hIcon);
            return cast(int)message.wParam;
        }
        if (host.searchBox && message.hwnd == host.searchBox && message.message == WM_KEYDOWN)
        {
            const key = message.wParam;
            if (key == VK_RETURN || key == VK_ESCAPE || key == VK_TAB || key == VK_F3)
            {
                const all = key == VK_RETURN && GetKeyState(VK_CONTROL) < 0;
                host.finishSearch(key == VK_ESCAPE,key == VK_RETURN && !all);
                if (all) host.key('A');
                if (key == VK_F3) host.key(key);
                continue;
            }
            if (GetKeyState(VK_CONTROL) < 0)
            {
                if (key == 'A' || key == 'F') { SendMessageW(host.searchBox,EM_SETSEL,0,-1); continue; }
                if (key == 'S' || key == 'E' || key == 'N' || key == 'O' || key == 'L')
                {
                    host.finishSearch();
                    host.key(key);
                    continue;
                }
            }
        }
        if (host.nameBox && message.hwnd == host.nameBox && message.message == WM_KEYDOWN)
        {
            const key = message.wParam;
            if (key == VK_RETURN || key == VK_ESCAPE || key == VK_TAB)
            {
                host.finishRename(key == VK_ESCAPE);
                continue;
            }
            if (GetKeyState(VK_CONTROL) < 0)
            {
                if (key == 'A') { SendMessageW(host.nameBox,EM_SETSEL,0,-1); continue; }
                if (key == 'S' || key == 'E' || key == 'N' || key == 'O')
                {
                    if (host.finishRename(false)) host.key(key);
                    continue;
                }
            }
        }
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }
}

extern(C) void studioEntry()
{
    const code = run();
    host.ui.dropper.clear();
    host.ui.clearCopied();
    host.link.stop();
    host.projects.close();
    host.recovery.close(false);
    host.renderer.close();
    if (host.fieldFont) DeleteObject(host.fieldFont);
    if (code) MessageBoxW(null, code == 30
        ? "The drawing surface could not be restored. Please restart the studio."w.ptr
        : "The Windows drawing workspace could not start."w.ptr,
        appName.ptr, MB_OK | MB_ICONERROR);
    ExitProcess(code);
}
