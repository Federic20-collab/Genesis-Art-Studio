// SPDX-License-Identifier: CC0-1.0
module app;

import core.sys.windows.windef;
import core.sys.windows.commdlg : ChooseColorW, CHOOSECOLORW, CC_FULLOPEN, CC_RGBINIT, CC_ANYCOLOR;
import studio.palette;
import studio.curves : ObjectName, nameLimit;
import studio.platform.dialogs;
import core.sys.windows.winuser;
import core.sys.windows.winbase : ExitProcess, GetModuleHandleW;
import studio.platform.direct2d : Pixels;
import studio.view;
import studio.editor;
import studio.workspace;

private extern(Windows)
{
    BOOL SetProcessDpiAwarenessContext(void*);
    UINT GetDpiForWindow(HWND);
    UINT GetDpiForSystem();
    int DwmSetWindowAttribute(HWND, uint, const(void)*, uint);
}

private enum dpiChanged = 0x02E0;
private enum appName = "Genesis Art Studio"w;
private enum windowClass = "GenesisArtWorkspace"w;

private struct Studio
{
    HWND window, nameBox;
    Projects projects;
    Renderer renderer;
    Workspace ui;
    Pixels pixels;
    uint dpi = 96;
    uint held;
    View beforeDrag;
    HCURSOR arrow, hand, move, cross, slider;
    bool tracking;
    uint[16] customColors = 0xffffff;

    void beginRename()
    {
        if (nameBox || ui.editor.selected < 0) return;
        const s = &ui.editor.strokes[ui.editor.selected];
        const left = ui.view.width >= 980 ? 330 : 56;
        const width = ui.view.width >= 980 ? ui.button(Action.rename).right-left : ui.view.width-80;
        nameBox = CreateWindowExW(WS_EX_CLIENTEDGE,"EDIT"w.ptr,s.name.ptr,
            WS_VISIBLE | WS_CHILD | ES_AUTOHSCROLL,
            cast(int)(left*dpi/96),14*dpi/96,cast(int)(width*dpi/96),34*dpi/96,
            window,null,GetModuleHandleW(null),null);
        if (!nameBox) return;
        SendMessageW(nameBox,EM_SETLIMITTEXT,nameLimit,0);
        SetFocus(nameBox);
        SendMessageW(nameBox,EM_SETSEL,0,-1);
        ui.report = "Enter to rename   /   Escape to cancel"w;
    }

    bool finishRename(bool cancel)
    {
        if (!nameBox) return true;
        if (!cancel)
        {
            ObjectName name = 0;
            const n = GetWindowTextW(nameBox,name.ptr,name.length);
            if (!ui.editor.rename(name[0..n]))
            {
                MessageBoxW(window,"Enter a name without double quotes or spaces at the beginning or end."w.ptr,
                            appName.ptr,MB_OK | MB_ICONWARNING);
                SetFocus(nameBox);
                return false;
            }
        }
        DestroyWindow(nameBox);
        nameBox = null;
        ui.report = null;
        SetFocus(window);
        refresh();
        return true;
    }

    void command(Command op)
    {
        ui.focus = Action.none;
        ui.space = false;
        if (op == Command.rename) beginRename();
        else if (projects.execute(window,ui.editor,op))
        {
            if (op == Command.blank || op == Command.open)
            {
                ui.view.fit();
                ui.channel = Channel.stroke;
            }
            ui.report = op == Command.svg ? "SVG exported"w :
                        op == Command.png ? "Transparent PNG exported"w :
                        op == Command.save || op == Command.saveAs ? "Drawing saved"w : null;
        }
        refresh();
    }

    void activate(Action action)
    {
        if (action == Action.file)
        {
            const b = ui.button(action);
            command(fileMenu(window,cast(int)(b.left*dpi/96),cast(int)((b.bottom+4)*dpi/96),
                             ui.editor.selected >= 0));
        }
        else if (action == Action.rename) command(Command.rename);
        else if (action == Action.custom)
        {
            const rgb = ui.editor.style().paint.rgb(ui.channel);
            auto request = CHOOSECOLORW(CHOOSECOLORW.sizeof,window,null,swapRedBlue(rgb),
                customColors.ptr,CC_FULLOPEN | CC_RGBINIT | CC_ANYCOLOR,0,null,null);
            if (ChooseColorW(&request))
                ui.editor.paint(ui.channel,swapRedBlue(request.rgbResult));
        }
        else ui.activate(action);
        refresh();
    }

    void refresh()
    {
        ui.named = projects.named();
        projects.updateTitle(window,ui.editor.dirty());
        InvalidateRect(window, null, FALSE);
    }

    void layout()
    {
        RECT bounds;
        if (!GetClientRect(window, &bounds)) return;
        pixels = Pixels(bounds.right, bounds.bottom);
        if (pixels.w && pixels.h) ui.resize(pixels.w, pixels.h, dpi);
        refresh();
    }

    void setCursor()
    {
        const button = ui.hit(ui.pointer);
        const inView = ui.view.contains(ui.pointer);
        if (ui.dragging || (ui.isPan() && inView)) SetCursor(move);
        else if (button == Action.width || ui.editor.part == Part.width) SetCursor(slider);
        else if (button != Action.none) SetCursor(ui.enabled(button) ? hand : arrow);
        else if (inView && (ui.editor.busy() || ui.editor.grip(ui.view,ui.pointer) != Part.none))
            SetCursor(move);
        else SetCursor(inView && (ui.editor.tool == Tool.curve || ui.editor.shapeTool()) ? cross : arrow);
    }

    Point local(LPARAM coordinates)
    {
        const x = cast(short) coordinates;
        const y = cast(short)(coordinates >> 16);
        return Point(x / ui.view.pixelRatio, y / ui.view.pixelRatio);
    }

    void pointerMove(Point p)
    {
        if (ui.dragging) ui.view.pan(p.x - ui.pointer.x, p.y - ui.pointer.y);
        else if (ui.editor.part == Part.width) ui.updateWidth(p.x);
        else if (ui.editor.busy()) ui.editor.move(ui.view,p,GetKeyState(VK_SHIFT) < 0);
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

    void down(uint message, Point p)
    {
        if (held || !finishRename(false)) return;
        ui.report = null;
        SetFocus(window);
        ui.focus = Action.none;
        pointerMove(p);
        if (ui.view.contains(p))
        {
            if (message == WM_MBUTTONDOWN || ui.isPan())
            {
                beforeDrag = ui.view;
                ui.dragging = true;
            }
            else if (!ui.editor.begin(ui.view,p,GetKeyState(VK_SHIFT) < 0,GetKeyState(VK_CONTROL) < 0))
                return;
        }
        else if (message == WM_LBUTTONDOWN && ui.hit(p) != Action.none)
        {
            ui.pressed = ui.hit(p);
            if (ui.pressed == Action.width)
            {
                ui.editor.beginWidth();
                ui.updateWidth(p.x);
            }
        }
        else return;
        held = message;
        SetCapture(window);
        setCursor();
    }

    void stopGesture(bool revert = false)
    {
        if (ui.dragging && revert) ui.view = beforeDrag;
        if (revert) ui.editor.cancel();
        else ui.editor.finish();
        ui.dragging = false;
        ui.pressed = Action.none;
        held = 0;
        if (GetCapture() == window) ReleaseCapture();
        refresh();
    }

    void up(uint downMessage, Point p)
    {
        if (held != downMessage) return;
        pointerMove(p);
        const action = ui.pressed;
        stopGesture();
        if (action != Action.none && action != Action.width && ui.hit(p) == action) activate(action);
        setCursor();
    }

    void wheel(WPARAM wp, LPARAM lp)
    {
        if (held) return;
        POINT screen;
        screen.x = cast(short)lp;
        screen.y = cast(short)(lp >> 16);
        if (!ScreenToClient(window, &screen)) return;
        const p = Point(screen.x / ui.view.pixelRatio, screen.y / ui.view.pixelRatio);
        if (ui.hit(p) == Action.width)
        {
            ui.editor.stepWidth(cast(short)(wp >> 16) > 0 ? 1 : -1);
            pointerMove(p);
            return;
        }
        if (!ui.view.contains(p)) return;
        ui.view.wheel(p, cast(short)(wp >> 16));
        pointerMove(p);
    }

    bool key(WPARAM code)
    {
        ui.report = null;
        if (!held && code == VK_F2) { command(Command.rename); return true; }
        if (!held && GetKeyState(VK_CONTROL) < 0)
        {
            const shift = GetKeyState(VK_SHIFT) < 0;
            switch (code)
            {
                case 'N': command(Command.blank); return true;
                case 'O': command(Command.open); return true;
                case 'S': command(shift ? Command.saveAs : Command.save); return true;
                case 'E': command(shift ? Command.svg : Command.png); return true;
                case 'Z': case 'Y': break;
                default: return false;
            }
        }
        if (code == VK_ESCAPE)
        {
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
        if (held) return false;
        if (GetKeyState(VK_CONTROL) < 0 && (code == 'Z' || code == 'Y'))
        {
            ui.activate(code == 'Y' || GetKeyState(VK_SHIFT) < 0 ? Action.redo : Action.undo);
            refresh();
            return true;
        }
        if (ui.focus == Action.width && (code == VK_LEFT || code == VK_RIGHT))
        {
            ui.editor.stepWidth(code == VK_LEFT ? -1 : 1);
            refresh();
            return true;
        }
        enum step = 48;
        switch (code)
        {
            case VK_TAB:
                const backwards = GetKeyState(VK_SHIFT) < 0;
                int next = cast(int)ui.focus;
                do
                {
                    next += backwards ? -1 : 1;
                    if (next < 1) next = Action.max;
                    if (next > Action.max) next = 1;
                } while (!ui.enabled(cast(Action)next));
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
            case 'O': ui.activate(Action.ellipse); ui.focus = Action.none; break;
            case 'R': ui.activate(Action.box); ui.focus = Action.none; break;
            case 'P': ui.activate(Action.path); ui.focus = Action.none; break;
            case 'C': ui.activate(Action.closePath); break;
            case 'X': ui.activate(ui.channel == Channel.stroke ? Action.fill : Action.stroke); break;
            case 'K': activate(Action.custom); break;
            case VK_DELETE: case VK_BACK: ui.activate(Action.remove); break;
            case 'B': ui.activate(Action.curve); ui.focus = Action.none; break;
            case 'V': ui.activate(Action.edit); ui.focus = Action.none; break;
            case 'H': ui.activate(Action.pan); ui.focus = Action.none; break;
            case 0xdb: ui.editor.stepWidth(-1); break;
            case 0xdd: ui.editor.stepWidth(1); break;
            case 'G': ui.activate(Action.grid); break;
            case '0': case VK_NUMPAD0: case 'F': case VK_HOME: ui.activate(Action.fit); break;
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
    switch (msg)
    {
        case WM_CREATE:
            host.window = hwnd;
            host.dpi = GetDpiForWindow(hwnd);
            host.layout();
            return 0;
        case WM_GETMINMAXINFO:
            auto sizes = cast(MINMAXINFO*)lp;
            sizes.ptMinTrackSize.x = 640 * host.dpi / 96;
            sizes.ptMinTrackSize.y = 420 * host.dpi / 96;
            return 0;
        case WM_SIZE:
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
            const ok = host.renderer.paint(hwnd, host.pixels, host.ui);
            EndPaint(hwnd, &ps);
            if (!ok) PostQuitMessage(30);
            return 0;
        case WM_SETCURSOR:
            if (cast(ushort)lp == HTCLIENT)
            {
                host.setCursor();
                return TRUE;
            }
            break;
        case WM_MOUSEMOVE:
            host.pointerMove(host.local(lp));
            return 0;
        case WM_MOUSELEAVE:
            host.tracking = false;
            host.ui.inside = false;
            host.refresh();
            return 0;
        case WM_MOUSEWHEEL:
            host.wheel(wp, lp);
            return 0;
        case WM_MBUTTONDOWN: case WM_LBUTTONDOWN:
            host.down(msg, host.local(lp));
            return 0;
        case WM_LBUTTONUP: case WM_MBUTTONUP:
            host.up(msg == WM_LBUTTONUP ? WM_LBUTTONDOWN : WM_MBUTTONDOWN, host.local(lp));
            return 0;
        case WM_CANCELMODE: case WM_CAPTURECHANGED: case WM_KILLFOCUS:
            if (msg == WM_KILLFOCUS) host.ui.space = false;
            if (host.held) host.stopGesture(true);
            break;
        case WM_KEYUP:
            if (wp == VK_SPACE)
            {
                host.ui.space = false;
                host.setCursor();
                host.refresh();
                return 0;
            }
            break;
        case WM_KEYDOWN:
            if ((lp & (1L << 30)) && (wp == VK_SPACE || wp == VK_DELETE ||
                wp == VK_BACK || wp == VK_RETURN)) return 0;
            if (host.key(wp)) return 0;
            break;
        case WM_CLOSE:
            if (host.held) host.stopGesture(true);
            if (!host.finishRename(false) || !host.projects.canLeave(hwnd,host.ui.editor)) return 0;
            break;
        case WM_DESTROY:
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
        WS_OVERLAPPEDWINDOW, work.left + (availableW - w)/2, work.top + (availableH - h)/2,
        w, h, null, null, wc.hInstance, null);
    if (!hwnd) return 13;
    int dark = 1;
    DwmSetWindowAttribute(hwnd, 20, &dark, int.sizeof);
    ShowWindow(hwnd, SW_SHOWNORMAL);
    UpdateWindow(hwnd);

    MSG message;
    for (;;)
    {
        const status = GetMessageW(&message, null, 0, 0);
        if (status < 0) return 14;
        if (!status)
        {
            if (IsWindow(hwnd)) DestroyWindow(hwnd);
            UnregisterClassW(windowClass.ptr, wc.hInstance);
            if (wc.hIcon) DestroyIcon(wc.hIcon);
            return cast(int)message.wParam;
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
    host.projects.close();
    host.renderer.close();
    if (code) MessageBoxW(null, code == 30
        ? "The drawing surface could not be restored. Please restart the studio."w.ptr
        : "The Windows drawing workspace could not start."w.ptr,
        appName.ptr, MB_OK | MB_ICONERROR);
    ExitProcess(code);
}
